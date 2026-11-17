-- SISTEMA FORMA | Entrega 2: administración del catálogo sin SQL. Solo local hasta su autorización.
-- No agrega tablas ni columnas: el esquema ya guarda todo (metadata.kind/tags/unit_label/qty_mode/addon, image_url,
-- master_code, códigos de variante, forma_product_codes, forma_stock_links, costo en forma_inventory_items).
-- Todo pasa por funciones de administración con controles en el servidor. Nada se borra: los artículos se desactivan.
-- Los cambios de precio quedan en forma_price_history (disparadores existentes). Los pedidos guardan su propio precio.

create or replace function public.forma_slugify(p text) returns text language sql immutable set search_path='' as $$
 select coalesce(nullif(trim(both '-' from regexp_replace(lower(translate(coalesce(p,''),'ÁÉÍÓÚÜÑáéíóúüñ','AEIOUUNaeiouun')),'[^a-z0-9]+','-','g')),''),'item')
$$;
revoke all on function public.forma_slugify(text) from public,anon;

-- Un código interno identifica a un solo artículo: no se repite entre productos, variantes y códigos de barras.
create or replace function public.forma_code_in_use(p_code text,p_product uuid default null,p_variant uuid default null) returns text
language sql stable security definer set search_path='' as $$
 select case
  when exists(select 1 from public.products where master_code=p_code and id is distinct from p_product) then 'producto'
  when exists(select 1 from public.product_variants where code=p_code and id is distinct from p_variant) then 'variante'
  when exists(select 1 from public.forma_product_codes where code=p_code and active) then 'código de barras' end
$$;
revoke all on function public.forma_code_in_use(text,uuid,uuid) from public,anon,authenticated;

create or replace function public.forma_admin_guard() returns void language plpgsql stable security definer set search_path='' as $$
begin if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then
 raise exception 'Solo administración modifica el catálogo' using errcode='42501'; end if; end $$;
revoke all on function public.forma_admin_guard() from public,anon,authenticated;

-- ---------- Lectura completa para administración (incluye inactivos) ----------
create or replace function public.forma_admin_catalog() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform public.forma_admin_guard();
 return jsonb_build_object(
  'categories',(select coalesce(jsonb_agg(to_jsonb(c) order by c.sort_order,c.name),'[]'::jsonb) from public.categories c),
  'products',(select coalesce(jsonb_agg(jsonb_build_object('id',p.id,'category_id',p.category_id,'master_code',p.master_code,'name',p.name,'slug',p.slug,
     'description',p.description,'pricing_type',p.pricing_type,'base_price',p.base_price,'image_url',p.image_url,'active',p.active,'metadata',p.metadata,
     'barcodes',(select coalesce(jsonb_agg(code order by code),'[]'::jsonb) from public.forma_product_codes x where x.product_id=p.id and x.active),
     'stock',(select jsonb_build_object('item_id',i.id,'item_name',i.name,'cost',i.cost,'min_stock',i.min_stock,
        'stock',(select coalesce(sum(quantity_delta),0) from public.forma_stock_movements m where m.item_id=i.id))
       from public.forma_stock_links l join public.forma_inventory_items i on i.id=l.item_id where l.product_id=p.id and l.variant_id is null and l.active limit 1)
    ) order by p.name),'[]'::jsonb) from public.products p),
  'variants',(select coalesce(jsonb_agg(to_jsonb(v) order by v.product_id,v.sort_order,v.code),'[]'::jsonb) from public.product_variants v));
end $$;
revoke all on function public.forma_admin_catalog() from public,anon;
grant execute on function public.forma_admin_catalog() to authenticated;

