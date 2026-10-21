-- Reject absent/inactive profiles without changing allowed business roles.
CREATE OR REPLACE FUNCTION public.forma_cash_close(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_shift public.forma_cash_shifts; v_expected numeric;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para cerrar caja' using errcode='42501'; end if;
 if p_counted_cash is null or p_counted_cash<0 or p_counted_cash>1000000000 then raise exception 'Efectivo contado inválido'; end if;
 select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
 if not found or v_shift.closed_at is not null then raise exception 'La caja ya está cerrada'; end if;
 select v_shift.opening_cash+coalesce(sum(m.amount),0) into v_expected
 from public.forma_cash_movements m join public.payment_methods pm on pm.id=m.payment_method_id
 where m.shift_id=p_shift_id and pm.code='cash';
 update public.forma_cash_shifts set closed_at=now(),closed_by=auth.uid(),
 expected_cash=v_expected,counted_cash=p_counted_cash,difference=p_counted_cash-v_expected,
 notes=nullif(trim(coalesce(p_notes,'')),'') where id=p_shift_id;
 return jsonb_build_object('expected_cash',v_expected,'counted_cash',p_counted_cash,'difference',p_counted_cash-v_expected);
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_cash_manual(p_shift_id uuid, p_kind text, p_amount numeric, p_method_id uuid, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_shift public.forma_cash_shifts; v_move uuid; v_code text;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para registrar movimientos' using errcode='42501'; end if;
 if p_kind not in ('expense','adjustment') then raise exception 'Tipo de movimiento inválido'; end if;
 if p_amount is null or p_amount=0 or abs(p_amount)>1000000000 then raise exception 'Importe inválido'; end if;
 if p_kind='expense' and p_amount<0 then raise exception 'Ingresá el egreso como importe positivo'; end if;
 if length(trim(coalesce(p_note,'')))<3 then raise exception 'Indicá el motivo del movimiento'; end if;
 select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
 if not found or v_shift.closed_at is not null then raise exception 'La caja no está abierta'; end if;
 select code into v_code from public.payment_methods where id=p_method_id and active;
 if v_code is null then raise exception 'Medio de pago inválido'; end if;
 insert into public.forma_cash_movements(shift_id,kind,amount,payment_method_id,note,created_by)
 values(p_shift_id,p_kind,case when p_kind='expense' then -p_amount else p_amount end,p_method_id,trim(p_note),auth.uid())
 returning id into v_move;
 return jsonb_build_object('id',v_move);
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_cash_open(p_opening_cash numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_branch uuid; v_shift public.forma_cash_shifts;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para abrir caja' using errcode='42501'; end if;
 if p_opening_cash is null or p_opening_cash<0 or p_opening_cash>1000000000 then raise exception 'Importe inicial inválido'; end if;
 select id into v_branch from public.forma_branches where active order by created_at limit 1;
 if v_branch is null then raise exception 'No hay sucursal activa'; end if;
 if exists(select 1 from public.forma_cash_shifts where branch_id=v_branch and closed_at is null) then raise exception 'Ya hay una caja abierta'; end if;
 insert into public.forma_cash_shifts(branch_id,opened_by,opening_cash)
 values(v_branch,auth.uid(),p_opening_cash) returning * into v_shift;
 return jsonb_build_object('id',v_shift.id,'opening_cash',v_shift.opening_cash);
exception when unique_violation then raise exception 'Ya hay una caja abierta';
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_cash_snapshot()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_shift public.forma_cash_shifts; v_result jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para consultar caja' using errcode='42501'; end if;
 select * into v_shift from public.forma_cash_shifts where closed_at is null order by opened_at desc limit 1;
 select jsonb_build_object(
 'shift',case when v_shift.id is null then null else jsonb_build_object('id',v_shift.id,'opened_at',v_shift.opened_at,'opening_cash',v_shift.opening_cash) end,
 'methods',(select coalesce(jsonb_agg(jsonb_build_object('code',pm.code,'name',pm.name,'id',pm.id,'total',coalesce(x.total,0)) order by pm.sort_order), '[]'::jsonb)
 from public.payment_methods pm left join
 (select payment_method_id,sum(amount) total from public.forma_cash_movements where shift_id=v_shift.id group by payment_method_id) x on x.payment_method_id=pm.id where pm.active),
 'movements',(select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc),'[]'::jsonb) from
 (select m.id,m.kind,m.amount,m.note,m.created_at,pm.name method_name,p.order_id,o.order_number
 from public.forma_cash_movements m left join public.payment_methods pm on pm.id=m.payment_method_id
 left join public.payments p on p.id=m.payment_id left join public.orders o on o.id=p.order_id
 where m.shift_id=v_shift.id order by m.created_at desc limit 80) t),
 'history',(select coalesce(jsonb_agg(to_jsonb(t) order by t.closed_at desc),'[]'::jsonb) from
 (select id,opened_at,closed_at,opening_cash,expected_cash,counted_cash,difference,notes from public.forma_cash_shifts
 where closed_at is not null order by closed_at desc limit 12) t),
 'unlinked',(select jsonb_build_object('count',count(*),'total',coalesce(sum(p.amount),0))
 from public.payments p where p.paid_at>=now()-interval '30 days' and not exists
 (select 1 from public.forma_cash_movements m where m.payment_id=p.id))
 ) into v_result;
 return v_result;
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_production_board()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_jobs jsonb; v_staff jsonb; v_counts jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permisos para producción' using errcode='42501'; end if;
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
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_production_consume_material(p_job_id uuid, p_item_id uuid, p_quantity numeric, p_request_key uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_role text:=public.forma_current_role(); v_job public.forma_production_jobs%rowtype;
 v_item public.forma_inventory_items%rowtype; v_order public.orders%rowtype;
 v_before numeric;v_after numeric;v_move uuid;v_existing public.forma_production_material_usages%rowtype;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','production') then raise exception 'Sin permisos para consumir materiales' using errcode='42501'; end if;
 if p_request_key is null then raise exception 'Falta identificador de operación' using errcode='22023'; end if;
 if p_quantity is null or p_quantity<=0 or p_quantity<>trunc(p_quantity,3) or p_quantity>100000000
 then raise exception 'Cantidad inválida' using errcode='22023'; end if;
 -- Serializar solicitudes repetidas antes de descontar existencias.
 perform pg_advisory_xact_lock(hashtextextended(p_request_key::text,0));
 select * into v_existing from public.forma_production_material_usages where request_key=p_request_key;
 if found then
  if v_existing.job_id<>p_job_id or v_existing.item_id<>p_item_id or v_existing.quantity<>p_quantity
  then raise exception 'Identificador reutilizado con datos diferentes' using errcode='22023'; end if;
  return jsonb_build_object('id',v_existing.id,'duplicate',true,'quantity',v_existing.quantity);
 end if;
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo de producción inexistente' using errcode='22023'; end if;
 if v_job.status not in ('in_progress','proof_pending','approved')
 then raise exception 'El trabajo debe estar en producción o revisión para registrar consumo' using errcode='22023'; end if;
 select o.* into v_order from public.orders o join public.order_items oi on oi.order_id=o.id
 where oi.id=v_job.order_item_id for update of o;
 if not found or v_order.status='cancelado' or coalesce(v_order.paid_amount,0)<coalesce(v_order.deposit_required,0)
 then raise exception 'El pedido no cumple las condiciones de producción' using errcode='22023'; end if;
 select * into v_item from public.forma_inventory_items where id=p_item_id for update;
 if not found or not v_item.active then raise exception 'Insumo inexistente o archivado' using errcode='22023'; end if;
 if v_item.branch_id is not null and v_order.branch_id is not null and v_item.branch_id<>v_order.branch_id
 then raise exception 'El insumo pertenece a otra sucursal' using errcode='22023'; end if;
 select coalesce(sum(quantity_delta),0) into v_before from public.forma_stock_movements where item_id=p_item_id;
 v_after:=v_before-p_quantity;
 if v_after<0 then raise exception 'Stock insuficiente: % % disponibles',v_before,v_item.unit using errcode='22023'; end if;
 insert into public.forma_stock_movements(item_id,quantity_delta,reason,order_id,created_by)
 values(p_item_id,-p_quantity,'consumo',v_order.id,auth.uid()) returning id into v_move;
 insert into public.forma_production_material_usages(request_key,job_id,item_id,stock_movement_id,quantity,created_by)
 values(p_request_key,p_job_id,p_item_id,v_move,p_quantity,auth.uid()) returning * into v_existing;
 return jsonb_build_object('id',v_existing.id,'duplicate',false,'before',v_before,'after',v_after,
  'low_stock',v_after<=v_item.min_stock,'unit',v_item.unit);
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_production_materials()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_role text:=public.forma_current_role(); v_items jsonb; v_usage jsonb;
begin
 if auth.uid() is null or coalesce(v_role,'') not in ('admin','production') then raise exception 'Sin permisos para consultar materiales' using errcode='42501'; end if;
 select coalesce(jsonb_agg(to_jsonb(t) order by t.name),'[]'::jsonb) into v_items
 from (
  select i.id,i.code,i.name,i.unit,i.min_stock,i.active,coalesce(sum(m.quantity_delta),0) stock
  from public.forma_inventory_items i left join public.forma_stock_movements m on m.item_id=i.id
  where i.active group by i.id,i.code,i.name,i.unit,i.min_stock,i.active
 ) t;
 select coalesce(jsonb_agg(to_jsonb(u) order by u.created_at desc),'[]'::jsonb) into v_usage
 from (
  select mu.id,mu.job_id,mu.item_id,mu.quantity,mu.created_at,
   i.name item_name,i.unit,coalesce(p.display_name,p.email) actor
  from public.forma_production_material_usages mu
  join public.forma_inventory_items i on i.id=mu.item_id
  left join public.profiles p on p.id=mu.created_by
  order by mu.created_at desc limit 300
 ) u;
 return jsonb_build_object('items',v_items,'usages',v_usage);
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_production_update(p_job_id uuid, p_status text, p_assigned_to uuid DEFAULT NULL::uuid, p_due_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_job public.forma_production_jobs;v_order public.orders;v_old jsonb;v_new jsonb;v_recipe jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permisos para producción' using errcode='42501'; end if;
 if p_status not in ('queued','in_progress','proof_pending','approved','completed','blocked') then raise exception 'Estado inválido'; end if;
 select * into v_job from public.forma_production_jobs where id=p_job_id for update;
 if not found then raise exception 'Trabajo no encontrado'; end if;
 select o.* into v_order from public.orders o join public.order_items i on i.order_id=o.id where i.id=v_job.order_item_id for update of o;
 if v_order.status not in ('confirmado','en_produccion','listo') then raise exception 'Pedido fuera de producción'; end if;
 if v_order.paid_amount<greatest(0,v_order.deposit_required) then raise exception 'El anticipo requerido no está completo'; end if;
 if p_assigned_to is not null and not exists(select 1 from public.profiles where id=p_assigned_to and active and role in ('admin','seller','production')) then raise exception 'Responsable inválido'; end if;
 v_old=jsonb_build_object('status',v_job.status,'assigned_to',v_job.assigned_to,'due_at',v_job.due_at,'notes',v_job.notes);
 if p_status='completed' and v_job.status<>'completed' then
  v_recipe:=public.forma_apply_job_recipe(p_job_id);
 end if;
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
 if not exists(select 1 from public.forma_production_jobs pj join public.order_items oi on oi.id=pj.order_item_id
   where oi.order_id=v_order.id and pj.status<>'completed')
   and v_order.status in ('confirmado','en_produccion') then
  update public.orders set status='listo' where id=v_order.id;
 end if;
 return jsonb_build_object('id',p_job_id,'status',p_status,'recipe',v_recipe);
end $function$
;

CREATE OR REPLACE FUNCTION public.forma_recipe_job_preview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_data jsonb;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permiso de producción' using errcode='42501'; end if;
 select coalesce(jsonb_agg(jsonb_build_object(
 'job_id',j.id,'configured',exists(select 1 from public.forma_material_recipes r where r.product_id=oi.product_id and
   (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))),
 'already_applied',exists(select 1 from public.forma_recipe_job_applications a where a.job_id=j.id),
 'materials',coalesce((select jsonb_agg(jsonb_build_object(
   'id',r.item_id,'name',m.name,'unit',m.unit,
   'required',round(r.quantity_per_unit*oi.quantity,3),
   'manual',coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0),
   'pending',greatest(0,round(r.quantity_per_unit*oi.quantity,3)-coalesce((select sum(u.quantity) from public.forma_production_material_usages u where u.job_id=j.id and u.item_id=r.item_id),0)),
   'stock',coalesce((select sum(sm.quantity_delta) from public.forma_stock_movements sm where sm.item_id=r.item_id),0)
 ) order by m.name)
 from public.forma_material_recipes r join public.forma_inventory_items m on m.id=r.item_id
 where r.product_id=oi.product_id and
  (r.variant_id=oi.variant_id or (r.variant_id is null and not exists(select 1 from public.forma_material_recipes x where x.variant_id=oi.variant_id)))
 ),'[]'::jsonb)
 ) order by j.updated_at desc),'[]'::jsonb) into v_data
 from public.forma_production_jobs j join public.order_items oi on oi.id=j.order_item_id
 join public.orders o on o.id=oi.order_id
 where o.status not in ('cancelado','presupuesto','esperando_confirmacion') ;
 return v_data;
end $function$
;

