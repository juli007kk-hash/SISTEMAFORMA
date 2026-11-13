-- SISTEMA FORMA | FORMA PRUEBAS (exlrbhwrsqncxjrknpnn) · SQL Editor · migración 20261113120000 (vendedor + caja)
-- PREPARADO, NO EJECUTADO. Requiere autorización. NO usar en FORMA PEDIDOS. NO usar supabase db push.
-- Ejecutar los bloques EN ORDEN. No contiene datos ni credenciales.

-- ═════ BLOQUE A · Estado previo (solo lectura). Guardar el resultado. ═════
select to_regclass('public.forma_staff_capabilities') is null as tabla_no_existe,          -- esperado: true
 (select string_agg(proname||'='||md5(replace(prosrc,E'\r','')),' ' order by proname) from pg_proc
  where pronamespace='public'::regnamespace and proname in ('forma_cash_open','forma_cash_manual','forma_cash_close','forma_cash_snapshot')) as huellas_caja;
-- Esperado (validación del 06/11): forma_cash_close=23cba6b47b3c640a52e27406967df8ac forma_cash_manual=931dbb3b279299951b87eebeece827ec
--   forma_cash_open=36041c58417d0748e39d70adcc9a9ec1 forma_cash_snapshot=07db0153225d4325de760823e502d5d4
-- Si algo difiere, NO ejecutar el bloque B.

-- ═════ BLOQUE B · Cambio (una transacción: si falla, no queda nada) ═════
begin;-- Permisos combinados: un vendedor puede además operar la caja si un admin lo habilita (caso: Vani, vendedora y caja).
-- El rol sigue siendo único ('seller'); "cash" es una capacidad adicional, registrada (quién y cuándo) y revocable.
-- Solo un vendedor activo puede recibirla y solo tiene efecto mientras siga siendo vendedor activo.
-- No cambia reglas comerciales ni las reglas de caja: las funciones de caja son las mismas, con el nuevo control de acceso.
create table if not exists public.forma_staff_capabilities(
 id uuid primary key default gen_random_uuid(),
 user_id uuid not null references public.profiles(id),
 capability text not null check(capability in ('cash')),
 granted_by uuid not null references public.profiles(id),
 granted_at timestamptz not null default now(),
 revoked_by uuid references public.profiles(id),
 revoked_at timestamptz,
 check((revoked_at is null)=(revoked_by is null)));
create unique index if not exists forma_staff_capabilities_active
 on public.forma_staff_capabilities(user_id,capability) where revoked_at is null;
-- Sin acceso directo desde el navegador: solo mediante las funciones de abajo.
alter table public.forma_staff_capabilities enable row level security;
revoke all on public.forma_staff_capabilities from anon,authenticated;

create or replace function public.forma_can_operate_cash() returns boolean
language sql stable security definer set search_path = '' as $$
 select exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.active
  and (p.role in ('admin','cashier')
   or (p.role='seller' and exists(select 1 from public.forma_staff_capabilities c
       where c.user_id=p.id and c.capability='cash' and c.revoked_at is null))));
$$;
revoke all on function public.forma_can_operate_cash() from public,anon;
grant execute on function public.forma_can_operate_cash() to authenticated;

create or replace function public.forma_admin_set_staff_capability(p_user_id uuid, p_capability text, p_enabled boolean)
 returns jsonb language plpgsql security definer set search_path to 'public','pg_temp' as $function$
declare v_target public.profiles%rowtype;
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'')<>'admin' then raise exception 'Sin permisos para administrar usuarios' using errcode='42501'; end if;
 if p_capability is distinct from 'cash' then raise exception 'Permiso inválido'; end if;
 if p_enabled is null then raise exception 'Indicá si el permiso se habilita o se quita'; end if;
 perform pg_advisory_xact_lock(910177,102);
 select * into v_target from public.profiles where id=p_user_id;
 if not found then raise exception 'Usuario inexistente'; end if;
 if p_enabled then
  if not v_target.active or v_target.role<>'seller' then raise exception 'Solo un vendedor activo puede recibir el permiso de caja'; end if;
  insert into public.forma_staff_capabilities(user_id,capability,granted_by)
  select p_user_id,p_capability,auth.uid()
  where not exists(select 1 from public.forma_staff_capabilities where user_id=p_user_id and capability=p_capability and revoked_at is null);
 else
  update public.forma_staff_capabilities set revoked_at=now(),revoked_by=auth.uid()
  where user_id=p_user_id and capability=p_capability and revoked_at is null;
 end if;
 return jsonb_build_object('user_id',p_user_id,'capability',p_capability,'enabled',p_enabled);