-- ---------- Categorías ----------
create or replace function public.forma_admin_save_category(p_id uuid,p_name text,p_sort integer default null,p_active boolean default true) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_name text:=trim(coalesce(p_name,'')); v_slug text; v_n int:=1; c public.categories%rowtype;
begin
 perform public.forma_admin_guard();
 if length(v_name)<2 or length(v_name)>80 then raise exception 'NOMBRE_INVALIDO: entre 2 y 80 caracteres' using errcode='22023'; end if;
 if exists(select 1 from public.categories where lower(name)=lower(v_name) and id is distinct from p_id) then
  raise exception 'CATEGORIA_DUPLICADA: ya existe una categoría con ese nombre' using errcode='23505'; end if;
 if p_id is null then
  v_slug:=public.forma_slugify(v_name);
  while exists(select 1 from public.categories where slug=v_slug) loop v_n:=v_n+1; v_slug:=public.forma_slugify(v_name)||'-'||v_n; end loop;
  insert into public.categories(name,slug,sort_order,active) values(v_name,v_slug,coalesce(p_sort,(select coalesce(max(sort_order),0)+10 from public.categories)),coalesce(p_active,true))
  returning * into c;
 else
  update public.categories set name=v_name,sort_order=coalesce(p_sort,sort_order),active=coalesce(p_active,active),updated_at=now() where id=p_id returning * into c;
  if not found then raise exception 'Categoría inexistente' using errcode='22023'; end if;
 end if;
 return to_jsonb(c);
end $$;
revoke all on function public.forma_admin_save_category(uuid,text,integer,boolean) from public,anon;
grant execute on function public.forma_admin_save_category(uuid,text,integer,boolean) to authenticated;

