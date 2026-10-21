-- Direct browser writes retain status-only column grants.
-- SECURITY INVOKER intentionally distinguishes direct authenticated writes
-- from existing trusted SECURITY DEFINER production/delivery RPCs.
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
 if not (
  (old.status='presupuesto' and new.status in ('esperando_confirmacion','confirmado','cancelado'))
  or (old.status='esperando_confirmacion' and new.status in ('presupuesto','confirmado','cancelado'))
  or (old.status in ('confirmado','en_produccion') and new.status='cancelado')
  or (old.status='listo' and (new.status='cancelado' or (new.status='entregado' and old.delivery_type='retiro')))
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
create trigger forma_guard_direct_order_transition
before update of status on public.orders
for each row execute function public.forma_guard_direct_order_transition();

-- Separate status history from production/delivery work events.
create or replace function public.forma_log_order_status_change()
returns trigger language plpgsql security definer set search_path to ''
as $$
begin
 if new.status is distinct from old.status then
  insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
  values(new.id,'status_changed',auth.uid(),jsonb_build_object('status',old.status),jsonb_build_object('status',new.status));
 end if;
 return new;
end $$;
revoke all on function public.forma_log_order_status_change() from public,anon,authenticated;
create trigger forma_log_order_status_change
after update of status on public.orders
for each row execute function public.forma_log_order_status_change();
