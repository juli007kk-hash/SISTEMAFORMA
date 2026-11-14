-- SISTEMA FORMA | Clientes recurrentes, códigos de producto existentes y unidad de cobro de impresiones.
-- 1) forma_create_order reutiliza el cliente (por id elegido o por teléfono) en lugar de crear uno nuevo en cada compra.
-- 2) forma_product_codes vincula códigos ya existentes (por ejemplo, de barras) con productos/variantes del catálogo actual.
-- 3) products.metadata.print_unit ('cara' | 'hoja') lo define administración; sin ese dato el cotizador no calcula importes.
-- No cambia precios, anticipos ni reglas comerciales.

-- Clave de teléfono: solo dígitos, sin prefijo internacional 54 / 9 / 0 inicial, últimos 10 dígitos.
create or replace function public.forma_phone_key(p text) returns text
language sql immutable set search_path='' as $$
 select nullif(right(regexp_replace(regexp_replace(coalesce(p,''),'\D','','g'),'^(00)?(54)?9?0?',''),10),'')
$$;
revoke all on function public.forma_phone_key(text) from public,anon;
grant execute on function public.forma_phone_key(text) to authenticated;
create index if not exists customers_phone_key_idx on public.customers(public.forma_phone_key(phone));

-- Igual a 20261104130000 salvo el bloque "Cliente" y customer_id en el resultado.
create or replace function public.forma_create_order(p_payload jsonb,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_uid uuid:=auth.uid();v_role text;v_key public.forma_idempotency%rowtype;
 v_hash text;v_customer uuid;v_order public.orders%rowtype;
 v_item jsonb;v_product public.products%rowtype;v_variant public.product_variants%rowtype;
 v_qty numeric;v_price numeric;v_line numeric;v_sub numeric:=0;v_delivery numeric;
 v_surcharge numeric;v_total numeric;v_paid numeric;v_deposit numeric;
 v_status text;v_delivery_type text;v_method uuid;v_quote boolean:=false;
 v_count integer:=0;v_multiplier numeric;v_base numeric;v_result jsonb;v_phone_key text;
begin
 if v_uid is null or p_request_id is null or p_payload is null or jsonb_typeof(p_payload)<>'object'
 then raise exception 'REQUEST_INVALID' using errcode='22023'; end if;
 select role into v_role from public.profiles where id=v_uid and active=true;
 if v_role not in ('admin','seller','representative') or v_role is null
 then raise exception 'FORBIDDEN' using errcode='42501'; end if;
 v_hash:=encode(extensions.digest(p_payload::text,'sha256'),'hex');
 insert into public.forma_idempotency(request_id,actor_id,kind,payload_hash)
 values(p_request_id,v_uid,'order_create',v_hash) on conflict(request_id) do nothing;
 select * into v_key from public.forma_idempotency where request_id=p_request_id for update;
 if v_key.actor_id is distinct from v_uid or v_key.kind<>'order_create' or v_key.payload_hash<>v_hash
 then raise exception 'REQUEST_ID_REUSED' using errcode='22023'; end if;
 if v_key.result is not null then return v_key.result || '{"replayed":true}'::jsonb; end if;
 if nullif(trim(p_payload#>>'{customer,full_name}'),'') is null or
 length(p_payload#>>'{customer,full_name}')>180
 then raise exception 'CUSTOMER_NAME_REQUIRED' using errcode='22023'; end if;
 if jsonb_typeof(p_payload->'items')<>'array' or jsonb_array_length(p_payload->'items')<1
 or jsonb_array_length(p_payload->'items')>100
 then raise exception 'INVALID_ITEMS' using errcode='22023'; end if;
 v_status:=coalesce(p_payload#>>'{order,status}','presupuesto');
 if v_status not in ('presupuesto','esperando_confirmacion','confirmado')
 then raise exception 'INVALID_STATUS' using errcode='22023'; end if;
 v_delivery_type:=coalesce(p_payload#>>'{order,delivery_type}','retiro');
 if v_delivery_type not in ('retiro','delivery','preventista')
 then raise exception 'INVALID_DELIVERY_TYPE' using errcode='22023'; end if;
 for v_item in select value from jsonb_array_elements(p_payload->'items') loop
  v_count:=v_count+1;
  if (v_item->>'product_id') is null then raise exception 'PRODUCT_REQUIRED'; end if;
  select * into v_product from public.products
   where id=(v_item->>'product_id')::uuid and active=true;
  if not found then raise exception 'PRODUCT_UNAVAILABLE'; end if;
  v_qty:=(v_item->>'quantity')::numeric;
  if v_qty is null or v_qty<=0 or v_qty>100000 or v_qty<>round(v_qty,3)
  then raise exception 'INVALID_QUANTITY'; end if;
  if v_item->>'variant_id' is not null then
   select * into v_variant from public.product_variants
    where id=(v_item->>'variant_id')::uuid and product_id=v_product.id and active=true;
   if not found then raise exception 'VARIANT_UNAVAILABLE'; end if;
   v_price:=v_variant.price;
   if v_product.slug='stickers-etiquetas' and v_variant.attributes->>'tipo'='adicional agua' then
    select price into v_base from public.product_variants where product_id=v_product.id
     and active=true and attributes->>'tipo'='base'
     and attributes->>'tamano'=v_variant.attributes->>'tamano' limit 1;
    if v_base is null then raise exception 'BASE_PRICE_MISSING'; end if;
    v_price:=v_price+v_base;
   end if;
   v_multiplier:=case when v_product.slug in ('encuadernado-espiral','wire-o')
     or v_variant.attributes ? 'cantidad' or v_variant.attributes ? 'hojas'
     then 1 else v_qty end;
  else
   v_variant:=null;
   v_price:=v_product.base_price;
   v_multiplier:=v_qty;
  end if;
  if v_price is null then
   if coalesce((v_item->>'is_quote')::boolean,false) is not true
   then raise exception 'QUOTE_REQUIRED'; end if;
   v_quote:=true;
  else
   v_line:=round(v_price*v_multiplier,2);
   if abs(coalesce((v_item->>'line_total')::numeric,-1)-v_line)>0.01
     or abs(coalesce((v_item->>'unit_price')::numeric,-1)-v_price)>0.01
   then raise exception 'PRICE_CHANGED'; end if;
   v_sub:=v_sub+v_line;
  end if;
 end loop;
 v_delivery:=coalesce((p_payload#>>'{order,delivery_amount}')::numeric,0);
 if v_delivery<0 or v_delivery>100000 or v_delivery<>round(v_delivery,2)
 then raise exception 'INVALID_DELIVERY_FEE'; end if;
 if v_delivery_type='retiro' and v_delivery<>0 then raise exception 'INVALID_DELIVERY_FEE'; end if;
 if v_delivery<>0 and not exists(
  select 1 from public.product_variants v join public.products p on p.id=v.product_id
  where p.slug='envios' and p.active and v.active and v.price=v_delivery)
 then raise exception 'DELIVERY_PRICE_CHANGED'; end if;
 v_surcharge:=coalesce((p_payload#>>'{order,surcharge_amount}')::numeric,0);
 if v_surcharge not in (0,round((v_sub+v_delivery)*0.12,2))
 then raise exception 'INVALID_SURCHARGE'; end if;
 v_total:=round(v_sub+v_delivery+v_surcharge,2);
 v_paid:=coalesce((p_payload#>>'{order,paid_amount}')::numeric,0);
 v_deposit:=case when v_total>50000 then round(v_total*0.5,2) else v_total end;
 if v_paid<0 or v_paid>v_total or v_paid<>round(v_paid,2)
 then raise exception 'INVALID_PAYMENT'; end if;
 if v_quote and (v_status<>'presupuesto' or v_paid<>0)
 then raise exception 'QUOTE_MUST_BE_APPROVED'; end if;
 if v_status='confirmado' and v_paid<v_deposit
 then raise exception 'DEPOSIT_REQUIRED'; end if;
 if v_paid>0 then
  v_method:=nullif(p_payload->>'payment_method_id','')::uuid;
  if v_method is null or not exists(select 1 from public.payment_methods where id=v_method and active)
  then raise exception 'INVALID_PAYMENT_METHOD'; end if;
 end if;
 -- Cliente: administración y ventas reutilizan el cliente elegido o el que ya tiene ese teléfono.
 -- Las preventistas conservan el comportamiento anterior (solo ven sus propios clientes).
 if v_role in ('admin','seller') then
  if nullif(p_payload#>>'{customer,id}','') is not null then
   select id into v_customer from public.customers where id=(p_payload#>>'{customer,id}')::uuid;
   if v_customer is null then raise exception 'CUSTOMER_NOT_FOUND' using errcode='22023'; end if;
  else
   v_phone_key:=public.forma_phone_key(p_payload#>>'{customer,phone}');
   if length(v_phone_key)>=8 then
    -- Se prefiere la ficha original del local (la más antigua no creada por una preventista).
    select c.id into v_customer from public.customers c where public.forma_phone_key(c.phone)=v_phone_key
    order by exists(select 1 from public.forma_representatives r where r.user_id=c.created_by), c.created_at asc limit 1;
   end if;
  end if;
 end if;
 if v_customer is null then
  insert into public.customers(full_name,phone,instagram,email,address,created_by)
  values(left(trim(p_payload#>>'{customer,full_name}'),180),
  nullif(left(trim(p_payload#>>'{customer,phone}'),50),''),
  nullif(left(trim(p_payload#>>'{customer,instagram}'),120),''),
  nullif(left(trim(p_payload#>>'{customer,email}'),180),''),
  nullif(left(trim(p_payload#>>'{customer,address}'),500),''),
  v_uid) returning id into v_customer;
 else
  -- Completa datos faltantes; la dirección se actualiza a la última indicada (la usa Entregas). El nombre no se pisa.
  update public.customers set
   phone=coalesce(phone,nullif(left(trim(p_payload#>>'{customer,phone}'),50),'')),
   instagram=coalesce(instagram,nullif(left(trim(p_payload#>>'{customer,instagram}'),120),'')),
   email=coalesce(email,nullif(left(trim(p_payload#>>'{customer,email}'),180),'')),
   address=coalesce(nullif(left(trim(p_payload#>>'{customer,address}'),500),''),address),
   updated_at=now()
  where id=v_customer;
 end if;
 insert into public.orders(customer_id,status,delivery_type,delivery_amount,subtotal,
 surcharge_amount,total,deposit_required,paid_amount,balance_due,notes,created_by,source_channel)
 values(v_customer,v_status,v_delivery_type,v_delivery,v_sub,v_surcharge,v_total,v_deposit,
 v_paid,v_total-v_paid,left(coalesce(p_payload#>>'{order,notes}',''),2000),v_uid,'staff')
 returning * into v_order;
 for v_item in select value from jsonb_array_elements(p_payload->'items') loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid;
  v_qty:=(v_item->>'quantity')::numeric;
  if v_item->>'variant_id' is not null then
   select * into v_variant from public.product_variants where id=(v_item->>'variant_id')::uuid;
   v_price:=v_variant.price;
   if v_product.slug='stickers-etiquetas' and v_variant.attributes->>'tipo'='adicional agua' then
    select price into v_base from public.product_variants where product_id=v_product.id
     and active and attributes->>'tipo'='base'
     and attributes->>'tamano'=v_variant.attributes->>'tamano' limit 1;
    v_price:=v_price+v_base;
   end if;
   v_multiplier:=case when v_product.slug in ('encuadernado-espiral','wire-o')
    or v_variant.attributes ? 'cantidad' or v_variant.attributes ? 'hojas'
    then 1 else v_qty end;
  else v_variant:=null;v_price:=v_product.base_price;v_multiplier:=v_qty;end if;
  insert into public.order_items(order_id,product_id,variant_id,product_name,product_code,
   configuration,quantity,unit_price,line_total,is_quote,notes)
  values(v_order.id,v_product.id,v_variant.id,v_product.name,
   coalesce(v_variant.code,v_product.master_code),
   coalesce(v_item->'configuration','{}'::jsonb),v_qty,v_price,
   case when v_price is null then null else round(v_price*v_multiplier,2) end,
   v_price is null,left(coalesce(v_item->>'notes',''),1000));
 end loop;
 if v_paid>0 then
  insert into public.payments(order_id,payment_method_id,amount,created_by)
  values(v_order.id,v_method,v_paid,v_uid);
 end if;
 insert into public.forma_order_events(order_id,event_type,actor_id,new_value)
 values(v_order.id,'order_created',v_uid,jsonb_build_object('status',v_status,'total',v_total));
 v_result:=jsonb_build_object('id',v_order.id,'order_number',v_order.order_number,
  'total',v_total,'paid_amount',v_paid,'balance_due',v_total-v_paid,'customer_id',v_customer,'replayed',false);
 update public.forma_idempotency set result=v_result where request_id=p_request_id;
 return v_result;
end $$;
revoke all on function public.forma_create_order(jsonb,uuid) from public,anon;
grant execute on function public.forma_create_order(jsonb,uuid) to authenticated;

-- Búsqueda de clientes (nombre o teléfono) con su frecuencia de compra.
create or replace function public.forma_customer_search(p_q text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_q text:=nullif(trim(left(coalesce(p_q,''),80)),''); v_digits text; v_rows jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller') then
  raise exception 'Sin permisos para clientes' using errcode='42501'; end if;
 if v_q is null or length(v_q)<2 then return '[]'::jsonb; end if;
 v_digits:=regexp_replace(v_q,'\D','','g');
 select coalesce(jsonb_agg(x order by (x->>'last_order_at') desc nulls last),'[]'::jsonb) into v_rows from (
  select jsonb_build_object('id',c.id,'full_name',c.full_name,'phone',c.phone,'instagram',c.instagram,'email',c.email,'address',c.address,
   'orders_count',(select count(*) from public.orders o where o.customer_id=c.id and o.status<>'cancelado'),
   'last_order_at',(select max(o.created_at) from public.orders o where o.customer_id=c.id)) x
  from public.customers c
  where (length(v_digits)>=3 and regexp_replace(coalesce(c.phone,''),'\D','','g') like '%'||v_digits||'%')
     or (length(v_digits)<3 and c.full_name ilike '%'||replace(replace(v_q,'%',''),'_','')||'%')
  order by (select max(o.created_at) from public.orders o where o.customer_id=c.id) desc nulls last, c.created_at desc
  limit 15) s;
 return v_rows;
end $$;
revoke all on function public.forma_customer_search(text) from public,anon;
grant execute on function public.forma_customer_search(text) to authenticated;

-- Historial del cliente con renglones y configuraciones para repetir una compra (los precios se recalculan al repetir).
create or replace function public.forma_customer_history(p_customer_id uuid) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller') then
  raise exception 'Sin permisos para clientes' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(x order by x->>'created_at' desc),'[]'::jsonb) from (
  select jsonb_build_object('id',o.id,'order_number',o.order_number,'created_at',o.created_at,'status',o.status,'total',o.total,
   'balance_due',o.balance_due,'items',(select coalesce(jsonb_agg(jsonb_build_object('product_id',i.product_id,'variant_id',i.variant_id,
     'product_name',i.product_name,'product_code',i.product_code,'configuration',i.configuration,'quantity',i.quantity,
     'line_total',i.line_total,'is_quote',i.is_quote,'notes',i.notes) order by i.created_at),'[]'::jsonb) from public.order_items i where i.order_id=o.id)) x
  from public.orders o where o.customer_id=p_customer_id order by o.created_at desc limit 12) s);
end $$;
revoke all on function public.forma_customer_history(uuid) from public,anon;
grant execute on function public.forma_customer_history(uuid) to authenticated;

-- Códigos existentes (por ejemplo, de barras) vinculados al catálogo. No reemplazan los códigos internos.
create table if not exists public.forma_product_codes(
 code text primary key check(code ~ '^[A-Za-z0-9._-]{1,64}$'),
 product_id uuid not null references public.products(id),
 variant_id uuid references public.product_variants(id),
 active boolean not null default true,
 created_by uuid references public.profiles(id),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now());
alter table public.forma_product_codes enable row level security;
revoke all on public.forma_product_codes from anon,authenticated;
grant select on public.forma_product_codes to authenticated;
drop policy if exists forma_product_codes_read on public.forma_product_codes;
create policy forma_product_codes_read on public.forma_product_codes for select to authenticated
 using(coalesce(public.forma_current_role(),'') in ('admin','seller','cashier','representative'));

create or replace function public.forma_admin_link_code(p_code text,p_internal text,p_replace boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_code text:=trim(coalesce(p_code,'')); v_int text:=trim(coalesce(p_internal,'')); v_prod uuid; v_var uuid; v_old public.forma_product_codes%rowtype;
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración vincula códigos' using errcode='42501'; end if;
 if v_code !~ '^[A-Za-z0-9._-]{1,64}$' then raise exception 'CODIGO_INVALIDO: solo letras, números, punto, guion y guion bajo' using errcode='22023'; end if;
 if exists(select 1 from public.product_variants where code=v_code) or exists(select 1 from public.products where master_code=v_code) then
  raise exception 'CODIGO_INTERNO: ese código ya identifica a un producto del catálogo; no hace falta vincularlo' using errcode='23505'; end if;
 select id,product_id into v_var,v_prod from public.product_variants where code=v_int and active;
 if v_var is null then select id into v_prod from public.products where master_code=v_int and active; end if;
 if v_prod is null then raise exception 'PRODUCTO_NO_ENCONTRADO: no hay un producto activo con el código interno %',v_int using errcode='22023'; end if;
 select * into v_old from public.forma_product_codes where code=v_code for update;
 if found and v_old.active and (v_old.product_id,v_old.variant_id) is distinct from (v_prod,v_var) and not coalesce(p_replace,false) then
  raise exception 'CODIGO_YA_VINCULADO: ese código ya está vinculado a otro producto' using errcode='23505'; end if;
 insert into public.forma_product_codes(code,product_id,variant_id,active,created_by)
 values(v_code,v_prod,v_var,true,auth.uid())
 on conflict(code) do update set product_id=excluded.product_id,variant_id=excluded.variant_id,active=true,updated_at=now();
 return jsonb_build_object('code',v_code,'product_id',v_prod,'variant_id',v_var);
end $$;
revoke all on function public.forma_admin_link_code(text,text,boolean) from public,anon;
grant execute on function public.forma_admin_link_code(text,text,boolean) to authenticated;

create or replace function public.forma_admin_unlink_code(p_code text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración vincula códigos' using errcode='42501'; end if;
 update public.forma_product_codes set active=false,updated_at=now() where code=trim(coalesce(p_code,''));
 return jsonb_build_object('code',p_code,'unlinked',found);
end $$;
revoke all on function public.forma_admin_unlink_code(text) from public,anon;
grant execute on function public.forma_admin_unlink_code(text) to authenticated;

-- Importación de una lista "código existente ; código interno": informa cada fila, sin reemplazar vínculos.
create or replace function public.forma_admin_link_codes(p_rows jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare r jsonb; v_out jsonb:='[]'::jsonb;
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración vincula códigos' using errcode='42501'; end if;
 if jsonb_typeof(p_rows)<>'array' or jsonb_array_length(p_rows)>500 then raise exception 'Lista inválida (hasta 500 filas)' using errcode='22023'; end if;
 for r in select value from jsonb_array_elements(p_rows) loop
  begin
   perform public.forma_admin_link_code(r->>'code',r->>'internal',false);
   v_out:=v_out||jsonb_build_object('code',r->>'code','ok',true);
  exception when others then
   v_out:=v_out||jsonb_build_object('code',r->>'code','ok',false,'error',regexp_replace(SQLERRM,'^[A-Z_]+:\s*',''));
  end;
 end loop;
 return v_out;
end $$;
revoke all on function public.forma_admin_link_codes(jsonb) from public,anon;
grant execute on function public.forma_admin_link_codes(jsonb) to authenticated;

-- Unidad de cobro de impresiones: la define administración (no se asume).
create or replace function public.forma_admin_set_print_unit(p_product_id uuid,p_unit text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 if p_unit is not null and p_unit not in ('cara','hoja') then raise exception 'Unidad inválida: cara u hoja' using errcode='22023'; end if;
 update public.products set metadata=case when p_unit is null then metadata-'print_unit' else jsonb_set(metadata,'{print_unit}',to_jsonb(p_unit)) end,
  updated_at=now() where id=p_product_id;
 if not found then raise exception 'Producto inexistente' using errcode='22023'; end if;
 return jsonb_build_object('product_id',p_product_id,'print_unit',p_unit);
end $$;
revoke all on function public.forma_admin_set_print_unit(uuid,text) from public,anon;
grant execute on function public.forma_admin_set_print_unit(uuid,text) to authenticated;

-- Tablero de producción: igual a 20261106130000 (sin importes para producción) + indicaciones del renglón,
-- observaciones del pedido y tipo de entrega, para que las características lleguen completas al trabajo y a la orden impresa.
CREATE OR REPLACE FUNCTION public.forma_production_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_jobs jsonb; v_staff jsonb; v_counts jsonb; v_money boolean;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permisos para producción' using errcode='42501'; end if;
 v_money:=public.forma_current_role() in ('admin','seller');
 insert into public.forma_production_jobs(order_item_id,priority,status)
 select i.id,case when o.urgent then 10 else 0 end,'queued'
 from public.order_items i join public.orders o on o.id=i.order_id
 where o.status in ('confirmado','en_produccion')
 and o.paid_amount>=greatest(0,o.deposit_required)
 and i.is_quote=false
 on conflict(order_item_id) do nothing;
 select coalesce(jsonb_agg(to_jsonb(j) order by j.priority desc,j.created_at asc),'[]'::jsonb)
 into v_jobs from (
 select p.id,p.order_item_id,p.assigned_to,p.priority,p.status,p.due_at,p.started_at,p.finished_at,p.notes,
 i.order_id,i.product_name,i.product_code,i.quantity,i.configuration,i.notes item_notes,
 o.notes order_notes,o.delivery_type,
 o.order_number,o.status order_status,o.urgent,
 case when v_money then o.paid_amount end paid_amount,
 case when v_money then o.deposit_required end deposit_required,
 o.paid_amount>=greatest(0,o.deposit_required) payment_ok,
 o.created_at,
 c.full_name customer_name,coalesce(pr.display_name,pr.email) assignee_name
 from public.forma_production_jobs p
 join public.order_items i on i.id=p.order_item_id
 join public.orders o on o.id=i.order_id
 left join public.customers c on c.id=o.customer_id
 left join public.profiles pr on pr.id=p.assigned_to
 where o.status not in ('cancelado','presupuesto','esperando_confirmacion','entregado','enviado')
 order by p.priority desc,o.created_at asc limit 120
 ) j;
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',coalesce(display_name,email),'role',role) order by coalesce(display_name,email)),'[]'::jsonb)
 into v_staff from public.profiles where active and role in ('admin','seller','production');
 select jsonb_build_object(
 'queued',count(*) filter(where status='queued'),
 'in_progress',count(*) filter(where status='in_progress'),
 'proof_pending',count(*) filter(where status='proof_pending'),
 'approved',count(*) filter(where status='approved'),
 'blocked',count(*) filter(where status='blocked'),
 'completed',count(*) filter(where status='completed')
 ) into v_counts from public.forma_production_jobs;
 return jsonb_build_object('jobs',v_jobs,'staff',v_staff,'counts',v_counts);
end $function$
;

-- Tipo operativo del producto (definido por administración; no cambia precios ni reglas):
-- stock = artículo físico con stock · servicio = servicio configurable · personalizado = producto personalizado con producción
-- medida = fabricación por medidas y materiales · diseno = servicio profesional de diseño.
create or replace function public.forma_admin_set_product_kind(p_product_id uuid,p_kind text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 if p_kind is not null and p_kind not in ('stock','servicio','personalizado','medida','diseno') then raise exception 'Tipo inválido' using errcode='22023'; end if;
 update public.products set metadata=case when p_kind is null then metadata-'kind' else jsonb_set(metadata,'{kind}',to_jsonb(p_kind)) end,
  updated_at=now() where id=p_product_id;
 if not found then raise exception 'Producto inexistente' using errcode='22023'; end if;
 return jsonb_build_object('product_id',p_product_id,'kind',p_kind);
end $$;
revoke all on function public.forma_admin_set_product_kind(uuid,text) from public,anon;
grant execute on function public.forma_admin_set_product_kind(uuid,text) to authenticated;
-- ===== Reglas comerciales confirmadas (14/11/2026) =====
-- Impresiones: se cobran POR CARA IMPRESA (simple/doble y B/N/color con tarifas y tramos propios, ya cargados en variantes).
-- Solo se marcan los productos de impresión confirmados; fotocopias y papeles especiales quedan para definir.
update public.products set metadata=jsonb_set(metadata,'{print_unit}','"cara"'::jsonb),updated_at=now()
 where slug in ('impresiones-a4','impresiones-a5','impresiones-oficio') and not (metadata ? 'print_unit');

-- Unidad de venta distinta de la unidad de consumo: una receta puede consumir por unidad vendida (por defecto)
-- o por HOJA FÍSICA (impresiones cobradas por cara que gastan papel por hoja: dato guardado en el renglón).
alter table public.forma_material_recipes add column if not exists basis text not null default 'unidad';
do $$ begin
 if not exists(select 1 from pg_constraint where conname='forma_material_recipes_basis_check') then
  alter table public.forma_material_recipes add constraint forma_material_recipes_basis_check check(basis in ('unidad','hoja_fisica'));
 end if; end $$;
create or replace function public.forma_recipe_quantity(p_basis text,p_quantity numeric,p_conf jsonb) returns numeric
language sql immutable set search_path='' as $$
 select case when p_basis='hoja_fisica' and coalesce(p_conf->>'hojas_fisicas','') ~ '^\d+(\.\d+)?$'
  then (p_conf->>'hojas_fisicas')::numeric else p_quantity end
$$;
revoke all on function public.forma_recipe_quantity(text,numeric,jsonb) from public,anon;
grant execute on function public.forma_recipe_quantity(text,numeric,jsonb) to authenticated;
create or replace function public.forma_recipe_set_basis(p_recipe_id uuid,p_basis text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 if public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración configura recetas' using errcode='42501'; end if;
 if p_basis not in ('unidad','hoja_fisica') then raise exception 'Base de consumo inválida' using errcode='22023'; end if;
 update public.forma_material_recipes set basis=p_basis,updated_by=auth.uid(),updated_at=now() where id=p_recipe_id;
 if not found then raise exception 'Receta inexistente' using errcode='22023'; end if;
 return jsonb_build_object('id',p_recipe_id,'basis',p_basis);
end $$;
revoke all on function public.forma_recipe_set_basis(uuid,text) from public,anon;
grant execute on function public.forma_recipe_set_basis(uuid,text) to authenticated;

-- Igual a 20261021035439 salvo la cantidad de consumo (forma_recipe_quantity).
CREATE OR REPLACE FUNCTION public.forma_recipe_job_preview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_data jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permiso de producción' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'job_id',j.id,'configured',exists(select 1 from public.forma_material_recipes r where r.product_id=oi.product_id and
   (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))),
 'already_applied',exists(select 1 from public.forma_recipe_job_applications a where a.job_id=j.id),
 'materials',coalesce((select jsonb_agg(jsonb_build_object(
   'id',r.item_id,'name',m.name,'unit',m.unit,
   'required',round(r.quantity_per_unit*public.forma_recipe_quantity(r.basis,oi.quantity,oi.configuration),3),
   'manual',coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0),
   'pending',greatest(0,round(r.quantity_per_unit*public.forma_recipe_quantity(r.basis,oi.quantity,oi.configuration),3)-coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0)),
   'stock',coalesce((select sum(sm.quantity_delta) from public.forma_stock_movements sm where sm.item_id=r.item_id),0)
 ) order by m.name)
 from public.forma_material_recipes r join public.forma_inventory_items m on m.id=r.item_id
 where r.product_id=oi.product_id and
  (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))
 ),'[]'::jsonb)
 ) order by j.updated_at desc),'[]'::jsonb) into v_data
 from public.forma_production_jobs j join public.order_items oi on oi.id=j.order_item_id
 join public.orders o on o.id=oi.order_id
 where o.status not in ('cancelado','presupuesto','esperando_confirmacion') ;
 return v_data;
end $function$;

-- Igual a 202610190021 salvo la cantidad de consumo (forma_recipe_quantity) y su registro en la constancia.
create or replace function public.forma_apply_job_recipe(p_job_id uuid)
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $function$
declare v_job public.forma_production_jobs%rowtype;
 v_oi public.order_items%rowtype;v_order public.orders%rowtype;
 v_rec record;v_before numeric;v_pending numeric;v_used numeric;
 v_move uuid;v_snapshot jsonb:='[]'::jsonb;v_count integer:=0;
begin
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo inexistente'; end if;
 if exists(select 1 from public.forma_recipe_job_applications where job_id=p_job_id) then
  return jsonb_build_object('already_applied',true);
 end if;
 select * into v_oi from public.order_items where id=v_job.order_item_id;
 select * into v_order from public.orders where id=v_oi.order_id for update;
 if v_order.status not in ('confirmado','en_produccion','listo') or v_order.paid_amount<v_order.deposit_required
 then raise exception 'Pedido no habilitado para producción'; end if;
 -- Bloquear las recetas seleccionadas mientras se realiza el consumo.
 for v_rec in
  select r.item_id,r.quantity_per_unit,r.basis,m.name,m.unit,m.active,m.branch_id
  from public.forma_material_recipes r join public.forma_inventory_items m on m.id=r.item_id
  where r.product_id=v_oi.product_id and
   (r.variant_id=v_oi.variant_id or (r.variant_id is null and not exists(
    select 1 from public.forma_material_recipes x where x.variant_id=v_oi.variant_id)))
  order by r.item_id for share of r
 loop
  v_count:=v_count+1;
  if not v_rec.active then raise exception 'El insumo % está inactivo',v_rec.name; end if;
  if v_rec.branch_id is not null and v_order.branch_id is not null and v_rec.branch_id<>v_order.branch_id
  then raise exception 'El insumo % pertenece a otra sucursal',v_rec.name; end if;
  -- Limita cantidades a la precisión real del inventario.
  if v_rec.quantity_per_unit*public.forma_recipe_quantity(v_rec.basis,v_oi.quantity,v_oi.configuration)<>round(v_rec.quantity_per_unit*public.forma_recipe_quantity(v_rec.basis,v_oi.quantity,v_oi.configuration),3)
  then raise exception 'La receta de % necesita más de tres decimales para este pedido',v_rec.name; end if;
  select coalesce(sum(u.quantity),0) into v_used from public.forma_production_material_usages u
  where u.job_id=p_job_id and u.item_id=v_rec.item_id;
  v_pending:=greatest(0,round(v_rec.quantity_per_unit*public.forma_recipe_quantity(v_rec.basis,v_oi.quantity,v_oi.configuration),3)-v_used);
  v_snapshot:=v_snapshot||jsonb_build_array(jsonb_build_object('item_id',v_rec.item_id,'per_unit',v_rec.quantity_per_unit,
    'order_quantity',v_oi.quantity,'basis',v_rec.basis,'consumption_quantity',public.forma_recipe_quantity(v_rec.basis,v_oi.quantity,v_oi.configuration),'required',round(v_rec.quantity_per_unit*public.forma_recipe_quantity(v_rec.basis,v_oi.quantity,v_oi.configuration),3),'already_consumed',v_used,'auto_consumed',v_pending));
  if v_pending>0 then
   perform 1 from public.forma_inventory_items where id=v_rec.item_id for update;
   select coalesce(sum(quantity_delta),0) into v_before from public.forma_stock_movements where item_id=v_rec.item_id;
   if v_before<v_pending then raise exception 'Stock insuficiente para %: requiere % % y hay %',v_rec.name,v_pending,v_rec.unit,v_before; end if;
   insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
   values(v_rec.item_id,-v_pending,'consumo',v_order.id,auth.uid()) returning id into v_move;
   insert into public.forma_production_material_usages(request_key,job_id,item_id,stock_movement_id,quantity,created_by)
   values(gen_random_uuid(),p_job_id,v_rec.item_id,v_move,v_pending,auth.uid());
  end if;
 end loop;
 if v_count>0 then
  insert into public.forma_recipe_job_applications(job_id,applied_by,recipe_snapshot) values(p_job_id,auth.uid(),v_snapshot);
 end if;
 return jsonb_build_object('configured',v_count>0,'items',v_count,'snapshot',v_snapshot);
end $function$;

revoke all on function public.forma_apply_job_recipe(uuid) from public,anon,authenticated;

-- Historial de cambios de precios (variantes y precio base de productos), sin borrar nada.
create table if not exists public.forma_price_history(
 id uuid primary key default gen_random_uuid(),
 product_id uuid not null references public.products(id),
 variant_id uuid references public.product_variants(id),
 old_price numeric(14,2),new_price numeric(14,2),
 changed_by uuid,changed_at timestamptz not null default now());
alter table public.forma_price_history enable row level security;
revoke all on public.forma_price_history from anon,authenticated;
grant select on public.forma_price_history to authenticated;
drop policy if exists forma_price_history_read on public.forma_price_history;
create policy forma_price_history_read on public.forma_price_history for select to authenticated using(public.forma_current_role()='admin');
create or replace function public.forma_log_price_change() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 -- Cada tabla tiene su propio campo de precio: se evalúa por separado (PL/pgSQL no corta el AND entre campos de registro).
 if tg_table_name='product_variants' then
  if new.price is distinct from old.price then
   insert into public.forma_price_history(product_id,variant_id,old_price,new_price,changed_by) values(new.product_id,new.id,old.price,new.price,auth.uid());
  end if;
 elsif tg_table_name='products' then
  if new.base_price is distinct from old.base_price then
   insert into public.forma_price_history(product_id,old_price,new_price,changed_by) values(new.id,old.base_price,new.base_price,auth.uid());
  end if;
 end if;
 return new;
end $$;
revoke all on function public.forma_log_price_change() from public,anon,authenticated;
drop trigger if exists forma_log_variant_price on public.product_variants;
create trigger forma_log_variant_price after update of price on public.product_variants for each row execute function public.forma_log_price_change();
drop trigger if exists forma_log_product_price on public.products;
create trigger forma_log_product_price after update of base_price on public.products for each row execute function public.forma_log_price_change();

-- Tramos por cantidad sin superposición: dos variantes activas del mismo producto y las mismas características
-- (sin contar "tramo") no pueden tener intervalos explícitos que se pisen. Una variante sin intervalo es el precio base.
create or replace function public.forma_guard_variant_tiers() returns trigger
language plpgsql set search_path='' as $$
declare v_other record;
begin
 if not new.active or (new.min_qty is null and new.max_qty is null) then return new; end if;
 select v.code,v.min_qty,v.max_qty into v_other from public.product_variants v
 where v.product_id=new.product_id and v.id<>new.id and v.active and (v.min_qty is not null or v.max_qty is not null)
  and (v.attributes-'tramo')=(new.attributes-'tramo')
  and coalesce(v.min_qty,0)<=coalesce(new.max_qty,2147483647) and coalesce(new.min_qty,0)<=coalesce(v.max_qty,2147483647)
 limit 1;
 if found then raise exception 'TRAMO_SUPERPUESTO: el intervalo se pisa con la variante % (% a %)',v_other.code,coalesce(v_other.min_qty,0),coalesce(v_other.max_qty::text,'sin límite') using errcode='23514'; end if;
 return new;
end $$;
revoke all on function public.forma_guard_variant_tiers() from public,anon,authenticated;
drop trigger if exists forma_guard_variant_tiers on public.product_variants;
create trigger forma_guard_variant_tiers before insert or update of min_qty,max_qty,attributes,active on public.product_variants
for each row execute function public.forma_guard_variant_tiers();