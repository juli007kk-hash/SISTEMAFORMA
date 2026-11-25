-- SISTEMA FORMA | Motor de la carga maestra (lo incluye el script carga_maestra.ps1; no se ejecuta solo).
-- Reutiliza las funciones de administración existentes (forma_admin_save_product, forma_admin_save_variant, forma_admin_quick_article,
-- forma_admin_set_active, forma_admin_link_code, forma_admin_set_print_unit, forma_inventory_create, forma_inventory_adjust_stock)
-- con sus mismos controles. Directo en SQL solo: reglas de precio del producto (metadata) y datos del insumo (nombre, unidad,
-- mínimo, costo), igual que la pantalla de Inventario.
-- Requiere: temp tables t_a, t_bc, t_d, t_e, t_f, t_g, t_h (texto, una fila por fila de la planilla) y la sesión de un ADMIN
-- (request.jwt.claim.sub). Cada fila se resuelve en un subbloque: un error se informa y no deja nada a medias.
-- Resultado por fila en t_inf: ALTA · MODIFICACION · SIN CAMBIOS · DESACTIVACION · SIN ACCION · PENDIENTE · ERROR.

create temp table if not exists t_inf(n serial, seccion text, fila int, codigo text, resultado text, detalle text) on commit drop;
create temp table if not exists t_ver(n serial, seccion text, fila int, codigo text, problema text) on commit drop;

create or replace function pg_temp.inf(s text,f int,c text,r text,d text default null) returns void language sql as $$
 insert into t_inf(seccion,fila,codigo,resultado,detalle) values(s,f,c,r,left(d,400)) $$;
create or replace function pg_temp.vacio(t text) returns boolean language sql immutable as $$ select nullif(trim(coalesce(t,'')),'') is null $$;
create or replace function pg_temp.num(t text) returns numeric language sql immutable as $$
 select case when pg_temp.vacio(t) then null when trim(t) ~ '^[0-9]+([.,][0-9]+)?$' then replace(trim(t),',','.')::numeric end $$;
create or replace function pg_temp.num_ok(t text,p_dec int) returns boolean language sql immutable as $$
 select pg_temp.vacio(t) or (trim(t) ~ '^[0-9]+([.,][0-9]+)?$' and pg_temp.num(t)=round(pg_temp.num(t),p_dec)) $$;
create or replace function pg_temp.cod_ok(t text) returns boolean language sql immutable as $$ select coalesce(trim(t),'') ~ '^[A-Za-z0-9._-]{1,64}$' $$;
create or replace function pg_temp.tags(t text) returns jsonb language sql immutable as $$
 select case when pg_temp.vacio(t) then null else (select coalesce(jsonb_agg(x order by x),'[]'::jsonb) from (select distinct lower(trim(s)) x from regexp_split_to_table(t,',') s where length(trim(s)) between 2 and 40) q) end $$;
create or replace function pg_temp.sorted(j jsonb) returns jsonb language sql immutable as $$
 select case when jsonb_typeof(j)='array' then (select coalesce(jsonb_agg(x order by x),'[]'::jsonb) from jsonb_array_elements_text(j) x) else null end $$;
create or replace function pg_temp.attrs(t text) returns jsonb language plpgsql immutable as $$
declare r jsonb:='{}'; p text; k text; v text;
begin
 if pg_temp.vacio(t) then return '{}'; end if;
 foreach p in array regexp_split_to_array(t,';') loop
  if trim(p)='' then continue; end if;
  if position('=' in p)=0 then raise exception 'característica sin «=»: %',trim(p); end if;
  k:=lower(trim(split_part(p,'=',1))); v:=trim(substr(p,position('=' in p)+1));
  if k !~ '^[a-z_]{2,30}$' or v='' then raise exception 'característica inválida: %',trim(p); end if;
  -- Los números se guardan como número (igual que el catálogo actual, por ejemplo «cantidad»: 50).
  r:=r||jsonb_build_object(k,case when v ~ '^[0-9]+(\.[0-9]+)?$' then to_jsonb(v::numeric) else to_jsonb(v) end);
 end loop;
 return r;
