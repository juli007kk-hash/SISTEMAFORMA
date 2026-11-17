-- SISTEMA FORMA | Entrega 1: motor de precios único en el servidor. Solo local hasta su autorización.
-- Problema corregido: forma_create_order aceptaba cualquier variante activa sin verificar que la cantidad correspondiera
-- a su tramo (min_qty/max_qty) ni a su paquete (cantidad/hojas). Ahora una sola función calcula y valida cada renglón:
-- la usan el alta de pedidos, la recotización y la consulta de precio oficial (pantallas y futuros canales).
-- Las reglas especiales que estaban fijas por nombre de producto pasan a datos del producto (metadata):
--   addon      = adicional que suma el precio base de la misma medida (stickers «adicional agua»)
--   qty_mode   = 'measure': la cantidad es una medida que elige el tramo y NO multiplica (espiral y wire-o por hojas)
--   delivery_fee = producto de envío (sus variantes son los costos de envío válidos)
--   unit_label = cómo se nombra la unidad de cobro en pantalla
-- No cambia ningún precio, la política de anticipo ni el recargo por cuotas.

-- ---------- Reglas existentes cargadas como datos (idempotente; no toca precios) ----------
update public.products set metadata=metadata||'{"addon":{"attr":"tipo","value":"adicional agua","base":"base","match":["tamano"]},"unit_label":"plancha"}'::jsonb,updated_at=now()
 where slug='stickers-etiquetas' and not (metadata ? 'addon');
update public.products set metadata=metadata||'{"qty_mode":"measure","unit_label":"hoja a encuadernar"}'::jsonb,updated_at=now()
 where slug in ('encuadernado-espiral','wire-o') and not (metadata ? 'qty_mode');
update public.products set metadata=metadata||'{"delivery_fee":true}'::jsonb,updated_at=now()
 where slug='envios' and not (metadata ? 'delivery_fee');
update public.products set metadata=metadata||'{"unit_label":"fotografía"}'::jsonb,updated_at=now()
 where slug='fotos' and not (metadata ? 'unit_label');

-- ---------- Elegir la variante oficial a partir de las características y la cantidad ----------
-- Igual que la pantalla: variantes cuyas características (sin «tramo») coinciden; primero la que contiene la cantidad
-- en su tramo (la de mínimo mayor), si no la que no tiene tramo. Devuelve null si no hay precio para esa combinación.
create or replace function public.forma_price_resolve(p_product_id uuid,p_attributes jsonb,p_qty numeric) returns uuid
language sql stable security definer set search_path='' as $$
 with c as (
  select v.id,v.min_qty,v.max_qty from public.product_variants v
  where v.product_id=p_product_id and v.active
   and not exists(select 1 from jsonb_object_keys(v.attributes-'tramo') k(k) where coalesce(p_attributes,'{}'::jsonb)->>k.k is distinct from v.attributes->>k.k))
 select id from (
  select id,1 o,coalesce(min_qty,0) m from c where (min_qty is not null or max_qty is not null) and coalesce(min_qty,0)<=p_qty and p_qty<=coalesce(max_qty,2147483647)
  union all select id,2,0 from c where min_qty is null and max_qty is null) x
 order by o,m desc limit 1
$$;
revoke all on function public.forma_price_resolve(uuid,jsonb,numeric) from public,anon;
grant execute on function public.forma_price_resolve(uuid,jsonb,numeric) to authenticated;