-- ---------- Productos y servicios ----------
-- p: {id?, category_id, name, master_code?, description?, pricing_type, base_price?, image_url?, active?, kind?, tags?[], unit_label?, featured?}
create or replace function public.forma_admin_save_product(p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_id uuid:=nullif(p->>'id','')::uuid; v_name text:=trim(coalesce(p->>'name','')); v_code text:=nullif(trim(coalesce(p->>'master_code','')),'');
 v_type text:=coalesce(nullif(p->>'pricing_type',''),'fixed'); v_price numeric:=nullif(p->>'base_price','')::numeric; v_img text:=nullif(trim(coalesce(p->>'image_url','')),'');
 v_kind text:=nullif(p->>'kind',''); v_meta jsonb; v_slug text; v_n int:=1; v_use text; r public.products%rowtype; v_tags jsonb;
begin
 perform public.forma_admin_guard();
 if length(v_name)<2 or length(v_name)>150 then raise exception 'NOMBRE_INVALIDO: entre 2 y 150 caracteres' using errcode='22023'; end if;
 if nullif(p->>'category_id','') is null or not exists(select 1 from public.categories where id=(p->>'category_id')::uuid) then
  raise exception 'CATEGORIA_REQUERIDA: elegí una categoría' using errcode='22023'; end if;
 if v_type not in ('fixed','tiered','configured','quote') then raise exception 'TIPO_DE_PRECIO_INVALIDO' using errcode='22023'; end if;
 if v_code is not null then
  if v_code !~ '^[A-Za-z0-9._-]{1,64}$' then raise exception 'CODIGO_INVALIDO: solo letras, números, punto, guion y guion bajo' using errcode='22023'; end if;
  v_use:=public.forma_code_in_use(v_code,v_id,null);
  if v_use is not null then raise exception 'CODIGO_DUPLICADO: el código % ya está usado por un %',v_code,v_use using errcode='23505'; end if;
 end if;
 if v_price is not null and (v_price<0 or v_price>100000000 or v_price<>round(v_price,2)) then raise exception 'PRECIO_INVALIDO' using errcode='22023'; end if;
 if v_type='fixed' and (v_price is null or v_price<=0)
    and not exists(select 1 from public.product_variants where product_id=v_id and active) then
  raise exception 'PRECIO_REQUERIDO: un artículo de precio fijo necesita su precio' using errcode='22023'; end if;
 if v_type='quote' then v_price:=null; end if;
 if v_img is not null and v_img !~* '^(https://[^\s"''<>]+|assets/[A-Za-z0-9._/-]+)$' then
  raise exception 'IMAGEN_INVALIDA: usá una dirección https o una ruta assets/' using errcode='22023'; end if;
 if v_kind is not null and v_kind not in ('stock','servicio','personalizado','medida','diseno') then raise exception 'Tipo inválido' using errcode='22023'; end if;
 v_tags:=case when jsonb_typeof(p->'tags')='array' then (select coalesce(jsonb_agg(distinct lower(trim(t))),'[]'::jsonb) from jsonb_array_elements_text(p->'tags') t where length(trim(t)) between 2 and 40)
  when p ? 'tags' and nullif(trim(p->>'tags'),'') is not null then (select coalesce(jsonb_agg(distinct lower(trim(t))),'[]'::jsonb) from regexp_split_to_table(p->>'tags',',') t where length(trim(t)) between 2 and 40) end;
 if v_id is null then
  v_slug:=public.forma_slugify(v_name);
  while exists(select 1 from public.products where slug=v_slug) loop v_n:=v_n+1; v_slug:=public.forma_slugify(v_name)||'-'||v_n; end loop;
  v_meta:=jsonb_strip_nulls(jsonb_build_object('kind',v_kind,'tags',v_tags,'unit_label',nullif(p->>'unit_label',''),'featured',case when (p->>'featured')::boolean then true end));
  insert into public.products(category_id,master_code,name,slug,description,pricing_type,base_price,image_url,active,metadata,sort_order)
  values((p->>'category_id')::uuid,v_code,v_name,v_slug,nullif(trim(coalesce(p->>'description','')),''),v_type::public.forma_pricing_type,v_price,v_img,
   coalesce((p->>'active')::boolean,true),v_meta,(select coalesce(max(sort_order),0)+10 from public.products))
  returning * into r;
 else
  select * into r from public.products where id=v_id for update;
  if not found then raise exception 'Producto inexistente' using errcode='22023'; end if;
  v_meta:=r.metadata;
  if p ? 'kind' then v_meta:=case when v_kind is null then v_meta-'kind' else v_meta||jsonb_build_object('kind',v_kind) end; end if;
  if v_tags is not null then v_meta:=v_meta||jsonb_build_object('tags',v_tags); elsif p ? 'tags' then v_meta:=v_meta-'tags'; end if;
  if p ? 'unit_label' then v_meta:=case when nullif(p->>'unit_label','') is null then v_meta-'unit_label' else v_meta||jsonb_build_object('unit_label',p->>'unit_label') end; end if;
  if p ? 'featured' then v_meta:=case when (p->>'featured')::boolean then v_meta||'{"featured":true}' else v_meta-'featured' end; end if;
  update public.products set category_id=(p->>'category_id')::uuid,master_code=v_code,name=v_name,
   description=case when p ? 'description' then nullif(trim(coalesce(p->>'description','')),'') else description end,
   pricing_type=v_type::public.forma_pricing_type,base_price=v_price,image_url=case when p ? 'image_url' then v_img else image_url end,
   active=coalesce((p->>'active')::boolean,active),metadata=v_meta,updated_at=now() where id=v_id returning * into r;
 end if;
 return to_jsonb(r);
end $$;
revoke all on function public.forma_admin_save_product(jsonb) from public,anon;
grant execute on function public.forma_admin_save_product(jsonb) to authenticated;

-- ---------- Variantes y tramos ----------
-- p: {id?, product_id, code, name, attributes{}, price?, min_qty?, max_qty?, active?}
-- Paquete (cantidad u hojas): el tramo se fija igual a la cantidad del paquete. Tramos superpuestos: los rechaza forma_guard_variant_tiers.
create or replace function public.forma_admin_save_variant(p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_id uuid:=nullif(p->>'id','')::uuid; v_code text:=trim(coalesce(p->>'code','')); v_attr jsonb:=coalesce(p->'attributes','{}'::jsonb);
 v_price numeric:=nullif(p->>'price','')::numeric; v_min int:=nullif(p->>'min_qty','')::int; v_max int:=nullif(p->>'max_qty','')::int;
 v_pack text; v_use text; r public.product_variants%rowtype; k text;
begin
 perform public.forma_admin_guard();
 if not exists(select 1 from public.products where id=nullif(p->>'product_id','')::uuid) then raise exception 'Producto inexistente' using errcode='22023'; end if;
 if v_code !~ '^[A-Za-z0-9._-]{1,64}$' then raise exception 'CODIGO_INVALIDO: cada variante necesita su código' using errcode='22023'; end if;
 v_use:=public.forma_code_in_use(v_code,null,v_id);
 if v_use is not null then raise exception 'CODIGO_DUPLICADO: el código % ya está usado por un %',v_code,v_use using errcode='23505'; end if;
 if jsonb_typeof(v_attr)<>'object' then raise exception 'CARACTERISTICAS_INVALIDAS' using errcode='22023'; end if;
 for k in select jsonb_object_keys(v_attr) loop
  if k !~ '^[a-z_]{2,30}$' or jsonb_typeof(v_attr->k) not in ('string','number') or length(v_attr->>k) not between 1 and 60 then
   raise exception 'CARACTERISTICAS_INVALIDAS: «%» debe ser una palabra simple con un valor',k using errcode='22023'; end if;
 end loop;
 if v_price is not null and (v_price<0 or v_price>100000000 or v_price<>round(v_price,2)) then raise exception 'PRECIO_INVALIDO' using errcode='22023'; end if;
 if v_attr ? 'cantidad' or v_attr ? 'hojas' then
  v_pack:=coalesce(v_attr->>'cantidad',v_attr->>'hojas');
  if v_pack !~ '^[0-9]+$' or v_pack::int<=0 then raise exception 'PAQUETE_INVALIDO: la cantidad del paquete debe ser un número entero' using errcode='22023'; end if;
  v_min:=v_pack::int; v_max:=v_pack::int;
 end if;
 if (v_min is not null and v_min<=0) or (v_max is not null and v_max<coalesce(v_min,1)) then raise exception 'TRAMO_INVALIDO: revisá desde y hasta' using errcode='22023'; end if;
 if v_id is null then
  insert into public.product_variants(product_id,code,name,attributes,price,min_qty,max_qty,active,sort_order)
  values((p->>'product_id')::uuid,v_code,coalesce(nullif(trim(p->>'name'),''),v_code),v_attr,v_price,v_min,v_max,coalesce((p->>'active')::boolean,true),
   (select coalesce(max(sort_order),0)+10 from public.product_variants where product_id=(p->>'product_id')::uuid)) returning * into r;
 else
  update public.product_variants set code=v_code,name=coalesce(nullif(trim(p->>'name'),''),name),attributes=v_attr,price=v_price,min_qty=v_min,max_qty=v_max,
   active=coalesce((p->>'active')::boolean,active),updated_at=now() where id=v_id and product_id=(p->>'product_id')::uuid returning * into r;
  if not found then raise exception 'Variante inexistente' using errcode='22023'; end if;
 end if;
 return to_jsonb(r);
end $$;
revoke all on function public.forma_admin_save_variant(jsonb) from public,anon;
grant execute on function public.forma_admin_save_variant(jsonb) to authenticated;

create or replace function public.forma_admin_set_active(p_kind text,p_id uuid,p_active boolean) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform public.forma_admin_guard();
 if p_active is null then raise exception 'Indicá activar o desactivar' using errcode='22023'; end if;
 if p_kind='category' then update public.categories set active=p_active,updated_at=now() where id=p_id;
 elsif p_kind='product' then update public.products set active=p_active,updated_at=now() where id=p_id;
 elsif p_kind='variant' then update public.product_variants set active=p_active,updated_at=now() where id=p_id;
 else raise exception 'Tipo inválido' using errcode='22023'; end if;
 if not found then raise exception 'No existe' using errcode='22023'; end if;
 return jsonb_build_object('kind',p_kind,'id',p_id,'active',p_active);
end $$;
revoke all on function public.forma_admin_set_active(text,uuid,boolean) from public,anon;
grant execute on function public.forma_admin_set_active(text,uuid,boolean) to authenticated;

-- ---------- Alta rápida de artículo de librería (sin producción) ----------
-- p: {name, category_id, code, barcode?, price, cost?, stock?, min_stock?, unit?, tags?, image_url?}
-- Crea el producto de precio fijo (tipo «stock»), su ítem de inventario con el conteo inicial, el vínculo de stock y el código de barras.
create or replace function public.forma_admin_quick_article(p jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_prod jsonb; v_item jsonb; v_bar text:=nullif(trim(coalesce(p->>'barcode','')),''); v_code text:=trim(coalesce(p->>'code',''));
begin
 perform public.forma_admin_guard();
 if v_code='' then raise exception 'CODIGO_REQUERIDO: el artículo necesita su código interno' using errcode='22023'; end if;
 if v_bar is not null and v_bar=v_code then v_bar:=null; end if;
 if v_bar is not null and public.forma_code_in_use(v_bar) is not null then
  raise exception 'CODIGO_DUPLICADO: el código de barras % ya está usado',v_bar using errcode='23505'; end if;
 if exists(select 1 from public.forma_inventory_items where code=v_code) then
  raise exception 'CODIGO_DUPLICADO: ya hay un ítem de inventario con el código %',v_code using errcode='23505'; end if;
 v_prod:=public.forma_admin_save_product(jsonb_build_object('category_id',p->>'category_id','name',p->>'name','master_code',v_code,'pricing_type','fixed',
  'base_price',p->>'price','kind','stock','tags',p->'tags','image_url',p->>'image_url','unit_label',p->>'unit_label'));
 v_item:=public.forma_inventory_create(v_code,p->>'name',coalesce(nullif(p->>'unit',''),'unidades'),coalesce(nullif(p->>'min_stock','')::numeric,0),
  nullif(p->>'cost','')::numeric,coalesce(nullif(p->>'stock','')::numeric,0));
 perform public.forma_admin_link_stock((v_prod->>'id')::uuid,null,(v_item->>'id')::uuid,1);
 if v_bar is not null then perform public.forma_admin_link_code(v_bar,v_code,false); end if;
 return jsonb_build_object('product_id',v_prod->>'id','item_id',v_item->>'id','code',v_code,'barcode',v_bar,'stock',v_item->>'stock');
end $$;
revoke all on function public.forma_admin_quick_article(jsonb) from public,anon;
grant execute on function public.forma_admin_quick_article(jsonb) to authenticated;

-- ---------- Importación desde planilla (vista previa y aplicación) ----------
-- rows: [{nombre, categoria, codigo, codigo_barras?, precio, costo?, stock?, stock_minimo?, sinonimos?, tipo? ('stock'|'servicio')}]
-- Vista previa (p_apply=false): valida cada fila sin escribir. Aplicar: crea SOLO las filas válidas, en una transacción.
-- Duplicados: códigos ya existentes en el catálogo o repetidos en la planilla se informan y no se cargan (nunca se pisan).
create or replace function public.forma_admin_import_articles(p_rows jsonb,p_apply boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; i int:=0; v_out jsonb:='[]'::jsonb; v_err text; v_code text; v_bar text; v_cat uuid; v_catname text; v_tipo text; v_ok int:=0; v_bad int:=0; v_new_cats text[]:='{}';
begin
 perform public.forma_admin_guard();
 if jsonb_typeof(p_rows)<>'array' or jsonb_array_length(p_rows) not between 1 and 500 then raise exception 'Planilla inválida (1 a 500 filas)' using errcode='22023'; end if;
 for r in select value from jsonb_array_elements(p_rows) loop
  i:=i+1; v_err:=null;
  v_code:=trim(coalesce(r->>'codigo','')); v_bar:=nullif(trim(coalesce(r->>'codigo_barras','')),''); v_catname:=trim(coalesce(r->>'categoria',''));
  v_tipo:=lower(coalesce(nullif(trim(r->>'tipo'),''),'stock'));
  if length(trim(coalesce(r->>'nombre','')))<2 then v_err:='falta el nombre';
  elsif v_code !~ '^[A-Za-z0-9._-]{1,64}$' then v_err:='código interno vacío o inválido';
  elsif v_catname='' then v_err:='falta la categoría';
  elsif coalesce(r->>'precio','') !~ '^[0-9]+([.,][0-9]{1,2})?$' or replace(r->>'precio',',','.')::numeric<=0 then v_err:='falta el precio o no es válido';
  elsif nullif(r->>'costo','') is not null and r->>'costo' !~ '^[0-9]+([.,][0-9]{1,2})?$' then v_err:='costo inválido';
  elsif nullif(r->>'stock','') is not null and r->>'stock' !~ '^[0-9]+([.,][0-9]{1,3})?$' then v_err:='stock inválido (no se aceptan negativos)';
  elsif v_tipo not in ('stock','servicio') then v_err:='tipo debe ser stock o servicio';
  elsif public.forma_code_in_use(v_code) is not null or exists(select 1 from public.forma_inventory_items where code=v_code) then v_err:='DUPLICADO: el código '||v_code||' ya existe';
  elsif v_bar is not null and (v_bar !~ '^[A-Za-z0-9._-]{1,64}$' or public.forma_code_in_use(v_bar) is not null) then v_err:='DUPLICADO o inválido: código de barras '||v_bar;
  elsif (select count(*) from jsonb_array_elements(p_rows) x where trim(coalesce(x->>'codigo',''))=v_code)>1 then v_err:='DUPLICADO: el código '||v_code||' se repite en la planilla';
  elsif v_bar is not null and (select count(*) from jsonb_array_elements(p_rows) x where trim(coalesce(x->>'codigo_barras',''))=v_bar or trim(coalesce(x->>'codigo',''))=v_bar)>1 then v_err:='DUPLICADO: el código de barras se repite en la planilla';
  end if;
  select id into v_cat from public.categories where lower(name)=lower(v_catname);
  if v_err is null and p_apply then
   if v_cat is null then v_cat:=(public.forma_admin_save_category(null,v_catname,null,true)->>'id')::uuid; v_new_cats:=v_new_cats||v_catname; end if;
   if v_tipo='stock' then
    perform public.forma_admin_quick_article(jsonb_build_object('name',r->>'nombre','category_id',v_cat,'code',v_code,'barcode',v_bar,
     'price',replace(r->>'precio',',','.'),'cost',replace(nullif(r->>'costo',''),',','.'),'stock',replace(nullif(r->>'stock',''),',','.'),
     'min_stock',replace(nullif(r->>'stock_minimo',''),',','.'),'tags',r->>'sinonimos'));
   else
    perform public.forma_admin_save_product(jsonb_build_object('category_id',v_cat,'name',r->>'nombre','master_code',v_code,'pricing_type','fixed',
     'base_price',replace(r->>'precio',',','.'),'kind','servicio','tags',r->>'sinonimos'));
    if v_bar is not null then perform public.forma_admin_link_code(v_bar,v_code,false); end if;
   end if;
  end if;
  if v_err is null then v_ok:=v_ok+1; else v_bad:=v_bad+1; end if;
  v_out:=v_out||jsonb_build_object('fila',i,'codigo',v_code,'nombre',r->>'nombre','ok',v_err is null,'error',v_err,
   'categoria_nueva',v_err is null and v_cat is null and not p_apply);
 end loop;
 return jsonb_build_object('aplicado',coalesce(p_apply,false),'validas',v_ok,'con_error',v_bad,'filas',v_out);
end $$;
revoke all on function public.forma_admin_import_articles(jsonb,boolean) from public,anon;
grant execute on function public.forma_admin_import_articles(jsonb,boolean) to authenticated;
