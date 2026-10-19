-- SISTEMA FORMA · Auditoría de inventario y consumos de producción (solo lectura).
-- No cambia pedidos, movimientos ni saldos.
create or replace function public.forma_inventory_reconcile()
returns jsonb language plpgsql stable security definer
set search_path = public, pg_temp
as $function$
declare
 v_role text := public.forma_current_role();
 v_report jsonb;
begin
 if v_role is distinct from 'admin' then
  raise exception 'Solo administración puede auditar inventario' using errcode='42501';
 end if;
 select jsonb_build_object(
  'items_active',(select count(*) from public.forma_inventory_items where active),
  'stock_low',(select count(*) from (
    select i.id from public.forma_inventory_items i
    left join public.forma_stock_movements m on m.item_id=i.id
    where i.active group by i.id,i.min_stock
    having coalesce(sum(m.quantity_delta),0)<=i.min_stock
  ) q),
  'negative_stock',(select count(*) from (
    select i.id from public.forma_inventory_items i
    left join public.forma_stock_movements m on m.item_id=i.id
    group by i.id having coalesce(sum(m.quantity_delta),0)<0
  ) q),
  'total_movements',(select count(*) from public.forma_stock_movements),
  'production_usages',(select count(*) from public.forma_production_material_usages),
  'mismatched_usages',(select count(*) from public.forma_production_material_usages u
    join public.forma_production_jobs j on j.id=u.job_id
    join public.order_items oi on oi.id=j.order_item_id
    left join public.forma_stock_movements m on m.id=u.stock_movement_id
    where m.id is null or m.item_id is distinct from u.item_id
       or m.quantity_delta is distinct from -u.quantity
       or m.reason is distinct from 'consumo'
       or m.order_id is distinct from oi.order_id),
  'duplicate_requests',(select count(*) from (
    select request_key from public.forma_production_material_usages
    where request_key is not null group by request_key having count(*)>1
  ) q),
  'unlinked_order_consumptions',(select count(*) from public.forma_stock_movements m
    left join public.forma_production_material_usages u on u.stock_movement_id=m.id
    where m.reason='consumo' and m.order_id is not null and u.id is null),
  'manual_consumptions',(select count(*) from public.forma_stock_movements
    where reason='consumo' and order_id is null),
  'completed_jobs_without_usage',(select count(*) from public.forma_production_jobs j
    where j.status='completed' and not exists(
      select 1 from public.forma_production_material_usages u where u.job_id=j.id
    ))
 ) into v_report;
 return v_report;
end $function$;
revoke all on function public.forma_inventory_reconcile() from public, anon;
grant execute on function public.forma_inventory_reconcile() to authenticated;
