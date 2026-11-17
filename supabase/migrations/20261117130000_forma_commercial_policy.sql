-- SISTEMA FORMA | Cierre del Paquete A: política comercial en un solo lugar y caso límite del recargo.
-- Reglas vigentes (sin cambios): anticipo 100 % hasta el límite de app_settings.production_full_payment_limit (50.000)
-- y 50 % por encima; recargo «Cuotas (+12 %)» sobre subtotal + envío.
-- Cambios: (1) las funciones de pedidos, presupuestos y guardias leen la política de estas funciones;
-- (2) el pedido guarda si se cobra en cuotas, así un presupuesto solo con líneas «a cotizar» conserva el recargo al cotizarse;
-- (3) todo cobro pasa por forma_payment_record (una sola función de alta de pagos; la caja individual la amplía);
-- (4) el alta del pedido acepta un cobro combinado (varios medios) con la misma validación.
-- Pedidos y pagos existentes no cambian: solo se completa el indicador de cuotas a partir del recargo ya guardado.

-- ---------- Política ----------
create or replace function public.forma_policy_full_payment_limit() returns numeric
language sql stable security definer set search_path='' as $$
 select coalesce((select case when jsonb_typeof(value)='number' then value::text::numeric end
   from public.app_settings where key='production_full_payment_limit'),50000)
$$;
create or replace function public.forma_policy_deposit(p_total numeric) returns numeric
language sql stable security definer set search_path='' as $$
 select case when coalesce(p_total,0)>public.forma_policy_full_payment_limit() then round(p_total*0.5,2) else coalesce(p_total,0) end
$$;
create or replace function public.forma_policy_installments_surcharge(p_base numeric) returns numeric
language sql immutable set search_path='' as $$ select round(coalesce(p_base,0)*0.12,2) $$;
revoke all on function public.forma_policy_full_payment_limit() from public,anon;
revoke all on function public.forma_policy_deposit(numeric) from public,anon;
revoke all on function public.forma_policy_installments_surcharge(numeric) from public,anon;
grant execute on function public.forma_policy_full_payment_limit() to authenticated;
grant execute on function public.forma_policy_deposit(numeric) to authenticated;
grant execute on function public.forma_policy_installments_surcharge(numeric) to authenticated;

alter table public.orders add column if not exists installments boolean not null default false;
update public.orders set installments=true where surcharge_amount>0 and not installments;