-- ---------- Precio oficial de un renglón (valida tramo, paquete y regla del producto) ----------
create or replace function public.forma_price_line(p_product_id uuid,p_variant_id uuid,p_qty numeric) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare p public.products%rowtype; v public.product_variants%rowtype; a jsonb; v_base numeric; v_price numeric; v_mult numeric; v_pack text;
begin
 if p_qty is null or p_qty<=0 or p_qty>100000 or p_qty<>round(p_qty,3) then raise exception 'INVALID_QUANTITY' using errcode='22023'; end if;
 select * into p from public.products where id=p_product_id and active;
 if not found then raise exception 'PRODUCT_UNAVAILABLE' using errcode='22023'; end if;
 if p.pricing_type='quote' then return jsonb_build_object('quote',true,'reason','quote','code',p.master_code); end if;
 if p_variant_id is null then
  if p.base_price is null then return jsonb_build_object('quote',true,'reason','missing','code',p.master_code); end if;
  return jsonb_build_object('quote',false,'unit_price',p.base_price,'multiplier',p_qty,'line_total',round(p.base_price*p_qty,2),
   'code',p.master_code,'variant_id',null,'unit_label',coalesce(p.metadata->>'unit_label','unidad'));
 end if;
 select * into v from public.product_variants where id=p_variant_id and product_id=p.id and active;
 if not found then raise exception 'VARIANT_UNAVAILABLE' using errcode='22023'; end if;
 if v.price is null then return jsonb_build_object('quote',true,'reason','missing','code',v.code); end if;
 v_price:=v.price;
 -- Adicional que suma el precio base de la misma medida (regla en datos del producto).
 a:=p.metadata->'addon';
 if jsonb_typeof(a)='object' and v.attributes->>(a->>'attr') = a->>'value' then
  select x.price into v_base from public.product_variants x
  where x.product_id=p.id and x.active and x.attributes->>(a->>'attr') = a->>'base'
   and not exists(select 1 from jsonb_array_elements_text(coalesce(a->'match','[]'::jsonb)) k(k) where x.attributes->>k.k is distinct from v.attributes->>k.k)
  limit 1;
  if v_base is null then raise exception 'BASE_PRICE_MISSING' using errcode='23514'; end if;
  v_price:=v_price+v_base;
 end if;
 -- Paquete (cantidad u hojas): la cantidad debe ser exactamente la del paquete y se cobra una vez.
 if v.attributes ? 'cantidad' or v.attributes ? 'hojas' then
  v_pack:=coalesce(v.attributes->>'cantidad',v.attributes->>'hojas');
  if v_pack !~ '^[0-9]+(\.[0-9]+)?$' then raise exception 'PAQUETE_INVALIDO: la variante % no tiene una cantidad de paquete válida',v.code using errcode='23514'; end if;
  if p_qty<>v_pack::numeric then
   raise exception 'CANTIDAD_DE_PAQUETE: esta opción es un paquete de % (se pidió %)',v_pack,p_qty using errcode='23514'; end if;
  v_mult:=1;
 elsif p.metadata->>'qty_mode'='measure' then v_mult:=1;
 else v_mult:=p_qty; end if;
 -- Tramo: la cantidad debe estar dentro del tramo de la variante, y no puede usarse el precio sin tramo
 -- cuando existe un tramo de la misma combinación que contiene la cantidad.
 if (v.min_qty is not null and p_qty<v.min_qty) or (v.max_qty is not null and p_qty>v.max_qty) then
  raise exception 'TRAMO_INCORRECTO: la cantidad % no corresponde al tramo % a %',p_qty,coalesce(v.min_qty,1),coalesce(v.max_qty::text,'sin límite') using errcode='23514'; end if;
 if v.min_qty is null and v.max_qty is null and exists(select 1 from public.product_variants x where x.product_id=p.id and x.active and x.id<>v.id
   and (x.min_qty is not null or x.max_qty is not null) and (x.attributes-'tramo')=(v.attributes-'tramo')
   and coalesce(x.min_qty,0)<=p_qty and p_qty<=coalesce(x.max_qty,2147483647)) then
  raise exception 'TRAMO_INCORRECTO: para % corresponde otro tramo de precio',p_qty using errcode='23514'; end if;
 return jsonb_build_object('quote',false,'unit_price',v_price,'multiplier',v_mult,'line_total',round(v_price*v_mult,2),
  'code',v.code,'variant_id',v.id,'min_qty',v.min_qty,'max_qty',v.max_qty,
  'unit_label',coalesce(p.metadata->>'unit_label',case when p.metadata->>'print_unit'='cara' then 'cara impresa' when v_mult=1 and p_qty>1 then 'trabajo' else 'unidad' end));
end $$;
revoke all on function public.forma_price_line(uuid,uuid,numeric) from public,anon;
grant execute on function public.forma_price_line(uuid,uuid,numeric) to authenticated;