end $function$;
revoke all on function public.forma_admin_set_staff_capability(uuid,text,boolean) from public,anon;
grant execute on function public.forma_admin_set_staff_capability(uuid,text,boolean) to authenticated;

create or replace function public.forma_admin_staff_capabilities() returns jsonb
language plpgsql stable security definer set search_path to 'public','pg_temp' as $function$
begin
 if auth.uid() is null or coalesce(public.forma_current_role(),'')<>'admin' then raise exception 'Sin permisos para administrar usuarios' using errcode='42501'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('user_id',user_id,'capability',capability,'granted_at',granted_at) order by granted_at),'[]'::jsonb)
  from public.forma_staff_capabilities where revoked_at is null);
end $function$;
revoke all on function public.forma_admin_staff_capabilities() from public,anon;
grant execute on function public.forma_admin_staff_capabilities() to authenticated;

-- Funciones de caja (copias exactas de 20261021035439, salvo la línea de control de acceso).
CREATE OR REPLACE FUNCTION public.forma_cash_close(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_shift public.forma_cash_shifts; v_expected numeric;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para cerrar caja' using errcode='42501'; end if;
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
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para registrar movimientos' using errcode='42501'; end if;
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
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para abrir caja' using errcode='42501'; end if;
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
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para consultar caja' using errcode='42501'; end if;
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
commit;

-- ═════ BLOQUE C · Verificación (solo lectura) ═════
select to_regclass('public.forma_staff_capabilities') is not null as tabla_creada,                                        -- true
 has_table_privilege('authenticated','public.forma_staff_capabilities','SELECT') as navegador_lee_tabla,                -- false
 has_function_privilege('anon','public.forma_can_operate_cash()','EXECUTE') as anon_ejecuta,                            -- false
 (select count(*) from pg_proc where pronamespace='public'::regnamespace and proname like 'forma_cash_%'
   and prosrc like '%forma_can_operate_cash()%') as funciones_caja_con_nuevo_control,                                    -- 4
 (select count(*) from public.forma_staff_capabilities) as permisos_otorgados;                                           -- 0

-- ═════ BLOQUE R · Reversión (vuelve al control anterior: solo admin y caja operan la caja) ═════
-- Quitar el comentario de todo el bloque y ejecutarlo junto.
-- begin;-- CREATE OR REPLACE FUNCTION public.forma_cash_close(p_shift_id uuid, p_counted_cash numeric, p_notes text DEFAULT NULL::text)
--  RETURNS jsonb
--  LANGUAGE plpgsql
--  SECURITY DEFINER
--  SET search_path TO 'public', 'pg_temp'
-- AS $function$
-- declare v_shift public.forma_cash_shifts; v_expected numeric;
-- begin
--  if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para cerrar caja' using errcode='42501'; end if;
--  if p_counted_cash is null or p_counted_cash<0 or p_counted_cash>1000000000 then raise exception 'Efectivo contado inválido'; end if;
--  select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
--  if not found or v_shift.closed_at is not null then raise exception 'La caja ya está cerrada'; end if;
--  select v_shift.opening_cash+coalesce(sum(m.amount),0) into v_expected
--  from public.forma_cash_movements m join public.payment_methods pm on pm.id=m.payment_method_id
--  where m.shift_id=p_shift_id and pm.code='cash';
--  update public.forma_cash_shifts set closed_at=now(),closed_by=auth.uid(),
--  expected_cash=v_expected,counted_cash=p_counted_cash,difference=p_counted_cash-v_expected,
--  notes=nullif(trim(coalesce(p_notes,'')),'') where id=p_shift_id;
--  return jsonb_build_object('expected_cash',v_expected,'counted_cash',p_counted_cash,'difference',p_counted_cash-v_expected);
-- end $function$
-- ;
-- 
-- CREATE OR REPLACE FUNCTION public.forma_cash_manual(p_shift_id uuid, p_kind text, p_amount numeric, p_method_id uuid, p_note text)
--  RETURNS jsonb
--  LANGUAGE plpgsql
--  SECURITY DEFINER
--  SET search_path TO 'public', 'pg_temp'
-- AS $function$
-- declare v_shift public.forma_cash_shifts; v_move uuid; v_code text;
-- begin
--  if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para registrar movimientos' using errcode='42501'; end if;
--  if p_kind not in ('expense','adjustment') then raise exception 'Tipo de movimiento inválido'; end if;
--  if p_amount is null or p_amount=0 or abs(p_amount)>1000000000 then raise exception 'Importe inválido'; end if;
--  if p_kind='expense' and p_amount<0 then raise exception 'Ingresá el egreso como importe positivo'; end if;
--  if length(trim(coalesce(p_note,'')))<3 then raise exception 'Indicá el motivo del movimiento'; end if;
--  select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
--  if not found or v_shift.closed_at is not null then raise exception 'La caja no está abierta'; end if;
--  select code into v_code from public.payment_methods where id=p_method_id and active;
--  if v_code is null then raise exception 'Medio de pago inválido'; end if;
--  insert into public.forma_cash_movements(shift_id,kind,amount,payment_method_id,note,created_by)
--  values(p_shift_id,p_kind,case when p_kind='expense' then -p_amount else p_amount end,p_method_id,trim(p_note),auth.uid())
--  returning id into v_move;
--  return jsonb_build_object('id',v_move);
-- end $function$
-- ;
-- 
-- CREATE OR REPLACE FUNCTION public.forma_cash_open(p_opening_cash numeric)
--  RETURNS jsonb
--  LANGUAGE plpgsql
--  SECURITY DEFINER
--  SET search_path TO 'public', 'pg_temp'
-- AS $function$
-- declare v_branch uuid; v_shift public.forma_cash_shifts;
-- begin
--  if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para abrir caja' using errcode='42501'; end if;
--  if p_opening_cash is null or p_opening_cash<0 or p_opening_cash>1000000000 then raise exception 'Importe inicial inválido'; end if;
--  select id into v_branch from public.forma_branches where active order by created_at limit 1;
--  if v_branch is null then raise exception 'No hay sucursal activa'; end if;
--  if exists(select 1 from public.forma_cash_shifts where branch_id=v_branch and closed_at is null) then raise exception 'Ya hay una caja abierta'; end if;
--  insert into public.forma_cash_shifts(branch_id,opened_by,opening_cash)
--  values(v_branch,auth.uid(),p_opening_cash) returning * into v_shift;
--  return jsonb_build_object('id',v_shift.id,'opening_cash',v_shift.opening_cash);
-- exception when unique_violation then raise exception 'Ya hay una caja abierta';
-- end $function$
-- ;
-- 
-- CREATE OR REPLACE FUNCTION public.forma_cash_snapshot()
--  RETURNS jsonb
--  LANGUAGE plpgsql
--  SECURITY DEFINER
--  SET search_path TO 'public', 'pg_temp'
-- AS $function$
-- declare v_shift public.forma_cash_shifts; v_result jsonb;
-- begin
--  if auth.uid() is null or coalesce(public.forma_current_role(),'') not in ('admin','cashier') then raise exception 'Sin permisos para consultar caja' using errcode='42501'; end if;
--  select * into v_shift from public.forma_cash_shifts where closed_at is null order by opened_at desc limit 1;
--  select jsonb_build_object(
--  'shift',case when v_shift.id is null then null else jsonb_build_object('id',v_shift.id,'opened_at',v_shift.opened_at,'opening_cash',v_shift.opening_cash) end,
--  'methods',(select coalesce(jsonb_agg(jsonb_build_object('code',pm.code,'name',pm.name,'id',pm.id,'total',coalesce(x.total,0)) order by pm.sort_order), '[]'::jsonb)
--  from public.payment_methods pm left join
--  (select payment_method_id,sum(amount) total from public.forma_cash_movements where shift_id=v_shift.id group by payment_method_id) x on x.payment_method_id=pm.id where pm.active),
--  'movements',(select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc),'[]'::jsonb) from
--  (select m.id,m.kind,m.amount,m.note,m.created_at,pm.name method_name,p.order_id,o.order_number
--  from public.forma_cash_movements m left join public.payment_methods pm on pm.id=m.payment_method_id
--  left join public.payments p on p.id=m.payment_id left join public.orders o on o.id=p.order_id
--  where m.shift_id=v_shift.id order by m.created_at desc limit 80) t),
--  'history',(select coalesce(jsonb_agg(to_jsonb(t) order by t.closed_at desc),'[]'::jsonb) from
--  (select id,opened_at,closed_at,opening_cash,expected_cash,counted_cash,difference,notes from public.forma_cash_shifts
--  where closed_at is not null order by closed_at desc limit 12) t),
--  'unlinked',(select jsonb_build_object('count',count(*),'total',coalesce(sum(p.amount),0))
--  from public.payments p where p.paid_at>=now()-interval '30 days' and not exists
--  (select 1 from public.forma_cash_movements m where m.payment_id=p.id))
--  ) into v_result;
--  return v_result;
-- end $function$
-- ;

-- drop function if exists public.forma_admin_staff_capabilities();
-- drop function if exists public.forma_admin_set_staff_capability(uuid,text,boolean);
-- drop function if exists public.forma_can_operate_cash();
-- La tabla conserva el historial de quién otorgó o quitó el permiso: borrarla solo si está vacía.
-- do $$ begin if not exists(select 1 from public.forma_staff_capabilities) then drop table public.forma_staff_capabilities; end if; end $$;
-- commit;