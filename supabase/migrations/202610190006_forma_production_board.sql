-- Producción: cola idempotente, asignación, estados y trazabilidad.
create or replace function public.forma_production_board()
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_jobs jsonb; v_staff jsonb; v_counts jsonb;
begin
 if public.forma_current_role() not in ('admin','seller','production') then raise exception 'Sin permisos para producción'; end if;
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
 i.order_id,i.product_name,i.product_code,i.quantity,i.configuration,
 o.order_number,o.status order_status,o.urgent,o.paid_amount,o.deposit_required,o.created_at,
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
end $$;

create or replace function public.forma_production_update(p_job_id uuid,p_status text,p_assigned_to uuid default null,p_due_at timestamptz default null,p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_job public.forma_production_jobs; v_order public.orders; v_order_id uuid; v_old jsonb; v_new jsonb;
begin
 if public.forma_current_role() not in ('admin','seller','production') then raise exception 'Sin permisos para producción'; end if;
 if p_status not in ('queued','in_progress','proof_pending','approved','completed','blocked') then raise exception 'Estado inválido'; end if;
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo no encontrado'; end if;
 select o.* into v_order from public.orders o join public.order_items i on i.order_id=o.id where i.id=v_job.order_item_id for update of o;
 if v_order.status not in ('confirmado','en_produccion','listo') then raise exception 'Pedido fuera de producción'; end if;
 if v_order.paid_amount<greatest(0,v_order.deposit_required) then raise exception 'El anticipo requerido no está completo'; end if;
 if p_assigned_to is not null and not exists(select 1 from public.profiles where id=p_assigned_to and active and role in ('admin','seller','production')) then raise exception 'Responsable inválido'; end if;
 v_old=jsonb_build_object('status',v_job.status,'assigned_to',v_job.assigned_to,'due_at',v_job.due_at,'notes',v_job.notes);
 update public.forma_production_jobs set status=p_status,assigned_to=p_assigned_to,due_at=p_due_at,
 notes=nullif(left(trim(coalesce(p_notes,'')),1000),''),
 started_at=case when p_status='in_progress' then coalesce(started_at,now()) else started_at end,
 finished_at=case when p_status='completed' then coalesce(finished_at,now()) else null end,
 updated_at=now() where id=p_job_id;
 v_new=jsonb_build_object('status',p_status,'assigned_to',p_assigned_to,'due_at',p_due_at,'notes',p_notes);
 insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
 values(v_order.id,'production_updated',auth.uid(),v_old,v_new);
 if p_status='in_progress' and v_order.status='confirmado' then
 update public.orders set status='en_produccion' where id=v_order.id;
 end if;
 if not exists (
 select 1 from public.forma_production_jobs pj join public.order_items oi on oi.id=pj.order_item_id
 where oi.order_id=v_order.id and pj.status<>'completed'
 ) and v_order.status in ('confirmado','en_produccion') then
 update public.orders set status='listo' where id=v_order.id;
 end if;
 return jsonb_build_object('id',p_job_id,'status',p_status);
end $$;
revoke all on function public.forma_production_board() from public,anon;
revoke all on function public.forma_production_update(uuid,text,uuid,timestamptz,text) from public,anon;
grant execute on function public.forma_production_board() to authenticated;
grant execute on function public.forma_production_update(uuid,text,uuid,timestamptz,text) to authenticated;