-- SISTEMA FORMA | Paquete A (bloqueantes de la auditoría de cumplimiento V1.0). Solo local hasta su autorización.
-- 1. Presupuestos especiales: importe para líneas «a cotizar», con responsable e historial.
-- 2. Precio base de productos de precio fijo editable por administración (el historial lo registra forma_log_price_change).
-- 3. Anulaciones: siempre con motivo; la vendedora solo anula presupuestos sin cobros; reintegro de dinero separado.
-- No cambia la política de anticipos ni la de pagos. No toca pedidos ya confirmados.

-- ---------- 1. Presupuestos especiales ----------
alter table public.order_items add column if not exists special_price boolean not null default false;
alter table public.order_items add column if not exists priced_by uuid references public.profiles(id);
alter table public.order_items add column if not exists priced_at timestamptz;
-- Una línea cotizada a mano nunca queda en $0 ni marcada como pendiente.
alter table public.order_items drop constraint if exists forma_special_price_valid;
alter table public.order_items add constraint forma_special_price_valid
 check(not special_price or (not is_quote and line_total>0 and priced_by is not null and priced_at is not null));

create table if not exists public.forma_quote_line_prices(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.orders(id),
 order_item_id uuid not null references public.order_items(id),
 old_line_total numeric(14,2),new_line_total numeric(14,2) not null check(new_line_total>0),
 note text,set_by uuid not null references public.profiles(id),set_at timestamptz not null default now());
alter table public.forma_quote_line_prices enable row level security;
revoke all on public.forma_quote_line_prices from anon,authenticated;
grant select on public.forma_quote_line_prices to authenticated;
drop policy if exists forma_quote_line_prices_read on public.forma_quote_line_prices;
create policy forma_quote_line_prices_read on public.forma_quote_line_prices for select to authenticated
 using(public.forma_current_role() in ('admin','seller'));

create or replace function public.forma_quote_set_line_price(p_item_id uuid,p_line_total numeric,p_note text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); it public.order_items%rowtype; o public.orders%rowtype;
 v_sub numeric; v_sur numeric; v_total numeric; v_paid numeric; v_dep numeric;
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
 if o.quote_archived_at is not null then
  raise exception 'PRESUPUESTO_ARCHIVADO: reactivalo antes de cotizar' using errcode='23514'; end if;
 if o.quote_accepted_at is not null then
  raise exception 'PRESUPUESTO_ACEPTADO: el cliente ya aceptó este importe' using errcode='23514'; end if;
 if not it.is_quote and not it.special_price then
  raise exception 'LINEA_CON_PRECIO_OFICIAL: solo se cotizan líneas «a cotizar»' using errcode='23514'; end if;
 update public.order_items set unit_price=round(p_line_total/quantity,2),line_total=p_line_total,is_quote=false,
  special_price=true,priced_by=auth.uid(),priced_at=now() where id=it.id;
 -- Mismo cálculo de totales que forma_create_order y la recotización (anticipo y recargo sin cambios).
 select coalesce(sum(line_total) filter(where not is_quote),0) into v_sub from public.order_items where order_id=o.id;
 v_sur:=case when o.surcharge_amount>0 then round((v_sub+o.delivery_amount)*0.12,2) else 0 end;
 v_total:=round(v_sub+o.delivery_amount+v_sur,2);
 select coalesce(sum(amount),0) into v_paid from public.payments where order_id=o.id;
 if v_paid>v_total+0.001 then
  raise exception 'COBRADO_SUPERA_TOTAL: lo ya cobrado (%) supera el nuevo total (%)',v_paid,v_total using errcode='23514'; end if;
 v_dep:=case when v_total>50000 then round(v_total*0.5,2) else v_total end;
 -- Un importe nuevo invalida un envío anterior: se vuelve a enviar con la validez reiniciada.
 update public.orders set subtotal=v_sub,surcharge_amount=v_sur,total=v_total,deposit_required=v_dep,
  balance_due=greatest(0,v_total-v_paid),quote_sent_at=null,quote_valid_until=null,quote_priced_at=now(),updated_at=now()
 where id=o.id;
 insert into public.forma_quote_line_prices(order_id,order_item_id,old_line_total,new_line_total,note,set_by)
 values(o.id,it.id,it.line_total,p_line_total,nullif(left(trim(coalesce(p_note,'')),500),''),auth.uid());
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(o.id,'quote_line_priced',auth.uid(),jsonb_build_object('item',it.id,'line_total',it.line_total,'total',o.total),
  jsonb_build_object('item',it.id,'line_total',p_line_total,'total',v_total,'note',nullif(trim(coalesce(p_note,'')),'')));
 return jsonb_build_object('order_id',o.id,'item_id',it.id,'line_total',p_line_total,'subtotal',v_sub,'total',v_total,
  'deposit_required',v_dep,'paid_amount',v_paid,'balance_due',greatest(0,v_total-v_paid),
  'pending_quote',exists(select 1 from public.order_items where order_id=o.id and is_quote));
