-- Corrección de SQLSTATE 42702: ambas tablas tienen columna status.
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
  'pending',count(*) filter(where d.status='pending'),
  'assigned',count(*) filter(where d.status='assigned'),
  'in_transit',count(*) filter(where d.status='in_transit'),
  'delivered',count(*) filter(where d.status='delivered'),
  'failed',count(*) filter(where d.status='failed')
 ) into v_counts
 from public.forma_delivery_jobs d join public.orders o on o.id=d.order_id
 where (v_role in ('admin','seller') or d.assigned_to=auth.uid()) and o.status<>'cancelado';
 return jsonb_build_object('jobs',v_jobs,'staff',v_staff,'counts',v_counts,'role',v_role);
end $$;

