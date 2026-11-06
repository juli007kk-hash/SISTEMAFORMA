-- SISTEMA FORMA | Sprint 1 | Corrección de forma_create_order.
-- La migración 202610170003 llama a digest() sin esquema; con search_path vacío
-- falla en una base reconstruida ("function digest does not exist").
-- Se redefine la función de forma idéntica, cambiando solo digest -> extensions.digest,
-- tal como está hoy en FORMA PRUEBAS (verificado contra el respaldo del 04/11/2026).
-- Firma, SECURITY DEFINER, search_path, lógica y permisos se mantienen sin cambios.
create or replace function public.forma_create_order(p_payload jsonb,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_uid uuid:=auth.uid();v_role text;v_key public.forma_idempotency%rowtype;
 v_hash text;v_customer uuid;v_order public.orders%rowtype;
 v_item jsonb;v_product public.products%rowtype;v_variant public.product_variants%rowtype;
 v_qty numeric;v_price numeric;v_line numeric;v_sub numeric:=0;v_delivery numeric;
 v_surcharge numeric;v_total numeric;v_paid numeric;v_deposit numeric;
 v_status text;v_delivery_type text;v_method uuid;v_quote boolean:=false;
 v_count integer:=0;v_multiplier numeric;v_base numeric;v_result jsonb;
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
 insert into public.customers(full_name,phone,instagram,email,address,created_by)
 values(left(trim(p_payload#>>'{customer,full_name}'),180),
 nullif(left(trim(p_payload#>>'{customer,phone}'),50),''),
 nullif(left(trim(p_payload#>>'{customer,instagram}'),120),''),
 nullif(left(trim(p_payload#>>'{customer,email}'),180),''),
 nullif(left(trim(p_payload#>>'{customer,address}'),500),''),
 v_uid) returning id into v_customer;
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
  'total',v_total,'paid_amount',v_paid,'balance_due',v_total-v_paid,'replayed',false);
 update public.forma_idempotency set result=v_result where request_id=p_request_id;
 return v_result;
end $$;
revoke all on function public.forma_create_order(jsonb,uuid) from public,anon;
grant execute on function public.forma_create_order(jsonb,uuid) to authenticated;