end $$;
revoke all on function public.forma_quote_set_line_price(uuid,numeric,text) from public,anon;
grant execute on function public.forma_quote_set_line_price(uuid,numeric,text) to authenticated;

-- Igual a 20261114120000 salvo la recotización: conserva el importe de las líneas cotizadas a mano.
create or replace function public.forma_quote_action(p_order_id uuid,p_action text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); o public.orders%rowtype; v_hours integer:=public.forma_quote_validity_hours();
 v_expired boolean; v_pending_quote boolean; v_sub numeric:=0; v_line numeric; v_price numeric; v_mult numeric; v_base numeric;
 i record; v_old jsonb; v_status text; v_total numeric;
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
  for i in select it.id,it.quantity,it.is_quote,it.special_price,it.line_total cur_line,p.id product_id,p.slug,p.active p_active,p.base_price,
     v.id variant_id,v.active v_active,v.price,v.attributes
   from public.order_items it left join public.products p on p.id=it.product_id
   left join public.product_variants v on v.id=it.variant_id where it.order_id=o.id loop
   if i.product_id is null or not i.p_active or (i.variant_id is not null and not coalesce(i.v_active,false)) then
    raise exception 'PRODUCTO_NO_DISPONIBLE: un producto del presupuesto ya no está a la venta' using errcode='23514'; end if;
   -- Las líneas cotizadas a mano conservan su importe (lo cambia solo forma_quote_set_line_price).
   if i.special_price then v_sub:=v_sub+i.cur_line; continue; end if;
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
   v_sub:=v_sub+coalesce(v_line,0);
  end loop;
  v_total:=round(v_sub+o.delivery_amount+case when o.surcharge_amount>0 then round((v_sub+o.delivery_amount)*0.12,2) else 0 end,2);
  update public.orders set subtotal=v_sub,
   surcharge_amount=case when o.surcharge_amount>0 then round((v_sub+o.delivery_amount)*0.12,2) else 0 end,
   total=v_total,deposit_required=case when v_total>50000 then round(v_total*0.5,2) else v_total end,
   balance_due=v_total,status='presupuesto',quote_sent_at=null,quote_accepted_at=null,quote_valid_until=null,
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

-- ---------- 2. Precio base de productos de precio fijo ----------
-- Solo productos 'fixed' sin variantes activas (con variantes, el motor usa el precio de cada variante).
-- Los pedidos guardan su propio precio: confirmados y entregados no cambian. Un presupuesto abierto conserva
-- el importe cotizado hasta que se recotice (regla de validez de presupuestos).
create or replace function public.forma_admin_set_base_price(p_product_id uuid,p_price numeric)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_p public.products%rowtype;
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then
  raise exception 'Solo administración cambia precios' using errcode='42501'; end if;
 if p_price is null or p_price<=0 or p_price>100000000 or p_price<>round(p_price,2) then
  raise exception 'PRECIO_INVALIDO: ingresá un precio mayor a $0 con hasta dos decimales' using errcode='22023'; end if;
 select * into v_p from public.products where id=p_product_id for update;
 if not found then raise exception 'Producto inexistente' using errcode='22023'; end if;
 if v_p.pricing_type<>'fixed' then
  raise exception 'PRODUCTO_NO_ES_PRECIO_FIJO: este producto se cotiza o usa tramos' using errcode='23514'; end if;
 if exists(select 1 from public.product_variants where product_id=v_p.id and active) then
  raise exception 'PRODUCTO_CON_VARIANTES: el precio se edita en cada variante' using errcode='23514'; end if;
 if v_p.base_price=p_price then
  return jsonb_build_object('product_id',v_p.id,'old_price',v_p.base_price,'new_price',p_price,'unchanged',true); end if;
 -- forma_log_price_change registra precio anterior, nuevo, fecha y responsable.
 update public.products set base_price=p_price,updated_at=now() where id=v_p.id;
 return jsonb_build_object('product_id',v_p.id,'old_price',v_p.base_price,'new_price',p_price,'unchanged',false);
end $$;
revoke all on function public.forma_admin_set_base_price(uuid,numeric) from public,anon;
grant execute on function public.forma_admin_set_base_price(uuid,numeric) to authenticated;

