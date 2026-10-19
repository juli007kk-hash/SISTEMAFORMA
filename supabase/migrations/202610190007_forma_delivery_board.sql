-- Delivery y reparto SOMOS FORMA: turnos, asignaciones, evidencia textual y auditoría.
alter table public.forma_delivery_jobs
  add column if not exists scheduled_at timestamptz,
  add column if not exists recipient_name text;

create or replace function public.forma_delivery_board()
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text; v_jobs jsonb; v_staff jsonb; v_counts jsonb;
begin
 v_role=public.forma_current_role();
 if v_role not in ('admin','seller','delivery') then raise exception 'Sin permisos para entregas'; end if;
 if v_role in ('admin','seller') then
  insert into public.forma_delivery_jobs(order_id,status,address,delivery_fee)
  select o.id,'pending',c.address,o.delivery_amount
  from public.orders o left join public.customers c on c.id=o.customer_id
  where o.delivery_type='delivery' and o.status='listo'
  on conflict(order_id) do nothing;
 end if;
 select coalesce(jsonb_agg(to_jsonb(j) order by j.scheduled_at asc nulls last,j.created_at asc),'[]'::jsonb)
 into v_jobs from (
  select d.id,d.order_id,d.assigned_to,d.status,d.address,d.zone,d.delivery_fee,
    d.proof_path,d.delivered_at,d.notes,d.updated_at,d.scheduled_at,d.recipient_name,
    o.order_number,o.status order_status,o.balance_due,o.total,o.urgent,o.created_at,
    c.full_name customer_name,c.phone customer_phone,
    coalesce(p.display_name,p.email) driver_name
  from public.forma_delivery_jobs d
  join public.orders o on o.id=d.order_id
  left join public.customers c on c.id=o.customer_id
  left join public.profiles p on p.id=d.assigned_to
  where (v_role in ('admin','seller') or d.assigned_to=auth.uid())
    and o.status <> 'cancelado'
  order by d.scheduled_at asc nulls last,o.created_at asc limit 150
 ) j;
 if v_role in ('admin','seller') then
  select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',coalesce(display_name,email),'role',role) order by coalesce(display_name,email)),'[]'::jsonb)
  into v_staff from public.profiles where active and role in ('delivery','seller','admin');
 else v_staff='[]'::jsonb; end if;
 select jsonb_build_object(
  'pending',count(*) filter(where status='pending'),
  'assigned',count(*) filter(where status='assigned'),
  'in_transit',count(*) filter(where status='in_transit'),
  'delivered',count(*) filter(where status='delivered'),
  'failed',count(*) filter(where status='failed')
 ) into v_counts
 from public.forma_delivery_jobs d join public.orders o on o.id=d.order_id
 where (v_role in ('admin','seller') or d.assigned_to=auth.uid()) and o.status<>'cancelado';
 return jsonb_build_object('jobs',v_jobs,'staff',v_staff,'counts',v_counts,'role',v_role);
end $$;

create or replace function public.forma_delivery_update(
 p_job_id uuid,p_status text,p_assigned_to uuid default null,p_scheduled_at timestamptz default null,
 p_address text default null,p_zone text default null,p_notes text default null,p_recipient_name text default null
)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_role text; v_job public.forma_delivery_jobs; v_order public.orders; v_old jsonb; v_new jsonb;
begin
 v_role=public.forma_current_role();
 if v_role not in ('admin','seller','delivery') then raise exception 'Sin permisos para entregas'; end if;
 if p_status not in ('pending','assigned','in_transit','delivered','failed') then raise exception 'Estado de entrega inválido'; end if;
 select * into v_job from public.forma_delivery_jobs where id=p_job_id for update;
 if not found then raise exception 'Entrega no encontrada'; end if;
 select * into v_order from public.orders where id=v_job.order_id for update;
 if v_order.status in ('cancelado','presupuesto','esperando_confirmacion','confirmado','en_produccion') then raise exception 'El pedido aún no está listo para entregar'; end if;
 if v_job.status='delivered' and p_status<>'delivered' then raise exception 'Entrega finalizada: requiere corrección administrativa'; end if;
 if v_role='delivery' then
  if v_job.assigned_to is distinct from auth.uid() then raise exception 'Entrega no asignada a este repartidor'; end if;
  if p_assigned_to is distinct from v_job.assigned_to then raise exception 'No podés reasignar entregas'; end if;
  if p_address is distinct from v_job.address or p_zone is distinct from v_job.zone or p_scheduled_at is distinct from v_job.scheduled_at then
   raise exception 'Solo administración puede cambiar dirección o agenda';
  end if;
 end if;
 if v_role in ('admin','seller') and p_assigned_to is not null
 and not exists(select 1 from public.profiles where id=p_assigned_to and active and role in ('delivery','admin','seller')) then
  raise exception 'Repartidor inválido';
 end if;
 if p_status='assigned' and p_assigned_to is null then raise exception 'Asigná un responsable'; end if;
 if p_status in ('in_transit','delivered') and p_assigned_to is null then raise exception 'Asigná un responsable antes de salir'; end if;
 if p_status='in_transit' and v_job.status not in ('assigned','in_transit','failed') then raise exception 'Primero asigná la entrega'; end if;
 if p_status='delivered' and v_job.status not in ('in_transit','delivered') then raise exception 'Primero marcá la salida a reparto'; end if;
 if p_status='delivered' and v_order.balance_due>0 then raise exception 'El pedido tiene saldo pendiente. Registrá el pago antes de confirmar la entrega'; end if;
 if p_status='delivered' and nullif(trim(coalesce(p_recipient_name,'')),'') is null then raise exception 'Indicá quién recibió el pedido'; end if;
 v_old=jsonb_build_object('status',v_job.status,'assigned_to',v_job.assigned_to,'scheduled_at',v_job.scheduled_at);
 update public.forma_delivery_jobs set
  status=p_status,assigned_to=p_assigned_to,scheduled_at=p_scheduled_at,
  address=nullif(left(trim(coalesce(p_address,'')),500),''),
  zone=nullif(left(trim(coalesce(p_zone,'')),100),''),
  notes=nullif(left(trim(coalesce(p_notes,'')),1000),''),
  recipient_name=nullif(left(trim(coalesce(p_recipient_name,'')),200),''),
  delivered_at=case when p_status='delivered' then coalesce(delivered_at,now()) else null end,
  updated_at=now()
 where id=p_job_id;
 v_new=jsonb_build_object('status',p_status,'assigned_to',p_assigned_to,'scheduled_at',p_scheduled_at,'recipient_name',p_recipient_name);
 if v_old is distinct from v_new then
  insert into public.forma_order_events(order_id,event_type,actor_id,old_value,new_value)
  values(v_job.order_id,'delivery_updated',auth.uid(),v_old,v_new);
 end if;
 if p_status='in_transit' and v_order.status='listo' then
  update public.orders set status='enviado',updated_at=now() where id=v_order.id;
 elsif p_status='delivered' and v_order.status in ('listo','enviado') then
  update public.orders set status='entregado',updated_at=now() where id=v_order.id;
 end if;
 return jsonb_build_object('id',p_job_id,'status',p_status);
end $$;
revoke all on function public.forma_delivery_board() from public,anon;
revoke all on function public.forma_delivery_update(uuid,text,uuid,timestamptz,text,text,text,text) from public,anon;
grant execute on function public.forma_delivery_board() to authenticated;
grant execute on function public.forma_delivery_update(uuid,text,uuid,timestamptz,text,text,text,text) to authenticated;