-- ---------- Consulta de precio oficial (sin crear nada) ----------
-- items: [{product_id, variant_id? | attributes?, quantity}]; options: {delivery_amount, installments}.
-- Devuelve cada renglón con su precio o su motivo de rechazo, y los totales con la política vigente.
-- Pensada para las pantallas internas y, más adelante, para la web y WhatsApp (hoy solo usuarios con sesión).
create or replace function public.forma_price_quote(p_items jsonb,p_options jsonb default '{}'::jsonb) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare it jsonb; v_vid uuid; v_line jsonb; v_out jsonb:='[]'::jsonb; v_sub numeric:=0; v_quote boolean:=false; v_ok boolean:=true;
 v_del numeric:=coalesce((p_options->>'delivery_amount')::numeric,0); v_sur numeric; v_total numeric;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','representative','cashier') then
  raise exception 'Sin permisos' using errcode='42501'; end if;
 if jsonb_typeof(p_items)<>'array' or jsonb_array_length(p_items)>100 then raise exception 'INVALID_ITEMS' using errcode='22023'; end if;
 for it in select value from jsonb_array_elements(p_items) loop
  begin
   v_vid:=nullif(it->>'variant_id','')::uuid;
   if v_vid is null and jsonb_typeof(it->'attributes')='object' then
    v_vid:=public.forma_price_resolve((it->>'product_id')::uuid,it->'attributes',(it->>'quantity')::numeric);
    if v_vid is null then
     v_line:=jsonb_build_object('quote',true,'reason','missing');
    else v_line:=public.forma_price_line((it->>'product_id')::uuid,v_vid,(it->>'quantity')::numeric); end if;
   else v_line:=public.forma_price_line((it->>'product_id')::uuid,v_vid,(it->>'quantity')::numeric); end if;
   v_line:=v_line||jsonb_build_object('ok',true,'product_id',it->>'product_id','quantity',(it->>'quantity')::numeric);
   if (v_line->>'quote')::boolean then v_quote:=true; else v_sub:=v_sub+(v_line->>'line_total')::numeric; end if;
  exception when others then
   v_ok:=false; v_line:=jsonb_build_object('ok',false,'product_id',it->>'product_id','error',regexp_replace(SQLERRM,'^[A-Z_]+:\s*',''),'code_error',substring(SQLERRM from '^[A-Z_]+'));
  end;
  v_out:=v_out||v_line;
 end loop;
 if v_del<>0 and not exists(select 1 from public.product_variants v join public.products p on p.id=v.product_id
   where coalesce((p.metadata->>'delivery_fee')::boolean,false) and p.active and v.active and v.price=v_del) then
  v_ok:=false; v_out:=v_out||jsonb_build_object('ok',false,'error','Costo de envío inexistente'); end if;
 v_sur:=case when coalesce((p_options->>'installments')::boolean,false) then public.forma_policy_installments_surcharge(v_sub+v_del) else 0 end;
 v_total:=round(v_sub+v_del+v_sur,2);
 return jsonb_build_object('ok',v_ok,'items',v_out,'subtotal',v_sub,'delivery_amount',v_del,'surcharge',v_sur,'total',v_total,
  'deposit_required',public.forma_policy_deposit(v_total),'has_quote_lines',v_quote);
end $$;
revoke all on function public.forma_price_quote(jsonb,jsonb) from public,anon;
grant execute on function public.forma_price_quote(jsonb,jsonb) to authenticated;