-- ---------- 3. Anulaciones ----------
create table if not exists public.forma_order_cancellations(
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null unique references public.orders(id),
 previous_status text not null,
 reason text not null check(length(trim(reason))>=5),
 paid_amount numeric(14,2) not null check(paid_amount>=0),
 -- El reintegro de dinero es una operación aparte: acá solo queda si corresponde definirlo.
 refund_status text not null check(refund_status in ('sin_cobros','reintegro_pendiente')),
 cancelled_by uuid not null references public.profiles(id),
 cancelled_at timestamptz not null default now());
alter table public.forma_order_cancellations enable row level security;
revoke all on public.forma_order_cancellations from anon,authenticated;
grant select on public.forma_order_cancellations to authenticated;
drop policy if exists forma_order_cancellations_read on public.forma_order_cancellations;
create policy forma_order_cancellations_read on public.forma_order_cancellations for select to authenticated
 using(public.forma_current_role() in ('admin','seller'));

create or replace function public.forma_order_cancel(p_order_id uuid,p_reason text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_role text:=public.forma_current_role(); o public.orders%rowtype; v_paid numeric; v_started boolean;
 v_reason text:=trim(coalesce(p_reason,'')); c public.forma_order_cancellations%rowtype;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','seller') then
  raise exception 'Sin permisos para anular pedidos' using errcode='42501'; end if;
 if length(v_reason)<5 or length(v_reason)>500 then
  raise exception 'MOTIVO_REQUERIDO: indicá el motivo de la anulación (5 a 500 caracteres)' using errcode='22023'; end if;
 select * into o from public.orders where id=p_order_id for update;
 if not found then raise exception 'Pedido inexistente' using errcode='22023'; end if;
 if o.status='cancelado' then
  select * into c from public.forma_order_cancellations where order_id=o.id;
  return jsonb_build_object('order_id',o.id,'status','cancelado','already',true,'refund_status',c.refund_status,'paid_amount',c.paid_amount);
 end if;
 if o.status in ('entregado','enviado') then
  raise exception 'PEDIDO_ENTREGADO: un pedido entregado o en camino no se anula; usá Devolución de artículos' using errcode='23514'; end if;
 select coalesce(sum(amount),0) into v_paid from public.payments where order_id=o.id;
 v_started:=o.status in ('en_produccion','listo') or exists(select 1 from public.forma_production_jobs j
  join public.order_items i on i.id=j.order_item_id where i.order_id=o.id and j.status<>'queued');
 -- Ventas solo anula presupuestos sin cobros. Lo cobrado, confirmado o en producción requiere administración.
 if v_role<>'admin' and (v_paid>0 or o.paid_amount>0 or v_started or o.status not in ('presupuesto','esperando_confirmacion')) then
  raise exception 'ANULACION_REQUIERE_ADMIN: el pedido tiene cobros o ya está confirmado; la anulación la autoriza administración' using errcode='42501'; end if;
 -- La reversión de stock la hace forma_stock_on_order_status (libro propio). No se mueve dinero.
 update public.orders set status='cancelado',updated_at=now() where id=o.id;
 insert into public.forma_order_cancellations(order_id,previous_status,reason,paid_amount,refund_status,cancelled_by)
 values(o.id,o.status,v_reason,v_paid,case when v_paid>0 then 'reintegro_pendiente' else 'sin_cobros' end,auth.uid())
 returning * into c;
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(o.id,'order_cancelled',auth.uid(),jsonb_build_object('status',o.status,'paid',v_paid),
  jsonb_build_object('status','cancelado','reason',v_reason,'refund_status',c.refund_status));
 return jsonb_build_object('order_id',o.id,'status','cancelado','already',false,'previous_status',o.status,
  'paid_amount',v_paid,'refund_status',c.refund_status);
end $$;
revoke all on function public.forma_order_cancel(uuid,text) from public,anon;
grant execute on function public.forma_order_cancel(uuid,text) to authenticated;

-- Igual a 20261021041522 salvo la anulación: desde el navegador ya no se cancela por cambio de estado directo
-- (sin motivo ni control de cobros); se usa forma_order_cancel.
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
  if coalesce(new.paid_amount,0)<(case when coalesce(new.total,0)>50000 then new.total*0.5 else coalesce(new.total,0) end) then
   raise exception 'PAGO_MINIMO_INSUFICIENTE: completá el anticipo antes de confirmar' using errcode='23514';
  end if;
 end if;
 return new;
end $$;
revoke all on function public.forma_guard_direct_order_transition() from public,anon,authenticated;