-- ---------- Alta única de pagos (interna) ----------
-- Versión inicial: mismo comportamiento que antes. La caja individual (20261118120000) agrega el turno.
create or replace function public.forma_payment_record(p_order_id uuid,p_method_id uuid,p_amount numeric,p_actor uuid,p_shift_id uuid default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_id uuid;
begin
 insert into public.payments(order_id,payment_method_id,amount,created_by) values(p_order_id,p_method_id,p_amount,p_actor) returning id into v_id;
 return v_id;
end $$;
revoke all on function public.forma_payment_record(uuid,uuid,numeric,uuid,uuid) from public,anon,authenticated;

-- ---------- Alta de pedidos (igual a 20261114130000 salvo política, cuotas y cobro combinado) ----------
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
 v_inst boolean;v_parts jsonb;v_part jsonb;v_part_sum numeric:=0;v_shift uuid;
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
 -- Recargo por cuotas: si la pantalla informa «cuotas», se guarda aunque hoy el importe sea 0 (líneas a cotizar).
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
 -- Cobro: un medio (payment_method_id) o combinado (payments: [{payment_method_id, amount}], suma = pagado).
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

-- ---------- Cobro posterior (igual a 20261104120000 salvo el alta por forma_payment_record) ----------
create or replace function public.forma_register_payment(p_order_id uuid,p_method_id uuid,p_amount numeric,p_request_id uuid)
returns jsonb language plpgsql security definer set search_path='' as $$
DECLARE
  v_uid uuid := auth.uid(); v_role text; v_existing public.forma_payment_requests%ROWTYPE;
  v_order public.orders%ROWTYPE; v_payment_id uuid; v_paid numeric(14,2); v_amount numeric(14,2);
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Sesión requerida' USING ERRCODE='28000'; END IF;
  SELECT role INTO v_role FROM public.profiles WHERE id=v_uid AND active=true;
  IF v_role NOT IN ('admin','seller') OR v_role IS NULL THEN
    RAISE EXCEPTION 'Sin permiso para cobrar' USING ERRCODE='42501'; END IF;
  IF p_order_id IS NULL OR p_method_id IS NULL OR p_request_id IS NULL
     OR p_amount IS NULL OR p_amount <= 0 OR p_amount <> round(p_amount,2) THEN
    RAISE EXCEPTION 'Datos de pago inválidos' USING ERRCODE='22023'; END IF;
  v_amount := p_amount;
  IF NOT EXISTS (SELECT 1 FROM public.payment_methods WHERE id=p_method_id AND active=true) THEN
    RAISE EXCEPTION 'Medio de pago no disponible' USING ERRCODE='22023'; END IF;
  INSERT INTO public.forma_payment_requests(request_id,order_id,payment_method_id,amount,created_by)
  VALUES(p_request_id,p_order_id,p_method_id,v_amount,v_uid) ON CONFLICT (request_id) DO NOTHING;
  SELECT * INTO v_existing FROM public.forma_payment_requests WHERE request_id=p_request_id FOR UPDATE;
  IF v_existing.created_by IS DISTINCT FROM v_uid OR v_existing.order_id IS DISTINCT FROM p_order_id
     OR v_existing.payment_method_id IS DISTINCT FROM p_method_id OR v_existing.amount IS DISTINCT FROM v_amount THEN
    RAISE EXCEPTION 'Clave de reintento reutilizada con datos diferentes' USING ERRCODE='22023'; END IF;
  IF v_existing.payment_id IS NOT NULL THEN
    SELECT * INTO v_order FROM public.orders WHERE id=p_order_id;
    RETURN jsonb_build_object('payment_id',v_existing.payment_id,'order_id',p_order_id,
      'paid_amount',v_order.paid_amount,'balance_due',v_order.balance_due,'replayed',true);
  END IF;
  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Pedido inexistente' USING ERRCODE='22023'; END IF;
  IF v_order.status = 'cancelado' THEN RAISE EXCEPTION 'No se puede cobrar un pedido cancelado' USING ERRCODE='22023'; END IF;
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.payments WHERE order_id=p_order_id;
  IF v_paid + v_amount > v_order.total THEN
    RAISE EXCEPTION 'El pago supera el saldo del pedido' USING ERRCODE='22023'; END IF;
  v_payment_id:=public.forma_payment_record(p_order_id,p_method_id,v_amount,v_uid,null);
  UPDATE public.orders SET paid_amount=v_paid+v_amount, balance_due=GREATEST(0,total-v_paid-v_amount) WHERE id=p_order_id;
  UPDATE public.forma_payment_requests SET payment_id=v_payment_id WHERE request_id=p_request_id;
  RETURN jsonb_build_object('payment_id',v_payment_id,'order_id',p_order_id,
    'paid_amount',v_paid+v_amount,'balance_due',v_order.total-v_paid-v_amount,'replayed',false);
END $$;
revoke all on function public.forma_register_payment(uuid,uuid,numeric,uuid) from public,anon;
grant execute on function public.forma_register_payment(uuid,uuid,numeric,uuid) to authenticated,service_role;

-- ---------- Guardias con la política centralizada ----------
create or replace function public.forma_guard_order_status_payments()
returns trigger language plpgsql set search_path='' as $$
declare
  v_total numeric := coalesce(new.total, 0);
  v_paid numeric := coalesce(new.paid_amount, 0);
  v_due numeric := coalesce(new.balance_due, greatest(coalesce(new.total,0)-coalesce(new.paid_amount,0),0));
  v_required numeric := public.forma_policy_deposit(v_total);
begin
  if new.status in ('en_produccion','listo','enviado','entregado') and v_paid + 0.001 < v_required then
    raise exception 'PAGO_MINIMO_INSUFICIENTE: se requiere % para producir; abonado %', v_required, v_paid using errcode = '23514';
  end if;
  if new.status = 'entregado' and (v_due > 0.001 or v_paid + 0.001 < v_total) then
    raise exception 'ENTREGA_BLOQUEADA: se debe cancelar el saldo pendiente antes de entregar' using errcode = '23514';
  end if;
  return new;
end $$;

create or replace function public.forma_guard_direct_order_transition()
returns trigger language plpgsql security invoker set search_path to ''
as $$
declare v_role text;
begin
 if current_user not in ('authenticated','anon') then return new;end if;
 if new.status is not distinct from old.status then return new;end if;
 v_role:=public.forma_current_role();
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','seller') then
  raise exception 'ESTADO_SIN_PERMISO: solo administración y ventas cambian estados comerciales' using errcode='42501';
 end if;
 if old.status in ('entregado','cancelado') then
  raise exception 'PEDIDO_CERRADO: no se puede reabrir desde el detalle' using errcode='23514';
 end if;
 if new.status='cancelado' then
  raise exception 'ANULAR_CON_MOTIVO: las anulaciones se registran con «Anular pedido» y su motivo' using errcode='42501';
 end if;
 if not (
  (old.status='presupuesto' and new.status in ('esperando_confirmacion','confirmado'))
  or (old.status='esperando_confirmacion' and new.status in ('presupuesto','confirmado'))
  or (old.status='listo' and new.status='entregado' and old.delivery_type='retiro')
 ) then
  raise exception 'TRANSICION_NO_PERMITIDA: usá Producción o Entregas para avanzar el trabajo' using errcode='23514';
 end if;
 if new.status='confirmado' then
  if exists(select 1 from public.order_items i where i.order_id=old.id and i.is_quote) then
   raise exception 'COTIZACION_PENDIENTE: hay productos sin precio definitivo' using errcode='23514';
  end if;
  if coalesce(new.paid_amount,0)+0.001<public.forma_policy_deposit(new.total) then
   raise exception 'PAGO_MINIMO_INSUFICIENTE: completá el anticipo antes de confirmar' using errcode='23514';
  end if;
 end if;
 return new;
end $$;
revoke all on function public.forma_guard_direct_order_transition() from public,anon,authenticated;

drop policy if exists forma_orders_update_status on public.orders;
create policy forma_orders_update_status on public.orders for update to authenticated
using (public.forma_current_role() in ('admin','seller','cashier','production'))
with check (public.forma_current_role() in ('admin','seller','cashier','production')
 and (status not in ('en_produccion','listo','enviado','entregado')
  or coalesce(paid_amount,0)+0.001>=public.forma_policy_deposit(total)));

-- ---------- Presupuestos: recargo por el indicador de cuotas y anticipo por la política ----------
create or replace function public.forma_quote_recalc(p_order_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare o public.orders%rowtype; v_sub numeric; v_sur numeric; v_total numeric;
begin
 select * into o from public.orders where id=p_order_id;
 select coalesce(sum(line_total) filter(where not is_quote),0) into v_sub from public.order_items where order_id=o.id;
 v_sur:=case when o.installments then public.forma_policy_installments_surcharge(v_sub+o.delivery_amount) else 0 end;
 v_total:=round(v_sub+o.delivery_amount+v_sur,2);
 return jsonb_build_object('subtotal',v_sub,'surcharge',v_sur,'total',v_total,'deposit',public.forma_policy_deposit(v_total));
end $$;
revoke all on function public.forma_quote_recalc(uuid) from public,anon,authenticated;

create or replace function public.forma_quote_set_line_price(p_item_id uuid,p_line_total numeric,p_note text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); it public.order_items%rowtype; o public.orders%rowtype;
 v_calc jsonb; v_total numeric; v_paid numeric; v_dep numeric;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','seller') then
  raise exception 'Sin permisos para cotizar' using errcode='42501'; end if;
 if p_line_total is null or p_line_total<=0 or p_line_total>100000000 or p_line_total<>round(p_line_total,2) then
  raise exception 'IMPORTE_INVALIDO: ingresá un importe mayor a $0 con hasta dos decimales' using errcode='22023'; end if;
 select * into it from public.order_items where id=p_item_id;
 if not found then raise exception 'Línea inexistente' using errcode='22023'; end if;
 select * into o from public.orders where id=it.order_id for update;
 select * into it from public.order_items where id=p_item_id for update;
 if o.status not in ('presupuesto','esperando_confirmacion') then
  raise exception 'YA_ES_PEDIDO: el importe de un pedido confirmado o anulado no se cambia' using errcode='23514'; end if;
 if o.quote_archived_at is not null then raise exception 'PRESUPUESTO_ARCHIVADO: reactivalo antes de cotizar' using errcode='23514'; end if;
 if o.quote_accepted_at is not null then raise exception 'PRESUPUESTO_ACEPTADO: el cliente ya aceptó este importe' using errcode='23514'; end if;
 if not it.is_quote and not it.special_price then
  raise exception 'LINEA_CON_PRECIO_OFICIAL: solo se cotizan líneas «a cotizar»' using errcode='23514'; end if;
 update public.order_items set unit_price=round(p_line_total/quantity,2),line_total=p_line_total,is_quote=false,
  special_price=true,priced_by=auth.uid(),priced_at=now() where id=it.id;
 v_calc:=public.forma_quote_recalc(o.id); v_total:=(v_calc->>'total')::numeric; v_dep:=(v_calc->>'deposit')::numeric;
 select coalesce(sum(amount),0) into v_paid from public.payments where order_id=o.id;
 if v_paid>v_total+0.001 then
  raise exception 'COBRADO_SUPERA_TOTAL: lo ya cobrado (%) supera el nuevo total (%)',v_paid,v_total using errcode='23514'; end if;
 update public.orders set subtotal=(v_calc->>'subtotal')::numeric,surcharge_amount=(v_calc->>'surcharge')::numeric,total=v_total,
  deposit_required=v_dep,balance_due=greatest(0,v_total-v_paid),quote_sent_at=null,quote_valid_until=null,quote_priced_at=now(),updated_at=now()
 where id=o.id;
 insert into public.forma_quote_line_prices(order_id,order_item_id,old_line_total,new_line_total,note,set_by)
 values(o.id,it.id,it.line_total,p_line_total,nullif(left(trim(coalesce(p_note,'')),500),''),auth.uid());
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(o.id,'quote_line_priced',auth.uid(),jsonb_build_object('item',it.id,'line_total',it.line_total,'total',o.total),
  jsonb_build_object('item',it.id,'line_total',p_line_total,'total',v_total,'note',nullif(trim(coalesce(p_note,'')),'')));
 return jsonb_build_object('order_id',o.id,'item_id',it.id,'line_total',p_line_total,'subtotal',(v_calc->>'subtotal')::numeric,
  'surcharge',(v_calc->>'surcharge')::numeric,'total',v_total,'deposit_required',v_dep,'paid_amount',v_paid,'balance_due',greatest(0,v_total-v_paid),
  'pending_quote',exists(select 1 from public.order_items where order_id=o.id and is_quote));
end $$;
revoke all on function public.forma_quote_set_line_price(uuid,numeric,text) from public,anon;
grant execute on function public.forma_quote_set_line_price(uuid,numeric,text) to authenticated;

-- Igual a 20261117120000 salvo la recotización, que usa forma_quote_recalc (cuotas y anticipo por la política).
create or replace function public.forma_quote_action(p_order_id uuid,p_action text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); o public.orders%rowtype; v_hours integer:=public.forma_quote_validity_hours();
 v_expired boolean; v_pending_quote boolean; v_line numeric; v_price numeric; v_mult numeric; v_base numeric;
 i record; v_old jsonb; v_status text; v_calc jsonb;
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
  for i in select it.id,it.quantity,it.special_price,p.id product_id,p.slug,p.active p_active,p.base_price,
     v.id variant_id,v.active v_active,v.price,v.attributes
   from public.order_items it left join public.products p on p.id=it.product_id
   left join public.product_variants v on v.id=it.variant_id where it.order_id=o.id loop
   if i.product_id is null or not i.p_active or (i.variant_id is not null and not coalesce(i.v_active,false)) then
    raise exception 'PRODUCTO_NO_DISPONIBLE: un producto del presupuesto ya no está a la venta' using errcode='23514'; end if;
   if i.special_price then continue; end if;
   if i.variant_id is not null then
    v_price:=i.price;
    if i.slug='stickers-etiquetas' and i.attributes->>'tipo'='adicional agua' then
     select price into v_base from public.product_variants where product_id=i.product_id and active
      and attributes->>'tipo'='base' and attributes->>'tamano'=i.attributes->>'tamano' limit 1;
     if v_base is null then raise exception 'BASE_PRICE_MISSING'; end if;
     v_price:=v_price+v_base;
    end if;
    v_mult:=case when i.slug in ('encuadernado-espiral','wire-o') or i.attributes ? 'cantidad' or i.attributes ? 'hojas' then 1 else i.quantity end;
   else v_price:=i.base_price; v_mult:=i.quantity; end if;
   v_line:=case when v_price is null then null else round(v_price*v_mult,2) end;
   update public.order_items set unit_price=v_price,line_total=v_line,is_quote=v_price is null where id=i.id;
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