-- ---------- Alta de pedidos con el motor único (igual a 20261117130000 salvo el cálculo de cada renglón y el envío) ----------
create or replace function public.forma_create_order(p_payload jsonb,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
declare
 v_uid uuid:=auth.uid();v_role text;v_key public.forma_idempotency%rowtype;
 v_hash text;v_customer uuid;v_order public.orders%rowtype;
 v_item jsonb;v_product public.products%rowtype;v_variant public.product_variants%rowtype;
 v_qty numeric;v_price numeric;v_line numeric;v_sub numeric:=0;v_delivery numeric;
 v_surcharge numeric;v_total numeric;v_paid numeric;v_deposit numeric;
 v_status text;v_delivery_type text;v_method uuid;v_quote boolean:=false;
 v_count integer:=0;v_result jsonb;v_phone_key text;
 v_inst boolean;v_parts jsonb;v_part jsonb;v_part_sum numeric:=0;v_shift uuid;v_pl jsonb;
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
 -- Cada renglón: precio oficial del servidor (tramo, paquete y reglas del producto verificados).
 for v_item in select value from jsonb_array_elements(p_payload->'items') loop
  v_count:=v_count+1;
  if (v_item->>'product_id') is null then raise exception 'PRODUCT_REQUIRED'; end if;
  v_qty:=(v_item->>'quantity')::numeric;
  if v_qty is null or v_qty<=0 or v_qty>100000 or v_qty<>round(v_qty,3)
  then raise exception 'INVALID_QUANTITY'; end if;
  v_pl:=public.forma_price_line((v_item->>'product_id')::uuid,nullif(v_item->>'variant_id','')::uuid,v_qty);
  if (v_pl->>'quote')::boolean then
   if coalesce((v_item->>'is_quote')::boolean,false) is not true
   then raise exception 'QUOTE_REQUIRED'; end if;
   v_quote:=true;
  else
   v_line:=(v_pl->>'line_total')::numeric; v_price:=(v_pl->>'unit_price')::numeric;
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
  where coalesce((p.metadata->>'delivery_fee')::boolean,false) and p.active and v.active and v.price=v_delivery)
 then raise exception 'DELIVERY_PRICE_CHANGED'; end if;
 v_surcharge:=coalesce((p_payload#>>'{order,surcharge_amount}')::numeric,0);
 if p_payload->'order' ? 'installments' then
  if jsonb_typeof(p_payload#>'{order,installments}')<>'boolean' then raise exception 'INVALID_SURCHARGE'; end if;
  v_inst:=(p_payload#>>'{order,installments}')::boolean;
  if v_surcharge<>(case when v_inst then public.forma_policy_installments_surcharge(v_sub+v_delivery) else 0 end)
  then raise exception 'INVALID_SURCHARGE'; end if;
 else
  if v_surcharge not in (0,public.forma_policy_installments_surcharge(v_sub+v_delivery))
  then raise exception 'INVALID_SURCHARGE'; end if;
  v_inst:=v_surcharge>0;
 end if;
 v_total:=round(v_sub+v_delivery+v_surcharge,2);
 v_paid:=coalesce((p_payload#>>'{order,paid_amount}')::numeric,0);
 v_deposit:=public.forma_policy_deposit(v_total);
 if v_paid<0 or v_paid>v_total or v_paid<>round(v_paid,2)
 then raise exception 'INVALID_PAYMENT'; end if;
 if v_quote and (v_status<>'presupuesto' or v_paid<>0)
 then raise exception 'QUOTE_MUST_BE_APPROVED'; end if;
 if v_status='confirmado' and v_paid<v_deposit
 then raise exception 'DEPOSIT_REQUIRED'; end if;
 if v_paid>0 then
  if jsonb_typeof(p_payload->'payments')='array' then
   v_parts:=p_payload->'payments';
   if jsonb_array_length(v_parts)<1 or jsonb_array_length(v_parts)>5 then raise exception 'INVALID_PAYMENT'; end if;
   for v_part in select value from jsonb_array_elements(v_parts) loop
    if (v_part->>'amount') is null or (v_part->>'amount')::numeric<=0 or (v_part->>'amount')::numeric<>round((v_part->>'amount')::numeric,2)
    then raise exception 'INVALID_PAYMENT'; end if;
    if not exists(select 1 from public.payment_methods where id=nullif(v_part->>'payment_method_id','')::uuid and active)
    then raise exception 'INVALID_PAYMENT_METHOD'; end if;
    v_part_sum:=v_part_sum+(v_part->>'amount')::numeric;
   end loop;
   if v_part_sum<>v_paid then raise exception 'INVALID_PAYMENT'; end if;
  else
   v_method:=nullif(p_payload->>'payment_method_id','')::uuid;
   if v_method is null or not exists(select 1 from public.payment_methods where id=v_method and active)
   then raise exception 'INVALID_PAYMENT_METHOD'; end if;
   v_parts:=jsonb_build_array(jsonb_build_object('payment_method_id',v_method,'amount',v_paid));
  end if;
  v_shift:=nullif(p_payload->>'cash_shift_id','')::uuid;
 end if;
 if v_role in ('admin','seller') then
  if nullif(p_payload#>>'{customer,id}','') is not null then
   select id into v_customer from public.customers where id=(p_payload#>>'{customer,id}')::uuid;
   if v_customer is null then raise exception 'CUSTOMER_NOT_FOUND' using errcode='22023'; end if;
  else
   v_phone_key:=public.forma_phone_key(p_payload#>>'{customer,phone}');
   if length(v_phone_key)>=8 then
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
  update public.customers set
   phone=coalesce(phone,nullif(left(trim(p_payload#>>'{customer,phone}'),50),'')),
   instagram=coalesce(instagram,nullif(left(trim(p_payload#>>'{customer,instagram}'),120),'')),
   email=coalesce(email,nullif(left(trim(p_payload#>>'{customer,email}'),180),'')),
   address=coalesce(nullif(left(trim(p_payload#>>'{customer,address}'),500),''),address),
   updated_at=now()
  where id=v_customer;
 end if;
 insert into public.orders(customer_id,status,delivery_type,delivery_amount,subtotal,
 surcharge_amount,total,deposit_required,paid_amount,balance_due,notes,created_by,source_channel,installments)
 values(v_customer,v_status,v_delivery_type,v_delivery,v_sub,v_surcharge,v_total,v_deposit,
 v_paid,v_total-v_paid,left(coalesce(p_payload#>>'{order,notes}',''),2000),v_uid,'staff',v_inst)
 returning * into v_order;
 for v_item in select value from jsonb_array_elements(p_payload->'items') loop
  select * into v_product from public.products where id=(v_item->>'product_id')::uuid;
  v_qty:=(v_item->>'quantity')::numeric;
  v_variant:=null;
  if nullif(v_item->>'variant_id','') is not null then select * into v_variant from public.product_variants where id=(v_item->>'variant_id')::uuid; end if;
  v_pl:=public.forma_price_line(v_product.id,v_variant.id,v_qty);
  insert into public.order_items(order_id,product_id,variant_id,product_name,product_code,
   configuration,quantity,unit_price,line_total,is_quote,notes)
  values(v_order.id,v_product.id,v_variant.id,v_product.name,
   coalesce(v_variant.code,v_product.master_code),
   coalesce(v_item->'configuration','{}'::jsonb),v_qty,
   case when (v_pl->>'quote')::boolean then null else (v_pl->>'unit_price')::numeric end,
   case when (v_pl->>'quote')::boolean then null else (v_pl->>'line_total')::numeric end,
   (v_pl->>'quote')::boolean,left(coalesce(v_item->>'notes',''),1000));
 end loop;
 if v_paid>0 then
  for v_part in select value from jsonb_array_elements(v_parts) loop
   perform public.forma_payment_record(v_order.id,(v_part->>'payment_method_id')::uuid,(v_part->>'amount')::numeric,v_uid,v_shift);
  end loop;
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

-- ---------- Recotización con el motor único (igual a 20261117130000 salvo el bucle de recotizar) ----------
-- Al recotizar se vuelve a elegir la variante oficial para la cantidad (por si cambiaron los tramos) y su precio vigente.
create or replace function public.forma_quote_action(p_order_id uuid,p_action text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); o public.orders%rowtype; v_hours integer:=public.forma_quote_validity_hours();
 v_expired boolean; v_pending_quote boolean; i record; v_old jsonb; v_status text; v_calc jsonb; v_vid uuid; v_pl jsonb;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','seller') then
  raise exception 'Sin permisos para presupuestos' using errcode='42501'; end if;
 if p_action is null or p_action not in ('sent','accepted','archive','reactivate','requote','confirm') then
  raise exception 'Acción inválida' using errcode='22023'; end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found then raise exception 'Presupuesto inexistente' using errcode='22023'; end if;
 if o.status not in ('presupuesto','esperando_confirmacion') then
  raise exception 'YA_ES_PEDIDO: el presupuesto ya fue confirmado o cancelado' using errcode='23514'; end if;
 v_old:=jsonb_build_object('status',o.status,'sent',o.quote_sent_at,'accepted',o.quote_accepted_at,'archived',o.quote_archived_at,'total',o.total);
 v_expired:=o.quote_accepted_at is null and coalesce(o.quote_valid_until,coalesce(o.quote_priced_at,o.created_at)+make_interval(hours=>v_hours))<now();
 v_pending_quote:=exists(select 1 from public.order_items where order_id=o.id and is_quote);
 if p_action<>'reactivate' and o.quote_archived_at is not null then
  raise exception 'PRESUPUESTO_ARCHIVADO: reactivalo antes de continuar' using errcode='23514'; end if;
 if p_action='sent' then
  if v_pending_quote then raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514'; end if;
  update public.orders set quote_sent_at=now(),quote_valid_until=now()+make_interval(hours=>v_hours),updated_at=now() where id=o.id;
 elsif p_action='accepted' then
  if v_pending_quote then raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514'; end if;
  if v_expired and o.paid_amount=0 then raise exception 'PRESUPUESTO_VENCIDO: recotizá antes de registrar la aceptación' using errcode='23514'; end if;
  v_status:=case when o.paid_amount+0.001>=o.deposit_required then 'confirmado' else 'esperando_confirmacion' end;
  update public.orders set quote_accepted_at=coalesce(quote_accepted_at,now()),status=v_status,updated_at=now() where id=o.id;
 elsif p_action='confirm' then
  if v_pending_quote then raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514'; end if;
  if o.paid_amount+0.001<o.deposit_required then
   raise exception 'PAGO_MINIMO_INSUFICIENTE: registrá el cobro verificado del anticipo (%)',o.deposit_required using errcode='23514'; end if;
  update public.orders set quote_accepted_at=coalesce(quote_accepted_at,now()),status='confirmado',updated_at=now() where id=o.id;
 elsif p_action='archive' then
  if o.paid_amount>0 or exists(select 1 from public.payments where order_id=o.id) then
   raise exception 'PRESUPUESTO_CON_PAGO: tiene cobros registrados y no se archiva' using errcode='23514'; end if;
  update public.orders set quote_archived_at=now(),updated_at=now() where id=o.id;
 elsif p_action='reactivate' then
  if o.quote_archived_at is null then return jsonb_build_object('id',o.id,'unchanged',true,'needs_requote',v_expired); end if;
  update public.orders set quote_archived_at=null,updated_at=now() where id=o.id;
 elsif p_action='requote' then
  if o.paid_amount>0 or exists(select 1 from public.payments where order_id=o.id) then
   raise exception 'PRESUPUESTO_CON_PAGO: con cobros registrados no se recotiza' using errcode='23514'; end if;
  for i in select it.id,it.quantity,it.special_price,p.id product_id,p.active p_active,v.id variant_id,v.active v_active,v.attributes
   from public.order_items it left join public.products p on p.id=it.product_id
   left join public.product_variants v on v.id=it.variant_id where it.order_id=o.id loop
   if i.product_id is null or not i.p_active or (i.variant_id is not null and not coalesce(i.v_active,false)) then
    raise exception 'PRODUCTO_NO_DISPONIBLE: un producto del presupuesto ya no está a la venta' using errcode='23514'; end if;
   if i.special_price then continue; end if;
   v_vid:=case when i.variant_id is null then null else public.forma_price_resolve(i.product_id,i.attributes-'tramo',i.quantity) end;
   if i.variant_id is not null and v_vid is null then v_pl:=jsonb_build_object('quote',true);
   else begin v_pl:=public.forma_price_line(i.product_id,v_vid,i.quantity); exception when others then v_pl:=jsonb_build_object('quote',true); end; end if;
   update public.order_items set variant_id=coalesce(v_vid,variant_id),
    product_code=coalesce((select code from public.product_variants where id=v_vid),product_code),
    unit_price=case when (v_pl->>'quote')::boolean then null else (v_pl->>'unit_price')::numeric end,
    line_total=case when (v_pl->>'quote')::boolean then null else (v_pl->>'line_total')::numeric end,
    is_quote=(v_pl->>'quote')::boolean where id=i.id;
  end loop;
  v_calc:=public.forma_quote_recalc(o.id);
  update public.orders set subtotal=(v_calc->>'subtotal')::numeric,surcharge_amount=(v_calc->>'surcharge')::numeric,
   total=(v_calc->>'total')::numeric,deposit_required=(v_calc->>'deposit')::numeric,
   balance_due=(v_calc->>'total')::numeric,status='presupuesto',quote_sent_at=null,quote_accepted_at=null,quote_valid_until=null,
   quote_priced_at=now(),updated_at=now() where id=o.id;
 end if;
 select * into o from public.orders where id=p_order_id;
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(o.id,'quote_'||p_action,auth.uid(),v_old,
  jsonb_build_object('status',o.status,'sent',o.quote_sent_at,'accepted',o.quote_accepted_at,'archived',o.quote_archived_at,'total',o.total));
 return jsonb_build_object('id',o.id,'status',o.status,'total',o.total,'deposit_required',o.deposit_required,
  'paid_amount',o.paid_amount,'valid_until',o.quote_valid_until,'archived',o.quote_archived_at is not null,
  'needs_requote',p_action='reactivate' and v_expired);
end $$;
revoke all on function public.forma_quote_action(uuid,text) from public,anon;
grant execute on function public.forma_quote_action(uuid,text) to authenticated;