end $$;
-- Características comparadas como texto (50 y "50" son lo mismo para el motor de precios).
create or replace function pg_temp.attr_txt(j jsonb) returns jsonb language sql immutable as $$
 select coalesce((select jsonb_object_agg(key,value#>>'{}') from jsonb_each(coalesce(j,'{}'::jsonb))),'{}'::jsonb) $$;
create or replace function pg_temp.precio_tipo(t text) returns text language sql immutable as $$
 select case lower(trim(coalesce(t,''))) when 'fijo' then 'fixed' when 'tramos' then 'tiered' when 'configurado' then 'configured' when 'a_cotizar' then 'quote' end $$;
create or replace function pg_temp.reglas(t text) returns jsonb language plpgsql immutable as $$
declare j jsonb; k text;
begin
 if pg_temp.vacio(t) then return '{}'; end if;
 j:=t::jsonb;
 if jsonb_typeof(j)<>'object' then raise exception 'reglas_avanzadas debe ser un objeto JSON'; end if;
 for k in select jsonb_object_keys(j) loop
  if k not in ('qty_mode','addon','delivery_fee','finish','min_qty') then raise exception 'regla desconocida: %',k; end if;
 end loop;
 return j;
end $$;
create or replace function pg_temp.cat_id(t text) returns uuid language sql stable as $$ select id from public.categories where lower(name)=lower(trim(t)) $$;
-- Producto de la fila: por código; si no hay, el ÚNICO producto sin código con el mismo nombre (se le asigna el código).
create or replace function pg_temp.prod_de(c text,nom text) returns uuid language sql stable as $$
 select coalesce((select id from public.products where master_code=trim(c)),
  (select min(id::text)::uuid from public.products where master_code is null and lower(trim(name))=lower(trim(nom)) having count(*)=1)) $$;
-- Mismo nombre en OTRO producto con código distinto: duplicado por nombre.
create or replace function pg_temp.dup_nombre(c text,nom text) returns text language sql stable as $$
 select string_agg(coalesce('código '||master_code,'sin código'),', ') from public.products
 where lower(trim(name))=lower(trim(nom)) and master_code is distinct from trim(c)
  and not (master_code is null and (select count(*) from public.products x where x.master_code is null and lower(trim(x.name))=lower(trim(nom)))=1
           and not exists(select 1 from public.products y where y.master_code=trim(c))) $$;
-- Qué identifica hoy ese código en el catálogo (producto, variante o código de barras).
create or replace function pg_temp.uso(c text) returns text language sql stable as $$
 select case when exists(select 1 from public.products where master_code=c) then 'producto'
  when exists(select 1 from public.product_variants where code=c) then 'variante'
  when exists(select 1 from public.forma_product_codes where code=c and active) then 'código de barras' end $$;

-- ===================== 1. VALIDACIÓN (sin escribir) =====================
create or replace function pg_temp.validar() returns void language plpgsql as $$
declare r record; e text; v_codes text[];
begin
 -- Acciones válidas.
 for r in select 'A' s,fila,codigo,accion from t_a union all select seccion,fila,codigo,accion from t_bc union all select 'D',fila,codigo,accion from t_d union all select 'E',fila,codigo,accion from t_e loop
  if upper(trim(coalesce(r.accion,''))) not in ('','CARGAR','DESACTIVAR','PENDIENTE') then perform pg_temp.inf(r.s,r.fila,r.codigo,'ERROR','acción inválida: '||r.accion); end if;
 end loop;
 -- Códigos repetidos entre hojas (productos, variantes, barras, insumos y artículos comparten espacio).
 for r in with c as (
   select 'A' s,fila,trim(codigo) c from t_a where not pg_temp.vacio(codigo) union all select 'A',fila,trim(codigo_barras) from t_a where not pg_temp.vacio(codigo_barras)
   union all select seccion,fila,trim(codigo) from t_bc where not pg_temp.vacio(codigo) union all select 'D',fila,trim(codigo) from t_d where not pg_temp.vacio(codigo)
   union all select 'E',fila,trim(codigo) from t_e where not pg_temp.vacio(codigo))
  select c.*,(select string_agg(x.s||' fila '||x.fila,', ' order by x.s,x.fila) from c x where x.c=c.c and (x.s,x.fila)<>(c.s,c.fila)) otros from c
  where (select count(*) from c x where x.c=c.c)>1 loop
  perform pg_temp.inf(r.s,r.fila,r.c,'ERROR','DUPLICADO en la planilla: el código '||r.c||' también está en '||r.otros);
 end loop;
 -- Discontinuados que alguien marcó para cargar.
 for r in select h.codigo,x.s,x.fila from t_h h join (select 'A' s,fila,codigo,accion from t_a union all select seccion,fila,codigo,accion from t_bc union all select 'D',fila,codigo,accion from t_d) x
   on trim(x.codigo)=trim(h.codigo) and upper(trim(coalesce(x.accion,'')))='CARGAR' where not pg_temp.vacio(h.codigo) loop
  perform pg_temp.inf(r.s,r.fila,r.codigo,'ERROR','está en H_DISCONTINUADOS y marcado CARGAR');
 end loop;
 -- A: artículos de reventa.
 for r in select * from t_a where upper(trim(coalesce(accion,'')))='CARGAR' loop
  e:=case when not pg_temp.cod_ok(r.codigo) then 'código interno vacío o inválido'
   when length(trim(coalesce(r.nombre,'')))<2 then 'falta el nombre' when pg_temp.vacio(r.categoria) then 'falta la categoría'
   when not pg_temp.num_ok(r.precio_venta,2) or coalesce(pg_temp.num(r.precio_venta),0)<=0 then 'falta el precio o no es válido'
   when not pg_temp.num_ok(r.costo_unitario,2) then 'costo inválido' when pg_temp.num(r.costo_unitario)=0 then 'costo 0: si no se conoce, dejalo vacío' when not pg_temp.num_ok(r.stock_minimo,3) then 'stock mínimo inválido'
   when not pg_temp.vacio(r.codigo_barras) and not pg_temp.cod_ok(r.codigo_barras) then 'código de barras inválido'
   when pg_temp.uso(trim(r.codigo)) in ('variante','código de barras') then 'el código ya identifica a una '||pg_temp.uso(trim(r.codigo))
   when exists(select 1 from public.products where master_code=trim(r.codigo) and coalesce(metadata->>'kind','')<>'stock') then 'el código existe como producto que no es de reventa'
   when not exists(select 1 from public.products where master_code=trim(r.codigo)) and exists(select 1 from public.forma_inventory_items where code=trim(r.codigo)) then 'ya hay un ítem de inventario con ese código'
   when not pg_temp.vacio(r.codigo_barras) and exists(select 1 from public.forma_product_codes b where b.code=trim(r.codigo_barras) and b.active and b.product_id is distinct from (select id from public.products where master_code=trim(r.codigo))) then 'el código de barras ya está vinculado a otro producto'
   when not pg_temp.vacio(r.codigo_barras) and (exists(select 1 from public.products where master_code=trim(r.codigo_barras)) or exists(select 1 from public.product_variants where code=trim(r.codigo_barras))) then 'el código de barras coincide con un código interno'
   when exists(select 1 from public.products where lower(trim(name))=lower(trim(r.nombre)) and master_code is distinct from trim(r.codigo)) then
    'DUPLICADO: ya existe un producto con ese nombre ('||(select string_agg(coalesce('código '||master_code,'sin código'),', ') from public.products where lower(trim(name))=lower(trim(r.nombre)) and master_code is distinct from trim(r.codigo))||')'
  end;
  if e is not null then perform pg_temp.inf('A',r.fila,r.codigo,'ERROR',e); end if;
 end loop;
 -- B y C: servicios y personalizados.
 for r in select * from t_bc where upper(trim(coalesce(accion,'')))='CARGAR' loop
  e:=null;
  begin perform pg_temp.reglas(r.reglas_avanzadas); exception when others then e:='reglas_avanzadas: '||SQLERRM; end;
  e:=coalesce(e,case when not pg_temp.cod_ok(r.codigo) then 'código interno vacío o inválido (obligatorio)'
   when length(trim(coalesce(r.nombre,'')))<2 then 'falta el nombre' when pg_temp.vacio(r.categoria) then 'falta la categoría'
   when pg_temp.precio_tipo(r.forma_precio) is null then 'forma_precio debe ser fijo, tramos, configurado o a_cotizar'
   when pg_temp.vacio(r.clasificacion) or upper(trim(r.clasificacion))='PENDIENTE' then 'CLASIFICACIÓN PENDIENTE: elegí servicio, personalizado, medida o diseno'
   when lower(trim(r.clasificacion))='reventa' then 'clasificado como REVENTA: copiá la fila a A_REVENTA (con precio y código de barras) y dejá esta en PENDIENTE o DESACTIVAR'
   when lower(trim(r.clasificacion))='insumo' then 'clasificado como INSUMO: copiá la fila a E_INSUMOS (unidad de consumo) y dejá esta en PENDIENTE o DESACTIVAR'
   when lower(trim(r.clasificacion)) not in ('servicio','personalizado','medida','diseno') then 'clasificación inválida: '||r.clasificacion
   when not pg_temp.num_ok(r.precio,2) then 'precio inválido'
   when pg_temp.precio_tipo(r.forma_precio)='fixed' and coalesce(pg_temp.num(r.precio),0)<=0
     and not exists(select 1 from t_d d where trim(d.codigo_producto)=trim(r.codigo) and upper(trim(coalesce(d.accion,'')))='CARGAR') then 'precio fijo sin precio ni variantes'
   when pg_temp.precio_tipo(r.forma_precio) in ('tiered','configured') and not exists(select 1 from t_d d where trim(d.codigo_producto)=trim(r.codigo) and upper(trim(coalesce(d.accion,'')))='CARGAR')
     and not exists(select 1 from public.product_variants v join public.products p on p.id=v.product_id where p.master_code=trim(r.codigo) and v.active) then 'precio por tramos/configurado sin variantes en D'
   when lower(trim(coalesce(r.unidad_impresion,''))) not in ('','cara','hoja') then 'unidad_impresion debe ser cara u hoja'
   when pg_temp.uso(trim(r.codigo)) in ('variante','código de barras') then 'el código ya identifica a una '||pg_temp.uso(trim(r.codigo))
   when exists(select 1 from public.products where master_code=trim(r.codigo) and metadata->>'kind'='stock') then 'el código existe como artículo de reventa'
   when pg_temp.dup_nombre(r.codigo,r.nombre) is not null then 'DUPLICADO: ya existe un producto con ese nombre ('||pg_temp.dup_nombre(r.codigo,r.nombre)||')' end);
  if e is not null then perform pg_temp.inf(r.seccion,r.fila,r.codigo,'ERROR',e); end if;
 end loop;
 -- D: variantes.
 for r in select * from t_d where upper(trim(coalesce(accion,''))) in ('CARGAR','DESACTIVAR') loop
  e:=null;
  begin perform pg_temp.attrs(r.caracteristicas); exception when others then e:=SQLERRM; end;
  e:=coalesce(e,case when not pg_temp.cod_ok(r.codigo) then 'código de variante vacío o inválido'
   when upper(trim(r.accion))='CARGAR' and pg_temp.vacio(r.codigo_producto) then 'falta codigo_producto (asigná el código del producto en A, B o C)'
   when upper(trim(r.accion))='CARGAR' and not exists(select 1 from t_bc b where trim(b.codigo)=trim(r.codigo_producto) and upper(trim(coalesce(b.accion,'')))='CARGAR')
     and not exists(select 1 from t_a a where trim(a.codigo)=trim(r.codigo_producto) and upper(trim(coalesce(a.accion,'')))='CARGAR')
     and not exists(select 1 from public.products where master_code=trim(r.codigo_producto)) then 'el producto '||r.codigo_producto||' no está en la planilla para cargar ni en el catálogo'
   when not pg_temp.num_ok(r.precio,2) then 'precio inválido' when not pg_temp.num_ok(r.desde,0) or not pg_temp.num_ok(r.hasta,0) then 'tramo inválido (enteros)'
   when coalesce(pg_temp.num(r.desde),1)<1 or (pg_temp.num(r.hasta) is not null and pg_temp.num(r.hasta)<coalesce(pg_temp.num(r.desde),1)) then 'tramo inválido: revisá desde y hasta'
   when pg_temp.uso(trim(r.codigo)) in ('producto','código de barras') then 'el código ya identifica a un '||pg_temp.uso(trim(r.codigo))
   when upper(trim(r.accion))='CARGAR' and exists(select 1 from public.product_variants v where v.code=trim(r.codigo) and v.product_id is distinct from
     pg_temp.prod_de(r.codigo_producto,(select x.nombre from (select b.codigo,b.nombre from t_bc b union all select a.codigo,a.nombre from t_a a) x where trim(x.codigo)=trim(r.codigo_producto) limit 1)))
     then 'la variante ya existe en otro producto' end);
  if e is not null then perform pg_temp.inf('D',r.fila,r.codigo,'ERROR',e); end if;
 end loop;
 -- E: insumos.
 for r in select * from t_e where upper(trim(coalesce(accion,'')))='CARGAR' loop
  e:=case when not pg_temp.cod_ok(r.codigo) or length(trim(r.codigo))>50 then 'código de insumo vacío o inválido (hasta 50)'
   when length(trim(coalesce(r.nombre,'')))<2 then 'falta el nombre' when pg_temp.vacio(r.unidad) or length(trim(r.unidad))>30 then 'falta la unidad de consumo'
   when not pg_temp.num_ok(r.stock_minimo,3) then 'stock mínimo inválido' when not pg_temp.num_ok(r.costo_unitario,2) then 'costo inválido' when pg_temp.num(r.costo_unitario)=0 then 'costo 0: si no se conoce, dejalo vacío'
   when pg_temp.uso(trim(r.codigo)) is not null then 'el código ya identifica a un '||pg_temp.uso(trim(r.codigo))
   when exists(select 1 from public.forma_stock_links l join public.forma_inventory_items i on i.id=l.item_id where i.code=trim(r.codigo) and l.active) then 'ese código es el stock de un artículo de reventa' end;
  if e is not null then perform pg_temp.inf('E',r.fila,r.codigo,'ERROR',e); end if;
 end loop;
 -- F: conteo físico inicial.
 for r in select f.*,(select count(*) from t_f x where trim(x.codigo)=trim(f.codigo)) rep from t_f f loop
  e:=case when pg_temp.vacio(r.codigo) then 'falta el código'
   when r.rep>1 then 'el código se repite en F'
   when pg_temp.vacio(r.cantidad_contada) or not pg_temp.num_ok(r.cantidad_contada,3) then 'cantidad inválida (número ≥ 0, hasta 3 decimales)'
   when pg_temp.vacio(r.fecha_conteo) or pg_temp.vacio(r.contado_por) then 'faltan la fecha del conteo o quién contó'
   when not exists(select 1 from t_a a where trim(a.codigo)=trim(r.codigo) and upper(trim(coalesce(a.accion,'')))='CARGAR')
    and not exists(select 1 from t_e x where trim(x.codigo)=trim(r.codigo) and upper(trim(coalesce(x.accion,'')))='CARGAR')
    and not exists(select 1 from public.forma_inventory_items where code=trim(r.codigo)) then 'el código no es un artículo (A) ni un insumo (E) a cargar' end;
  if e is not null then perform pg_temp.inf('F',r.fila,r.codigo,'ERROR',e); end if;
 end loop;
 -- G: históricos sin decidir (aviso, no se cargan).
 for r in select * from t_g where upper(trim(coalesce(decision,''))) in ('','PENDIENTE') loop
  perform pg_temp.inf('G',r.fila,r.codigo,'PENDIENTE','histórico sin decidir (no se carga)');
 end loop;
end $$;

-- ===================== 2. EJECUCIÓN =====================
create or replace function pg_temp.ejecutar() returns void language plpgsql as $$
declare r record; p public.products%rowtype; v public.product_variants%rowtype; it public.forma_inventory_items%rowtype; j jsonb; d text; cid uuid;
 v_reg jsonb; v_tags jsonb; v_attr jsonb; v_min int; v_max int; v_qty numeric; v_prev numeric; v_kind text; v_err text; mv uuid;
begin
 -- Categorías nuevas que usan las filas a cargar.
 for r in select distinct trim(categoria) c from (select categoria,accion from t_a union all select categoria,accion from t_bc) x
   where upper(trim(coalesce(accion,'')))='CARGAR' and not pg_temp.vacio(categoria) and pg_temp.cat_id(categoria) is null loop
  begin perform public.forma_admin_save_category(null,r.c,null,true); perform pg_temp.inf('CAT',null,r.c,'ALTA','categoría nueva');
  exception when others then perform pg_temp.inf('CAT',null,r.c,'ERROR',SQLERRM); end;
 end loop;

 -- E: insumos.
 for r in select * from t_e where upper(trim(coalesce(accion,'')))='CARGAR' and not exists(select 1 from t_inf i where i.seccion='E' and i.fila=t_e.fila and i.resultado='ERROR') loop
  begin
   select * into it from public.forma_inventory_items where code=trim(r.codigo);
   if not found then
    perform public.forma_inventory_create(trim(r.codigo),trim(r.nombre),trim(r.unidad),coalesce(pg_temp.num(r.stock_minimo),0),pg_temp.num(r.costo_unitario),0);
    perform pg_temp.inf('E',r.fila,r.codigo,'ALTA',trim(r.nombre));
   else
    d:=concat_ws('; ',case when it.name<>trim(r.nombre) then 'nombre' end,case when it.unit<>trim(r.unidad) then 'unidad' end,
      case when it.min_stock<>coalesce(pg_temp.num(r.stock_minimo),0) then 'mínimo '||it.min_stock||' → '||coalesce(pg_temp.num(r.stock_minimo),0) end,
      case when it.cost is distinct from pg_temp.num(r.costo_unitario) and pg_temp.num(r.costo_unitario) is not null then 'costo '||coalesce(it.cost::text,'—')||' → '||pg_temp.num(r.costo_unitario) end,
      case when not it.active then 'reactivado' end);
    if d<>'' then
     update public.forma_inventory_items set name=trim(r.nombre),unit=trim(r.unidad),min_stock=coalesce(pg_temp.num(r.stock_minimo),0),
      cost=coalesce(pg_temp.num(r.costo_unitario),cost),active=true where id=it.id;
     perform pg_temp.inf('E',r.fila,r.codigo,'MODIFICACION',d);
    else perform pg_temp.inf('E',r.fila,r.codigo,'SIN CAMBIOS'); end if;
   end if;
  exception when others then perform pg_temp.inf('E',r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;

 -- A: artículos de reventa (producto + ítem de inventario + vínculo + código de barras; el stock entra en F).
 for r in select * from t_a where upper(trim(coalesce(accion,'')))='CARGAR' and not exists(select 1 from t_inf i where i.seccion='A' and i.fila=t_a.fila and i.resultado='ERROR') loop
  begin
   cid:=pg_temp.cat_id(r.categoria); v_tags:=pg_temp.tags(r.sinonimos);
   select * into p from public.products where master_code=trim(r.codigo);
   if not found then
    j:=public.forma_admin_quick_article(jsonb_build_object('name',trim(r.nombre),'category_id',cid,'code',trim(r.codigo),'barcode',nullif(trim(coalesce(r.codigo_barras,'')),''),
      'price',pg_temp.num(r.precio_venta),'cost',pg_temp.num(r.costo_unitario),'stock',0,'min_stock',pg_temp.num(r.stock_minimo),
      'unit',nullif(trim(coalesce(r.unidad_stock,'')),''),'tags',coalesce(v_tags,'[]'::jsonb),'image_url',nullif(trim(coalesce(r.imagen,'')),'')));
    if not pg_temp.vacio(r.descripcion) or upper(trim(coalesce(r.destacado,'')))='SI' then
     perform public.forma_admin_save_product(jsonb_build_object('id',j->>'product_id','category_id',cid,'name',trim(r.nombre),'master_code',trim(r.codigo),'pricing_type','fixed',
       'base_price',pg_temp.num(r.precio_venta),'description',nullif(trim(coalesce(r.descripcion,'')),''),'featured',upper(trim(coalesce(r.destacado,'')))='SI'));
    end if;
    perform pg_temp.inf('A',r.fila,r.codigo,'ALTA',trim(r.nombre)||' · '||pg_temp.num(r.precio_venta));
   else
    d:=concat_ws('; ',case when p.name<>trim(r.nombre) then 'nombre' end,case when p.category_id is distinct from cid then 'categoría' end,
      case when p.base_price is distinct from pg_temp.num(r.precio_venta) then 'PRECIO '||coalesce(p.base_price::text,'—')||' → '||pg_temp.num(r.precio_venta) end,
      case when pg_temp.sorted(p.metadata->'tags') is distinct from coalesce(v_tags,pg_temp.sorted(p.metadata->'tags')) then 'sinónimos' end,
      case when coalesce(p.description,'') is distinct from coalesce(nullif(trim(coalesce(r.descripcion,'')),''),p.description,'') then 'descripción' end,
      case when coalesce(p.image_url,'') is distinct from coalesce(nullif(trim(coalesce(r.imagen,'')),''),p.image_url,'') then 'imagen' end,
      case when coalesce((p.metadata->>'featured')::boolean,false)<>(upper(trim(coalesce(r.destacado,'')))='SI') then 'destacado' end,
      case when not p.active then 'reactivado' end);
    if d<>'' then
     perform public.forma_admin_save_product(jsonb_build_object('id',p.id,'category_id',cid,'name',trim(r.nombre),'master_code',trim(r.codigo),'pricing_type','fixed',
       'base_price',pg_temp.num(r.precio_venta),'kind','stock','tags',coalesce(v_tags,p.metadata->'tags','[]'::jsonb),
       'description',coalesce(nullif(trim(coalesce(r.descripcion,'')),''),p.description),'image_url',coalesce(nullif(trim(coalesce(r.imagen,'')),''),p.image_url),
       'featured',upper(trim(coalesce(r.destacado,'')))='SI','active',true));
    end if;
    -- Datos del ítem de inventario vinculado (costo, mínimo, unidad) y código de barras.
    select i.* into it from public.forma_stock_links l join public.forma_inventory_items i on i.id=l.item_id where l.product_id=p.id and l.variant_id is null and l.active;
    if found and (it.min_stock<>coalesce(pg_temp.num(r.stock_minimo),it.min_stock) or (pg_temp.num(r.costo_unitario) is not null and it.cost is distinct from pg_temp.num(r.costo_unitario))
       or (not pg_temp.vacio(r.unidad_stock) and it.unit<>trim(r.unidad_stock))) then
     d:=concat_ws('; ',nullif(d,''),'inventario: '||concat_ws(', ',case when it.cost is distinct from pg_temp.num(r.costo_unitario) and pg_temp.num(r.costo_unitario) is not null then 'costo '||coalesce(it.cost::text,'—')||' → '||pg_temp.num(r.costo_unitario) end,
       case when it.min_stock<>coalesce(pg_temp.num(r.stock_minimo),it.min_stock) then 'mínimo' end,case when not pg_temp.vacio(r.unidad_stock) and it.unit<>trim(r.unidad_stock) then 'unidad' end));
     update public.forma_inventory_items set cost=coalesce(pg_temp.num(r.costo_unitario),cost),min_stock=coalesce(pg_temp.num(r.stock_minimo),min_stock),
      unit=coalesce(nullif(trim(coalesce(r.unidad_stock,'')),''),unit) where id=it.id;
    end if;
    if not pg_temp.vacio(r.codigo_barras) and not exists(select 1 from public.forma_product_codes where code=trim(r.codigo_barras) and product_id=p.id and active) then
     perform public.forma_admin_link_code(trim(r.codigo_barras),trim(r.codigo),false); d:=concat_ws('; ',nullif(d,''),'código de barras');
    end if;
    perform pg_temp.inf('A',r.fila,r.codigo,case when d<>'' then 'MODIFICACION' else 'SIN CAMBIOS' end,nullif(d,''));
   end if;
  exception when others then perform pg_temp.inf('A',r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;

 -- B y C: servicios y personalizados.
 for r in select * from t_bc where upper(trim(coalesce(accion,'')))='CARGAR' and not exists(select 1 from t_inf i where i.seccion=t_bc.seccion and i.fila=t_bc.fila and i.resultado='ERROR') order by seccion,fila loop
  begin
   cid:=pg_temp.cat_id(r.categoria); v_tags:=pg_temp.tags(r.sinonimos); v_reg:=pg_temp.reglas(r.reglas_avanzadas);
   v_kind:=lower(trim(r.clasificacion));
   select * into p from public.products where id=pg_temp.prod_de(r.codigo,r.nombre);
   j:=jsonb_build_object('category_id',cid,'name',trim(r.nombre),'master_code',trim(r.codigo),'pricing_type',pg_temp.precio_tipo(r.forma_precio),
     'base_price',case when pg_temp.precio_tipo(r.forma_precio)='fixed' then pg_temp.num(r.precio) end,'kind',v_kind,'tags',coalesce(v_tags,'[]'::jsonb),
     'unit_label',nullif(trim(coalesce(r.unidad_cobro,'')),''),'description',nullif(trim(coalesce(r.descripcion,'')),''),'image_url',nullif(trim(coalesce(r.imagen,'')),''),
     'featured',upper(trim(coalesce(r.destacado,'')))='SI','active',true);
   if not found then
    -- Precio fijo con variantes: se crea primero como «configurado» y se pasa a fijo cuando existan sus variantes (paso D).
    if pg_temp.precio_tipo(r.forma_precio)='fixed' and pg_temp.num(r.precio) is null then j:=j||'{"pricing_type":"configured"}'; end if;
    j:=public.forma_admin_save_product(j);
    select * into p from public.products where id=(j->>'id')::uuid;
    d:='ALTA';
   else
    d:=concat_ws('; ',case when p.master_code is null then 'se asigna el código '||trim(r.codigo) end,case when p.name<>trim(r.nombre) then 'nombre' end,case when p.category_id is distinct from cid then 'categoría' end,
      case when p.pricing_type::text<>pg_temp.precio_tipo(r.forma_precio) then 'forma de precio' end,
      case when pg_temp.precio_tipo(r.forma_precio)='fixed' and p.base_price is distinct from pg_temp.num(r.precio) then 'PRECIO '||coalesce(p.base_price::text,'—')||' → '||coalesce(pg_temp.num(r.precio)::text,'—') end,
      case when coalesce(p.metadata->>'kind','') is distinct from v_kind then 'tipo' end,
      case when pg_temp.sorted(p.metadata->'tags') is distinct from coalesce(v_tags,'[]'::jsonb) and not (p.metadata->'tags' is null and v_tags is null) then 'sinónimos' end,
      case when coalesce(p.metadata->>'unit_label','')<>trim(coalesce(r.unidad_cobro,'')) then 'unidad de cobro' end,
      case when coalesce(p.description,'')<>trim(coalesce(r.descripcion,'')) then 'descripción' end,
      case when coalesce(p.image_url,'')<>trim(coalesce(r.imagen,'')) then 'imagen' end,
      case when coalesce((p.metadata->>'featured')::boolean,false)<>(upper(trim(coalesce(r.destacado,'')))='SI') then 'destacado' end,
      case when not p.active then 'reactivado' end);
    if d<>'' then j:=public.forma_admin_save_product(j||jsonb_build_object('id',p.id)); select * into p from public.products where id=p.id; end if;
   end if;
   if coalesce(p.metadata->>'print_unit','')<>lower(trim(coalesce(r.unidad_impresion,''))) then
    perform public.forma_admin_set_print_unit(p.id,nullif(lower(trim(coalesce(r.unidad_impresion,''))),'')); d:=concat_ws('; ',nullif(d,''),'unidad de impresión');
   end if;
   if (select coalesce(jsonb_object_agg(k,p.metadata->k),'{}'::jsonb) from unnest(array['qty_mode','addon','delivery_fee','finish','min_qty']) k where p.metadata ? k) is distinct from v_reg then
    update public.products set metadata=(metadata-'qty_mode'-'addon'-'delivery_fee'-'finish'-'min_qty')||v_reg,updated_at=now() where id=p.id;
    d:=concat_ws('; ',nullif(d,''),'reglas de precio');
   end if;
   perform pg_temp.inf(r.seccion,r.fila,r.codigo,case when d like 'ALTA%' then 'ALTA' when d<>'' then 'MODIFICACION' else 'SIN CAMBIOS' end,
     case when d like 'ALTA%' then trim(r.nombre)||coalesce(' · '||pg_temp.num(r.precio),'')||coalesce(substr(d,5),'') else nullif(d,'') end);
  exception when others then perform pg_temp.inf(r.seccion,r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;

 -- D: variantes y precios por cantidad.
 for r in select * from t_d where upper(trim(coalesce(accion,'')))='CARGAR' and not exists(select 1 from t_inf i where i.seccion='D' and i.fila=t_d.fila and i.resultado='ERROR') order by fila loop
  begin
   select * into p from public.products where master_code=trim(r.codigo_producto);
   if not found then raise exception 'el producto % no se cargó (revisá su fila en A, B o C)',r.codigo_producto; end if;
   v_attr:=pg_temp.attrs(r.caracteristicas); v_min:=pg_temp.num(r.desde)::int; v_max:=pg_temp.num(r.hasta)::int;
   if v_attr ? 'cantidad' or v_attr ? 'hojas' then v_min:=coalesce(v_attr->>'cantidad',v_attr->>'hojas')::int; v_max:=v_min; end if;
   select * into v from public.product_variants where code=trim(r.codigo);
   if not found then
    perform public.forma_admin_save_variant(jsonb_build_object('product_id',p.id,'code',trim(r.codigo),'name',coalesce(nullif(trim(coalesce(r.nombre,'')),''),trim(r.codigo)),
      'attributes',v_attr,'price',pg_temp.num(r.precio),'min_qty',v_min,'max_qty',v_max,'active',true));
    perform pg_temp.inf('D',r.fila,r.codigo,'ALTA',coalesce(nullif(trim(coalesce(r.nombre,'')),''),r.codigo)||' · '||coalesce(pg_temp.num(r.precio)::text,'a cotizar'));
   else
    d:=concat_ws('; ',case when v.name<>coalesce(nullif(trim(coalesce(r.nombre,'')),''),v.name) then 'nombre' end,case when pg_temp.attr_txt(v.attributes)<>pg_temp.attr_txt(v_attr) then 'características' end,
      case when v.price is distinct from pg_temp.num(r.precio) then 'PRECIO '||coalesce(v.price::text,'—')||' → '||coalesce(pg_temp.num(r.precio)::text,'—') end,
      case when v.min_qty is distinct from v_min or v.max_qty is distinct from v_max then 'tramo' end,case when not v.active then 'reactivada' end);
    if d<>'' then
     perform public.forma_admin_save_variant(jsonb_build_object('id',v.id,'product_id',p.id,'code',trim(r.codigo),'name',coalesce(nullif(trim(coalesce(r.nombre,'')),''),v.name),
       'attributes',v_attr,'price',pg_temp.num(r.precio),'min_qty',v_min,'max_qty',v_max,'active',true));
    end if;
    perform pg_temp.inf('D',r.fila,r.codigo,case when d<>'' then 'MODIFICACION' else 'SIN CAMBIOS' end,nullif(d,''));
   end if;
  exception when others then perform pg_temp.inf('D',r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;
 -- Productos de precio fijo creados como «configurado» (sin precio propio y con variantes): pasan a fijo.
 for r in select b.* from t_bc b join public.products x on x.master_code=trim(b.codigo) where upper(trim(coalesce(b.accion,'')))='CARGAR'
   and pg_temp.precio_tipo(b.forma_precio)='fixed' and x.pricing_type::text='configured' loop
  begin perform public.forma_admin_save_product(jsonb_build_object('id',(select id from public.products where master_code=trim(r.codigo)),'category_id',pg_temp.cat_id(r.categoria),
    'name',trim(r.nombre),'master_code',trim(r.codigo),'pricing_type','fixed','base_price',null));
  exception when others then perform pg_temp.inf(r.seccion,r.fila,r.codigo,'ERROR','paso a precio fijo: '||SQLERRM); end;
 end loop;

 -- F: conteo físico inicial (un solo movimiento «stock inicial» por ítem; nunca se repite).
 for r in select * from t_f where not exists(select 1 from t_inf i where i.seccion='F' and i.fila=t_f.fila and i.resultado='ERROR') order by fila loop
  begin
   select * into it from public.forma_inventory_items where code=trim(r.codigo);
   if not found then raise exception 'el ítem % no existe (revisá su fila en A o E)',r.codigo; end if;
   v_qty:=pg_temp.num(r.cantidad_contada);
   select sum(quantity_delta) into v_prev from public.forma_stock_movements where item_id=it.id and reason='stock_inicial';
   if v_prev is not null then
    if v_prev=v_qty then perform pg_temp.inf('F',r.fila,r.codigo,'SIN CAMBIOS','conteo inicial ya cargado: '||v_prev);
    else raise exception 'ya tiene conteo inicial (%); una diferencia se registra como «Corrección» en Inventario, no se vuelve a cargar',v_prev; end if;
   elsif v_qty=0 then perform pg_temp.inf('F',r.fila,r.codigo,'SIN ACCION','conteo 0: sin movimiento');
   else
    j:=public.forma_inventory_adjust_stock(it.id,v_qty,'stock_inicial');
    -- Trazabilidad: si la base ya tiene la columna de observación, se guarda fecha y responsable del conteo.
    if exists(select 1 from information_schema.columns where table_schema='public' and table_name='forma_stock_movements' and column_name='note') then
     select id into mv from public.forma_stock_movements where item_id=it.id and reason='stock_inicial' order by created_at desc limit 1;
     execute 'update public.forma_stock_movements set note=$1 where id=$2' using 'Conteo físico '||trim(r.fecha_conteo)||' · '||trim(r.contado_por)||coalesce(' · '||nullif(trim(coalesce(r.observaciones,'')),''),''),mv;
    end if;
    perform pg_temp.inf('F',r.fila,r.codigo,'ALTA','stock inicial '||v_qty||' '||it.unit||' (conteo '||trim(r.fecha_conteo)||', '||trim(r.contado_por)||')');
   end if;
  exception when others then perform pg_temp.inf('F',r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;

 -- DESACTIVAR (al final; nada se borra).
 for r in select 'A' s,fila,codigo from t_a where upper(trim(coalesce(accion,'')))='DESACTIVAR' union all select seccion,fila,codigo from t_bc where upper(trim(coalesce(accion,'')))='DESACTIVAR' loop
  begin
   select * into p from public.products where master_code=trim(r.codigo);
   if not found then perform pg_temp.inf(r.s,r.fila,r.codigo,'SIN ACCION','no existe en el catálogo: no se carga');
   elsif not p.active then perform pg_temp.inf(r.s,r.fila,r.codigo,'SIN CAMBIOS','ya estaba desactivado');
   else perform public.forma_admin_set_active('product',p.id,false); perform pg_temp.inf(r.s,r.fila,r.codigo,'DESACTIVACION',p.name); end if;
  exception when others then perform pg_temp.inf(r.s,r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;
 for r in select * from t_d where upper(trim(coalesce(accion,'')))='DESACTIVAR' and not exists(select 1 from t_inf i where i.seccion='D' and i.fila=t_d.fila and i.resultado='ERROR') loop
  begin
   select * into v from public.product_variants where code=trim(r.codigo);
   if not found then perform pg_temp.inf('D',r.fila,r.codigo,'SIN ACCION','no existe: no se carga');
   elsif not v.active then perform pg_temp.inf('D',r.fila,r.codigo,'SIN CAMBIOS','ya estaba desactivada');
   else perform public.forma_admin_set_active('variant',v.id,false); perform pg_temp.inf('D',r.fila,r.codigo,'DESACTIVACION',v.name); end if;
  exception when others then perform pg_temp.inf('D',r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;
 for r in select * from t_e where upper(trim(coalesce(accion,'')))='DESACTIVAR' loop
  begin
   select * into it from public.forma_inventory_items where code=trim(r.codigo);
   if not found then perform pg_temp.inf('E',r.fila,r.codigo,'SIN ACCION','no existe: no se carga');
   elsif not it.active then perform pg_temp.inf('E',r.fila,r.codigo,'SIN CAMBIOS','ya estaba desactivado');
   else update public.forma_inventory_items set active=false where id=it.id; perform pg_temp.inf('E',r.fila,r.codigo,'DESACTIVACION',it.name); end if;
  exception when others then perform pg_temp.inf('E',r.fila,r.codigo,'ERROR',SQLERRM); end;
 end loop;
 -- Filas pendientes (informativo).
 for r in select 'A' s,fila,codigo from t_a where upper(trim(coalesce(accion,''))) in ('','PENDIENTE') union all select seccion,fila,codigo from t_bc where upper(trim(coalesce(accion,''))) in ('','PENDIENTE')
   union all select 'D',fila,codigo from t_d where upper(trim(coalesce(accion,''))) in ('','PENDIENTE') union all select 'E',fila,codigo from t_e where upper(trim(coalesce(accion,''))) in ('','PENDIENTE') loop
  perform pg_temp.inf(r.s,r.fila,r.codigo,'PENDIENTE','sin decisión: no se carga');
 end loop;
end $$;

-- ===================== 3. VERIFICACIÓN CONTRA LA PLANILLA =====================
create or replace function pg_temp.verificar() returns void language plpgsql as $$
declare r record; p public.products%rowtype; v public.product_variants%rowtype; it public.forma_inventory_items%rowtype; v_attr jsonb; v_min int; v_max int; v_hay boolean;
begin
 delete from t_ver;
 for r in select 'A' s,fila,codigo,nombre,'fijo' fp,precio_venta precio,accion from t_a union all select seccion,fila,codigo,nombre,forma_precio,precio,accion from t_bc loop
  continue when upper(trim(coalesce(r.accion,''))) not in ('CARGAR','DESACTIVAR');
  select * into p from public.products where master_code=trim(r.codigo);
  if upper(trim(r.accion))='CARGAR' then
   if not found then insert into t_ver(seccion,fila,codigo,problema) values(r.s,r.fila,r.codigo,'no está en el catálogo');
   elsif not p.active or p.name<>trim(r.nombre) or p.pricing_type::text<>pg_temp.precio_tipo(r.fp)
     or (pg_temp.precio_tipo(r.fp)='fixed' and p.base_price is distinct from pg_temp.num(r.precio)) then
    insert into t_ver(seccion,fila,codigo,problema) values(r.s,r.fila,r.codigo,'difiere: activo='||p.active||' nombre='||p.name||' forma='||p.pricing_type||' precio='||coalesce(p.base_price::text,'—'));
   end if;
  elsif found and p.active then insert into t_ver(seccion,fila,codigo,problema) values(r.s,r.fila,r.codigo,'debía quedar desactivado'); end if;
 end loop;
 for r in select * from t_d where upper(trim(coalesce(accion,''))) in ('CARGAR','DESACTIVAR') loop
  select * into v from public.product_variants where code=trim(r.codigo); v_hay:=found;
  if upper(trim(r.accion))='CARGAR' then
   begin v_attr:=pg_temp.attrs(r.caracteristicas); exception when others then v_attr:=null; end;
   v_min:=pg_temp.num(r.desde)::int; v_max:=pg_temp.num(r.hasta)::int;
   if v_attr ? 'cantidad' or v_attr ? 'hojas' then v_min:=coalesce(v_attr->>'cantidad',v_attr->>'hojas')::int; v_max:=v_min; end if;
   if v_attr is null then insert into t_ver(seccion,fila,codigo,problema) values('D',r.fila,r.codigo,'características inválidas');
   elsif not v_hay then insert into t_ver(seccion,fila,codigo,problema) values('D',r.fila,r.codigo,'variante no cargada');
   elsif not v.active or v.price is distinct from pg_temp.num(r.precio) or pg_temp.attr_txt(v.attributes)<>pg_temp.attr_txt(v_attr) or v.min_qty is distinct from v_min or v.max_qty is distinct from v_max
     or v.product_id<>(select id from public.products where master_code=trim(r.codigo_producto)) then
    insert into t_ver(seccion,fila,codigo,problema) values('D',r.fila,r.codigo,'difiere: precio='||coalesce(v.price::text,'—')||' tramo='||coalesce(v.min_qty::text,'—')||'-'||coalesce(v.max_qty::text,'—'));
   end if;
  elsif v_hay and v.active then insert into t_ver(seccion,fila,codigo,problema) values('D',r.fila,r.codigo,'debía quedar desactivada'); end if;
 end loop;
 for r in select * from t_e where upper(trim(coalesce(accion,'')))='CARGAR' loop
  select * into it from public.forma_inventory_items where code=trim(r.codigo);
  if not found or not it.active or it.name<>trim(r.nombre) or it.unit<>trim(r.unidad) then insert into t_ver(seccion,fila,codigo,problema) values('E',r.fila,r.codigo,'insumo no cargado o distinto'); end if;
 end loop;
 for r in select * from t_f loop
  if coalesce((select sum(m.quantity_delta) from public.forma_stock_movements m join public.forma_inventory_items i on i.id=m.item_id where i.code=trim(r.codigo) and m.reason='stock_inicial'),0)<>coalesce(pg_temp.num(r.cantidad_contada),-1) then
   insert into t_ver(seccion,fila,codigo,problema) values('F',r.fila,r.codigo,'el stock inicial no coincide con el conteo');
  end if;
 end loop;
 for r in select a.* from t_a a where upper(trim(coalesce(a.accion,'')))='CARGAR' loop
  if not exists(select 1 from public.forma_stock_links l join public.products pr on pr.id=l.product_id where pr.master_code=trim(r.codigo) and l.active) then
   insert into t_ver(seccion,fila,codigo,problema) values('A',r.fila,r.codigo,'artículo sin vínculo de stock'); end if;
  if not pg_temp.vacio(r.codigo_barras) and not exists(select 1 from public.forma_product_codes b join public.products pr on pr.id=b.product_id where b.code=trim(r.codigo_barras) and pr.master_code=trim(r.codigo) and b.active) then
   insert into t_ver(seccion,fila,codigo,problema) values('A',r.fila,r.codigo,'código de barras no vinculado'); end if;
 end loop;
end $$;
