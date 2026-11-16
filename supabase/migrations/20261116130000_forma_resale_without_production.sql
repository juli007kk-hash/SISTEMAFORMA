-- SISTEMA FORMA | Artículos de reventa sin etapa de producción (REVISIÓN PENDIENTE: no publicar sin aprobación).
-- Un renglón que descontó stock al venderse (artículo físico de librería) no genera trabajo de producción.
-- Si TODO el pedido es reventa, al confirmarse queda "listo" para retirar o enviar (sin pasar por Producción).
-- Si el pedido mezcla reventa y servicios, solo los servicios van a Producción y el pedido queda "listo" al terminarlos
-- (lógica existente). Un producto usado dentro de un trabajo personalizado se modela como insumo por receta, no como reventa.
-- Requiere 20261116120000 (stock de artículos físicos). No cambia precios, anticipos ni stock.

-- Igual a 20261114130000 salvo la exclusión de renglones de reventa al crear trabajos.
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
 -- Artículos de reventa (descontados de stock al vender) no pasan por producción.
 and not exists(select 1 from public.forma_stock_sale_movements s where s.order_item_id=i.id and s.kind='venta')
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
end $function$;

-- Pedido 100 % reventa: listo al confirmarse. Se evalúa al final de la transacción (cuando ya están todos los renglones).
create or replace function public.forma_ready_if_resale_only() returns trigger
language plpgsql security definer set search_path='' as $$
declare v_order uuid; o public.orders%rowtype;
begin
 -- Cada tabla tiene su propio campo (PL/pgSQL no corta el CASE entre campos de registro).
 if tg_table_name='orders' then v_order:=new.id; else v_order:=new.order_id; end if;
 select * into o from public.orders where id=v_order for update;
 if not found or o.status<>'confirmado' or o.paid_amount+0.001<o.deposit_required then return null; end if;
 if not exists(select 1 from public.order_items where order_id=o.id) then return null; end if;
 if exists(select 1 from public.order_items i where i.order_id=o.id
   and not exists(select 1 from public.forma_stock_sale_movements s where s.order_item_id=i.id and s.kind='venta')) then return null; end if;
 update public.orders set status='listo',updated_at=now() where id=o.id;
 insert into public.forma_order_events(order_id,event_type,actor_id,new_value)
 values(o.id,'resale_ready',auth.uid(),jsonb_build_object('status','listo','reason','solo artículos de reventa'));
 return null;
end $$;
revoke all on function public.forma_ready_if_resale_only() from public,anon,authenticated;
drop trigger if exists forma_ready_if_resale_only_item on public.order_items;
create constraint trigger forma_ready_if_resale_only_item after insert on public.order_items
 deferrable initially deferred for each row execute function public.forma_ready_if_resale_only();
drop trigger if exists forma_ready_if_resale_only_order on public.orders;
create constraint trigger forma_ready_if_resale_only_order after update of status on public.orders
 deferrable initially deferred for each row execute function public.forma_ready_if_resale_only();