-- SISTEMA FORMA | FORMA PRUEBAS (exlrbhwrsqncxjrknpnn) · SQL Editor · migración 20261106130000 (producción sin importes)
-- Ejecutar los bloques EN ORDEN. NO usar en FORMA PEDIDOS. NO usar supabase db push. No contiene datos ni credenciales.

-- ═════ BLOQUE A · Estado previo (solo lectura). Guardar el resultado. ═════
select pg_get_expr(polqual,polrelid) as politica_pedidos from pg_policy where polname='forma_orders_read';
-- Esperado: incluye 'production' en la lista ('admin','seller','cashier','production').
select md5(pg_get_functiondef('public.forma_production_board()'::regprocedure)) as huella_tablero,
       position('payment_ok' in pg_get_functiondef('public.forma_production_board()'::regprocedure))>0 as ya_corregido; -- esperado: false

-- ═════ BLOQUE B · Corrección ═════
begin;
-- Producción no recibe información financiera desde el servidor (V4 §3: "Producción no ve importes").
-- 1. Sin lectura directa de pedidos: deja de recibir total, saldo, pagos y, por herencia de RLS, precios de renglones.
--    Su trabajo sigue por las funciones de producción (tablero, avance, materiales, recetas).
-- 2. El tablero informa si el pago habilita producción (payment_ok) sin montos; admin y ventas siguen viendo los importes.
-- No cambia reglas comerciales: el anticipo exigido y la habilitación por pago son los mismos.
alter policy forma_orders_read on public.orders
 using(public.forma_current_role() in ('admin','seller','cashier')
   or (public.forma_current_role()='representative' and created_by=(select auth.uid()))
   or (public.forma_current_role()='delivery' and id in
      (select order_id from public.forma_delivery_jobs where assigned_to=(select auth.uid()))));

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
 on conflict(order_item_id) do nothing;
 select coalesce(jsonb_agg(to_jsonb(j) order by j.priority desc,j.created_at asc),'[]'::jsonb)
 into v_jobs from (
 select p.id,p.order_item_id,p.assigned_to,p.priority,p.status,p.due_at,p.started_at,p.finished_at,p.notes,
 i.order_id,i.product_name,i.product_code,i.quantity,i.configuration,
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
end $function$
;

commit;

-- ═════ BLOQUE C · Verificación (solo lectura) ═════
select pg_get_expr(polqual,polrelid) like '%production%' as produccion_lee_pedidos   -- esperado: false
from pg_policy where polname='forma_orders_read';
select position('payment_ok' in pg_get_functiondef('public.forma_production_board()'::regprocedure))>0 as tablero_corregido; -- true

-- ═════ BLOQUE R · Reversión (vuelve exactamente al estado anterior) ═════
-- begin;
-- alter policy forma_orders_read on public.orders
--  using(public.forma_current_role() in ('admin','seller','cashier','production')
--    or (public.forma_current_role()='representative' and created_by=(select auth.uid()))
--    or (public.forma_current_role()='delivery' and id in
--       (select order_id from public.forma_delivery_jobs where assigned_to=(select auth.uid()))));
-- y volver a ejecutar la definición anterior del tablero (de 20261021035439):
-- CREATE OR REPLACE FUNCTION public.forma_production_board()
--  RETURNS jsonb
--  LANGUAGE plpgsql
--  SECURITY DEFINER
--  SET search_path TO 'public', 'pg_temp'
-- AS $function$
-- declare v_jobs jsonb; v_staff jsonb; v_counts jsonb;
-- begin
--  if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','seller','production') then raise exception 'Sin permisos para producción' using errcode='42501'; end if;
--  insert into public.forma_production_jobs(order_item_id,priority,status)
--  select i.id,case when o.urgent then 10 else 0 end,'queued'
--  from public.order_items i join public.orders o on o.id=i.order_id
--  where o.status in ('confirmado','en_produccion')
--  and o.paid_amount>=greatest(0,o.deposit_required)
--  and i.is_quote=false
--  on conflict(order_item_id) do nothing;
--  select coalesce(jsonb_agg(to_jsonb(j) order by j.priority desc,j.created_at asc),'[]'::jsonb)
--  into v_jobs from (
--  select p.id,p.order_item_id,p.assigned_to,p.priority,p.status,p.due_at,p.started_at,p.finished_at,p.notes,
--  i.order_id,i.product_name,i.product_code,i.quantity,i.configuration,
--  o.order_number,o.status order_status,o.urgent,o.paid_amount,o.deposit_required,o.created_at,
--  c.full_name customer_name,coalesce(pr.display_name,pr.email) assignee_name
--  from public.forma_production_jobs p
--  join public.order_items i on i.id=p.order_item_id
--  join public.orders o on o.id=i.order_id
--  left join public.customers c on c.id=o.customer_id
--  left join public.profiles pr on pr.id=p.assigned_to
--  where o.status not in ('cancelado','presupuesto','esperando_confirmacion','entregado','enviado')
--  order by p.priority desc,o.created_at asc limit 120
--  ) j;
--  select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',coalesce(display_name,email),'role',role) order by coalesce(display_name,email)),'[]'::jsonb)
--  into v_staff from public.profiles where active and role in ('admin','seller','production');
--  select jsonb_build_object(
--  'queued',count(*) filter(where status='queued'),
--  'in_progress',count(*) filter(where status='in_progress'),
--  'proof_pending',count(*) filter(where status='proof_pending'),
--  'approved',count(*) filter(where status='approved'),
--  'blocked',count(*) filter(where status='blocked'),
--  'completed',count(*) filter(where status='completed')
--  ) into v_counts from public.forma_production_jobs;
--  return jsonb_build_object('jobs',v_jobs,'staff',v_staff,'counts',v_counts);
-- end $function$
-- ;
-- commit;