-- SISTEMA FORMA | Paquete B: caja individual por empleado y turno. Solo local hasta su autorización.
-- Decisiones del 17/11: cajón compartido con el efectivo separado por empleado; Julián, Lulú y Vani cobran según permisos;
-- varios turnos simultáneos; todo cobro entra al turno de quien cobra; transferencia y QR no suman efectivo;
-- traspasos con origen, destino y confirmación; diferencias revisadas por administración; retiros personales solo
-- administración; lo cargado sin conexión nunca se imputa a un turno cerrado; los movimientos no se borran.
-- Requiere 20261117130000 (forma_payment_record). PRECONDICIÓN: ninguna caja abierta al aplicar.
do $$ begin
 if exists(select 1 from public.forma_cash_shifts where closed_at is null) then
  raise exception 'PRECONDICION: hay cajas abiertas. Cerralas antes de aplicar la caja individual.'; end if;
end $$;

-- ---------- Turnos ----------
drop index if exists public.forma_one_open_shift;
drop index if exists public.forma_one_open_cash_shift_per_branch;
create unique index if not exists forma_one_open_shift_per_user on public.forma_cash_shifts(opened_by) where closed_at is null;
alter table public.forma_cash_shifts add column if not exists difference_status text
 check(difference_status in ('sin_diferencia','pendiente_revision','revisada'));
alter table public.forma_cash_shifts add column if not exists difference_reason text;
alter table public.forma_cash_shifts add column if not exists reviewed_by uuid references public.profiles(id);
alter table public.forma_cash_shifts add column if not exists reviewed_at timestamptz;
alter table public.forma_cash_shifts add column if not exists review_note text;
alter table public.forma_cash_shifts add column if not exists forced_reason text;

-- ---------- Movimientos ----------
do $$ declare r record; begin
 for r in select conname from pg_constraint where conrelid='public.forma_cash_movements'::regclass and contype='c'
   and pg_get_constraintdef(oid) like '%kind%' loop
  execute format('alter table public.forma_cash_movements drop constraint %I',r.conname); end loop;
end $$;
alter table public.forma_cash_movements add constraint forma_cash_movements_kind_check
 check(kind in ('opening','payment','expense','refund','adjustment','withdrawal','transfer_out','transfer_in'));
alter table public.forma_cash_movements add column if not exists transfer_id uuid;
alter table public.forma_cash_movements add column if not exists order_id uuid references public.orders(id);
create unique index if not exists forma_cash_transfer_once on public.forma_cash_movements(transfer_id,kind) where transfer_id is not null;
-- Nada se borra ni se edita: las correcciones son movimientos nuevos.
create or replace function public.forma_cash_immutable() returns trigger language plpgsql set search_path='' as $$
begin raise exception 'MOVIMIENTO_INMUTABLE: los registros de caja no se modifican ni se borran' using errcode='42501'; end $$;
revoke all on function public.forma_cash_immutable() from public,anon,authenticated;
drop trigger if exists forma_cash_movements_immutable on public.forma_cash_movements;
create trigger forma_cash_movements_immutable before update or delete on public.forma_cash_movements
 for each row execute function public.forma_cash_immutable();
drop trigger if exists forma_cash_shifts_no_delete on public.forma_cash_shifts;
create trigger forma_cash_shifts_no_delete before delete on public.forma_cash_shifts
 for each row execute function public.forma_cash_immutable();

alter table public.payments add column if not exists shift_id uuid references public.forma_cash_shifts(id);
create index if not exists forma_payments_shift_idx on public.payments(shift_id);

create table if not exists public.forma_cash_transfers(
 id uuid primary key default gen_random_uuid(),
 from_shift_id uuid not null references public.forma_cash_shifts(id),
 to_shift_id uuid not null references public.forma_cash_shifts(id),
 amount numeric(12,2) not null check(amount>0),
 note text,
 status text not null default 'pendiente' check(status in ('pendiente','aceptado','rechazado','anulado')),
 created_by uuid not null references public.profiles(id),created_at timestamptz not null default now(),
 resolved_by uuid references public.profiles(id),resolved_at timestamptz,
 check(from_shift_id<>to_shift_id));
alter table public.forma_cash_transfers enable row level security;
revoke all on public.forma_cash_transfers from anon,authenticated;

-- Reintegros de anulaciones (Paquete A): estado y monto reintegrado.
alter table public.forma_order_cancellations add column if not exists refunded_amount numeric(14,2) not null default 0;
do $$ declare r record; begin
 for r in select conname from pg_constraint where conrelid='public.forma_order_cancellations'::regclass and contype='c'
   and pg_get_constraintdef(oid) like '%refund_status%' loop
  execute format('alter table public.forma_order_cancellations drop constraint %I',r.conname); end loop;
end $$;
alter table public.forma_order_cancellations add constraint forma_order_cancellations_refund_status_check
 check(refund_status in ('sin_cobros','reintegro_pendiente','reintegro_parcial','reintegrado'));

-- ---------- Funciones internas ----------
create or replace function public.forma_cash_expected(p_shift_id uuid) returns numeric
language sql stable security definer set search_path='' as $$
 select s.opening_cash+coalesce((select sum(m.amount) from public.forma_cash_movements m join public.payment_methods pm on pm.id=m.payment_method_id
   where m.shift_id=s.id and pm.code='cash'),0) from public.forma_cash_shifts s where s.id=p_shift_id
$$;
revoke all on function public.forma_cash_expected(uuid) from public,anon,authenticated;

create or replace function public.forma_cash_cash_method() returns uuid
language sql stable security definer set search_path='' as $$ select id from public.payment_methods where code='cash' limit 1 $$;
revoke all on function public.forma_cash_cash_method() from public,anon,authenticated;

-- Todo cobro de personal del local entra al turno abierto de quien cobra. Si el pedido trae el turno capturado
-- (venta sin conexión) y ese turno ya se cerró, se rechaza: no se imputa a otro turno automáticamente.
create or replace function public.forma_payment_record(p_order_id uuid,p_method_id uuid,p_amount numeric,p_actor uuid,p_shift_id uuid default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare v_role text; v_shift public.forma_cash_shifts%rowtype; v_id uuid;
begin
 select role into v_role from public.profiles where id=p_actor;
 if v_role='representative' then
  -- Efectivo en poder de la preventista hasta su rendición (20261113130000): fuera de la caja del local.
  insert into public.payments(order_id,payment_method_id,amount,created_by) values(p_order_id,p_method_id,p_amount,p_actor) returning id into v_id;
  return v_id;
 end if;
 if p_shift_id is not null then
  select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
  if not found or v_shift.opened_by<>p_actor then
   raise exception 'CAJA_INVALIDA: el turno indicado no es tuyo' using errcode='22023'; end if;
  if v_shift.closed_at is not null then
   raise exception 'CAJA_CERRADA: el turno en que se tomó este cobro ya se cerró; no se imputa a otro turno. Revisalo con administración' using errcode='23514'; end if;
 else
  select * into v_shift from public.forma_cash_shifts where opened_by=p_actor and closed_at is null for update;
  if not found then
   raise exception 'CAJA_NO_ABIERTA: abrí tu caja para registrar cobros' using errcode='23514'; end if;
 end if;
 insert into public.payments(order_id,payment_method_id,amount,created_by,shift_id)
 values(p_order_id,p_method_id,p_amount,p_actor,v_shift.id) returning id into v_id;
 return v_id;
end $$;
revoke all on function public.forma_payment_record(uuid,uuid,numeric,uuid,uuid) from public,anon,authenticated;

create or replace function public.forma_cash_payment_trigger()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
begin
 if new.shift_id is null then return new; end if;  -- preventistas e históricos: fuera de la caja del local
 insert into public.forma_cash_movements(shift_id,payment_id,kind,amount,payment_method_id,note,created_by,order_id)
 values(new.shift_id,new.id,'payment',new.amount,new.payment_method_id,'Cobro de pedido',coalesce(new.created_by,auth.uid()),new.order_id)
 on conflict (payment_id) where payment_id is not null do nothing;
 return new;
end $$;
revoke execute on function public.forma_cash_payment_trigger() from public,anon,authenticated;

-- ---------- Cobro combinado ----------
create or replace function public.forma_register_payments(p_order_id uuid,p_parts jsonb,p_request_id uuid,p_shift_id uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare v_uid uuid:=auth.uid(); v_role text; v_key public.forma_idempotency%rowtype; v_hash text; v_order public.orders%rowtype;
 v_part jsonb; v_sum numeric:=0; v_paid numeric; v_ids jsonb:='[]'::jsonb; v_result jsonb;
begin
 if v_uid is null then raise exception 'Sesión requerida' using errcode='28000'; end if;
 select role into v_role from public.profiles where id=v_uid and active;
 if v_role is null or v_role not in ('admin','seller') then raise exception 'Sin permiso para cobrar' using errcode='42501'; end if;
 if p_order_id is null or p_request_id is null or jsonb_typeof(p_parts)<>'array' or jsonb_array_length(p_parts) not between 1 and 5 then
  raise exception 'Datos de pago inválidos' using errcode='22023'; end if;
 for v_part in select value from jsonb_array_elements(p_parts) loop
  if (v_part->>'amount') is null or (v_part->>'amount')::numeric<=0 or (v_part->>'amount')::numeric<>round((v_part->>'amount')::numeric,2)
   or not exists(select 1 from public.payment_methods where id=nullif(v_part->>'payment_method_id','')::uuid and active) then
   raise exception 'Datos de pago inválidos' using errcode='22023'; end if;
  v_sum:=v_sum+(v_part->>'amount')::numeric;
 end loop;
 v_hash:=encode(extensions.digest(jsonb_build_object('o',p_order_id,'p',p_parts,'s',p_shift_id)::text,'sha256'),'hex');
 insert into public.forma_idempotency(request_id,actor_id,kind,payload_hash) values(p_request_id,v_uid,'payments',v_hash) on conflict(request_id) do nothing;
 select * into v_key from public.forma_idempotency where request_id=p_request_id for update;
 if v_key.actor_id is distinct from v_uid or v_key.kind<>'payments' or v_key.payload_hash<>v_hash then
  raise exception 'Clave de reintento reutilizada con datos diferentes' using errcode='22023'; end if;
 if v_key.result is not null then return v_key.result||'{"replayed":true}'::jsonb; end if;
 select * into v_order from public.orders where id=p_order_id for update;
 if not found then raise exception 'Pedido inexistente' using errcode='22023'; end if;
 if v_order.status='cancelado' then raise exception 'No se puede cobrar un pedido cancelado' using errcode='22023'; end if;
 select coalesce(sum(amount),0) into v_paid from public.payments where order_id=p_order_id;
 if v_paid+v_sum>v_order.total then raise exception 'El pago supera el saldo del pedido' using errcode='22023'; end if;
 for v_part in select value from jsonb_array_elements(p_parts) loop
  v_ids:=v_ids||to_jsonb(public.forma_payment_record(p_order_id,(v_part->>'payment_method_id')::uuid,(v_part->>'amount')::numeric,v_uid,p_shift_id));
 end loop;
 update public.orders set paid_amount=v_paid+v_sum,balance_due=greatest(0,total-v_paid-v_sum) where id=p_order_id;
 v_result:=jsonb_build_object('order_id',p_order_id,'payment_ids',v_ids,'paid_amount',v_paid+v_sum,'balance_due',greatest(0,v_order.total-v_paid-v_sum),'replayed',false);
 update public.forma_idempotency set result=v_result where request_id=p_request_id;
 return v_result;
end $$;
revoke all on function public.forma_register_payments(uuid,jsonb,uuid,uuid) from public,anon;
grant execute on function public.forma_register_payments(uuid,jsonb,uuid,uuid) to authenticated;

-- ---------- Turnos: abrir, movimientos, cerrar ----------
create or replace function public.forma_cash_open(p_opening_cash numeric) returns jsonb
language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare v_branch uuid; v_shift public.forma_cash_shifts;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para abrir caja' using errcode='42501'; end if;
 if p_opening_cash is null or p_opening_cash<0 or p_opening_cash>1000000000 or p_opening_cash<>round(p_opening_cash,2) then raise exception 'Importe inicial inválido'; end if;
 select id into v_branch from public.forma_branches where active order by created_at limit 1;
 if v_branch is null then raise exception 'No hay sucursal activa'; end if;
 if exists(select 1 from public.forma_cash_shifts where opened_by=auth.uid() and closed_at is null) then raise exception 'Ya tenés tu caja abierta'; end if;
 insert into public.forma_cash_shifts(branch_id,opened_by,opening_cash) values(v_branch,auth.uid(),p_opening_cash) returning * into v_shift;
 return jsonb_build_object('id',v_shift.id,'opening_cash',v_shift.opening_cash);
exception when unique_violation then raise exception 'Ya tenés tu caja abierta';
end $$;

-- Egreso: en la caja propia. Ajuste y retiro (personal o a administración): solo administración, en cualquier caja abierta.
create or replace function public.forma_cash_manual(p_shift_id uuid,p_kind text,p_amount numeric,p_method_id uuid,p_note text) returns jsonb
language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare v_shift public.forma_cash_shifts; v_move uuid; v_code text; v_admin boolean:=public.forma_current_role()='admin';
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para registrar movimientos' using errcode='42501'; end if;
 if p_kind not in ('expense','adjustment','withdrawal') then raise exception 'Tipo de movimiento inválido'; end if;
 if p_amount is null or p_amount=0 or abs(p_amount)>1000000000 or p_amount<>round(p_amount,2) then raise exception 'Importe inválido'; end if;
 if p_kind in ('expense','withdrawal') and p_amount<0 then raise exception 'Ingresá el egreso como importe positivo'; end if;
 if length(trim(coalesce(p_note,'')))<3 then raise exception 'Indicá el motivo del movimiento'; end if;
 if p_kind in ('adjustment','withdrawal') and not v_admin then
  raise exception 'SOLO_ADMINISTRACION: ajustes y retiros los registran Julián o Lulú' using errcode='42501'; end if;
 select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
 if not found or v_shift.closed_at is not null then raise exception 'La caja no está abierta'; end if;
 if v_shift.opened_by<>auth.uid() and not (v_admin and p_kind in ('adjustment','withdrawal')) then
  raise exception 'CAJA_AJENA: solo registrás egresos en tu propia caja' using errcode='42501'; end if;
 select code into v_code from public.payment_methods where id=p_method_id and active;
 if v_code is null then raise exception 'Medio de pago inválido'; end if;
 if p_kind='withdrawal' and v_code<>'cash' then raise exception 'Un retiro es de efectivo'; end if;
 insert into public.forma_cash_movements(shift_id,kind,amount,payment_method_id,note,created_by)
 values(p_shift_id,p_kind,case when p_kind in ('expense','withdrawal') then -p_amount else p_amount end,p_method_id,trim(p_note),auth.uid())
 returning id into v_move;
 return jsonb_build_object('id',v_move,'expected_cash',public.forma_cash_expected(p_shift_id));
end $$;

-- Cierra quien abrió (o administración, con motivo). Toda diferencia exige motivo y queda para revisión de administración.
create or replace function public.forma_cash_close(p_shift_id uuid,p_counted_cash numeric,p_notes text default null) returns jsonb
language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare v_shift public.forma_cash_shifts; v_expected numeric; v_diff numeric; v_note text:=nullif(trim(coalesce(p_notes,'')),'');
 v_admin boolean:=public.forma_current_role()='admin'; v_status text;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para cerrar caja' using errcode='42501'; end if;
 if p_counted_cash is null or p_counted_cash<0 or p_counted_cash>1000000000 or p_counted_cash<>round(p_counted_cash,2) then raise exception 'Efectivo contado inválido'; end if;
 select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
 if not found or v_shift.closed_at is not null then raise exception 'La caja ya está cerrada'; end if;
 if v_shift.opened_by<>auth.uid() then
  if not v_admin then raise exception 'CAJA_AJENA: solo quien abrió la caja la cierra' using errcode='42501'; end if;
  if length(coalesce(v_note,''))<5 then raise exception 'MOTIVO_REQUERIDO: indicá por qué administración cierra una caja ajena' using errcode='22023'; end if;
 end if;
 if exists(select 1 from public.forma_cash_transfers where status='pendiente' and p_shift_id in (from_shift_id,to_shift_id)) then
  raise exception 'TRASPASO_PENDIENTE: aceptá, rechazá o anulá los traspasos pendientes antes de cerrar' using errcode='23514'; end if;
 v_expected:=public.forma_cash_expected(p_shift_id); v_diff:=p_counted_cash-v_expected;
 if v_diff<>0 and length(coalesce(v_note,''))<5 then
  raise exception 'DIFERENCIA_SIN_MOTIVO: hay una diferencia de %; explicá el motivo para cerrar',v_diff using errcode='22023'; end if;
 v_status:=case when v_diff=0 then 'sin_diferencia' else 'pendiente_revision' end;
 update public.forma_cash_shifts set closed_at=now(),closed_by=auth.uid(),expected_cash=v_expected,counted_cash=p_counted_cash,
  difference=v_diff,notes=v_note,difference_status=v_status,difference_reason=case when v_diff<>0 then v_note end,
  forced_reason=case when v_shift.opened_by<>auth.uid() then v_note end where id=p_shift_id;
 return jsonb_build_object('expected_cash',v_expected,'counted_cash',p_counted_cash,'difference',v_diff,'difference_status',v_status);
end $$;

create or replace function public.forma_cash_review(p_shift_id uuid,p_note text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_shift public.forma_cash_shifts%rowtype;
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración revisa cierres' using errcode='42501'; end if;
 if length(trim(coalesce(p_note,'')))<3 then raise exception 'Indicá la conclusión de la revisión' using errcode='22023'; end if;
 select * into v_shift from public.forma_cash_shifts where id=p_shift_id for update;
 if not found or v_shift.closed_at is null then raise exception 'La caja no está cerrada' using errcode='22023'; end if;
 if v_shift.difference_status is distinct from 'pendiente_revision' then raise exception 'Este cierre no tiene una diferencia pendiente' using errcode='23514'; end if;
 update public.forma_cash_shifts set difference_status='revisada',reviewed_by=auth.uid(),reviewed_at=now(),review_note=trim(p_note) where id=p_shift_id;
 return jsonb_build_object('id',p_shift_id,'difference_status','revisada');
end $$;
revoke all on function public.forma_cash_review(uuid,text) from public,anon;
grant execute on function public.forma_cash_review(uuid,text) to authenticated;

-- ---------- Traspasos ----------
create or replace function public.forma_cash_transfer_create(p_to_shift_id uuid,p_amount numeric,p_note text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare v_from public.forma_cash_shifts%rowtype; v_to public.forma_cash_shifts%rowtype; v_id uuid; v_pending numeric;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos de caja' using errcode='42501'; end if;
 if p_amount is null or p_amount<=0 or p_amount<>round(p_amount,2) then raise exception 'Importe inválido' using errcode='22023'; end if;
 select * into v_from from public.forma_cash_shifts where opened_by=auth.uid() and closed_at is null for update;
 if not found then raise exception 'CAJA_NO_ABIERTA: abrí tu caja para traspasar' using errcode='23514'; end if;
 select * into v_to from public.forma_cash_shifts where id=p_to_shift_id;
 if not found or v_to.closed_at is not null then raise exception 'La caja de destino no está abierta' using errcode='23514'; end if;
 if v_to.id=v_from.id then raise exception 'Elegí la caja de otra persona' using errcode='22023'; end if;
 select coalesce(sum(amount),0) into v_pending from public.forma_cash_transfers where from_shift_id=v_from.id and status='pendiente';
 if p_amount+v_pending>public.forma_cash_expected(v_from.id) then
  raise exception 'TRASPASO_EXCEDE_EFECTIVO: tu efectivo esperado no alcanza para ese traspaso' using errcode='23514'; end if;
 insert into public.forma_cash_transfers(from_shift_id,to_shift_id,amount,note,created_by)
 values(v_from.id,v_to.id,p_amount,nullif(left(trim(coalesce(p_note,'')),300),''),auth.uid()) returning id into v_id;
 return jsonb_build_object('id',v_id,'status','pendiente');
end $$;
revoke all on function public.forma_cash_transfer_create(uuid,numeric,text) from public,anon;
grant execute on function public.forma_cash_transfer_create(uuid,numeric,text) to authenticated;

-- aceptar / rechazar: quien recibe. anular: quien lo creó o administración. Al aceptar se crean juntos la salida y la entrada.
create or replace function public.forma_cash_transfer_resolve(p_transfer_id uuid,p_action text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare t public.forma_cash_transfers%rowtype; v_from public.forma_cash_shifts%rowtype; v_to public.forma_cash_shifts%rowtype; v_cash uuid:=public.forma_cash_cash_method();
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos de caja' using errcode='42501'; end if;
 if p_action not in ('aceptar','rechazar','anular') then raise exception 'Acción inválida' using errcode='22023'; end if;
 select * into t from public.forma_cash_transfers where id=p_transfer_id for update;
 if not found then raise exception 'Traspaso inexistente' using errcode='22023'; end if;
 if t.status<>'pendiente' then return jsonb_build_object('id',t.id,'status',t.status,'already',true); end if;
 select * into v_from from public.forma_cash_shifts where id=t.from_shift_id for update;
 select * into v_to from public.forma_cash_shifts where id=t.to_shift_id for update;
 if p_action in ('aceptar','rechazar') and v_to.opened_by<>auth.uid() then
  raise exception 'Solo quien recibe confirma el traspaso' using errcode='42501'; end if;
 if p_action='anular' and t.created_by<>auth.uid() and public.forma_current_role()<>'admin' then
  raise exception 'Solo quien lo envió o administración lo anula' using errcode='42501'; end if;
 if p_action='aceptar' then
  if v_from.closed_at is not null or v_to.closed_at is not null then raise exception 'Una de las cajas ya está cerrada' using errcode='23514'; end if;
  if t.amount>public.forma_cash_expected(v_from.id) then raise exception 'TRASPASO_EXCEDE_EFECTIVO' using errcode='23514'; end if;
  insert into public.forma_cash_movements(shift_id,kind,amount,payment_method_id,note,created_by,transfer_id)
  values(v_from.id,'transfer_out',-t.amount,v_cash,coalesce(t.note,'Traspaso entregado'),auth.uid(),t.id),
        (v_to.id,'transfer_in',t.amount,v_cash,coalesce(t.note,'Traspaso recibido'),auth.uid(),t.id);
 end if;
 update public.forma_cash_transfers set status=case p_action when 'aceptar' then 'aceptado' when 'rechazar' then 'rechazado' else 'anulado' end,
  resolved_by=auth.uid(),resolved_at=now() where id=t.id returning * into t;
 return jsonb_build_object('id',t.id,'status',t.status,'already',false);
end $$;
revoke all on function public.forma_cash_transfer_resolve(uuid,text) from public,anon;
grant execute on function public.forma_cash_transfer_resolve(uuid,text) to authenticated;

-- ---------- Reintegro de una anulación ----------
create or replace function public.forma_cash_refund(p_order_id uuid,p_amount numeric,p_method_id uuid,p_reason text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare c public.forma_order_cancellations%rowtype; v_shift public.forma_cash_shifts%rowtype; v_move uuid; v_new numeric;
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración registra reintegros' using errcode='42501'; end if;
 if p_amount is null or p_amount<=0 or p_amount<>round(p_amount,2) then raise exception 'Importe inválido' using errcode='22023'; end if;
 if length(trim(coalesce(p_reason,'')))<5 then raise exception 'MOTIVO_REQUERIDO' using errcode='22023'; end if;
 if not exists(select 1 from public.payment_methods where id=p_method_id and active) then raise exception 'Medio de pago inválido' using errcode='22023'; end if;
 select * into c from public.forma_order_cancellations where order_id=p_order_id for update;
 if not found then raise exception 'REINTEGRO_SIN_ANULACION: solo se reintegra un pedido anulado' using errcode='23514'; end if;
 if c.refunded_amount+p_amount>c.paid_amount then raise exception 'REINTEGRO_EXCEDIDO: no se reintegra más de lo cobrado (%)',c.paid_amount-c.refunded_amount using errcode='23514'; end if;
 select * into v_shift from public.forma_cash_shifts where opened_by=auth.uid() and closed_at is null for update;
 if not found then raise exception 'CAJA_NO_ABIERTA: abrí tu caja para registrar el reintegro' using errcode='23514'; end if;
 insert into public.forma_cash_movements(shift_id,kind,amount,payment_method_id,note,created_by,order_id)
 values(v_shift.id,'refund',-p_amount,p_method_id,trim(p_reason),auth.uid(),p_order_id) returning id into v_move;
 v_new:=c.refunded_amount+p_amount;
 update public.forma_order_cancellations set refunded_amount=v_new,
  refund_status=case when v_new>=paid_amount then 'reintegrado' else 'reintegro_parcial' end where order_id=p_order_id;
 insert into public.forma_order_events(order_id,event_type,actor_id,new_value)
 values(p_order_id,'refund_registered',auth.uid(),jsonb_build_object('amount',p_amount,'movement',v_move,'reason',trim(p_reason)));
 return jsonb_build_object('movement_id',v_move,'refunded_amount',v_new,'refund_status',case when v_new>=c.paid_amount then 'reintegrado' else 'reintegro_parcial' end);
end $$;
revoke all on function public.forma_cash_refund(uuid,numeric,uuid,text) from public,anon;
grant execute on function public.forma_cash_refund(uuid,numeric,uuid,text) to authenticated;

-- ---------- Consultas ----------
create or replace function public.forma_cash_shift_json(p_shift_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select jsonb_build_object('id',s.id,'opened_at',s.opened_at,'opening_cash',s.opening_cash,'owner_id',s.opened_by,
  'owner_name',coalesce(p.display_name,p.email),'closed_at',s.closed_at,'expected_cash',coalesce(s.expected_cash,public.forma_cash_expected(s.id)),
  'counted_cash',s.counted_cash,'difference',s.difference,'difference_status',s.difference_status,'difference_reason',s.difference_reason,
  'review_note',s.review_note,'forced_reason',s.forced_reason,
  'methods',(select coalesce(jsonb_agg(jsonb_build_object('code',pm.code,'name',pm.name,'id',pm.id,
     'payments',coalesce((select sum(m.amount) from public.forma_cash_movements m where m.shift_id=s.id and m.kind='payment' and m.payment_method_id=pm.id),0),
     'total',coalesce((select sum(m.amount) from public.forma_cash_movements m where m.shift_id=s.id and m.payment_method_id=pm.id),0)) order by pm.sort_order),'[]'::jsonb)
   from public.payment_methods pm where pm.active))
 from public.forma_cash_shifts s left join public.profiles p on p.id=s.opened_by where s.id=p_shift_id
$$;
revoke all on function public.forma_cash_shift_json(uuid) from public,anon,authenticated;

-- Mi caja: turno propio, movimientos, traspasos pendientes y cajas abiertas de compañeros (para traspasar).
create or replace function public.forma_cash_my_shift() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare v_id uuid;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para consultar caja' using errcode='42501'; end if;
 select id into v_id from public.forma_cash_shifts where opened_by=auth.uid() and closed_at is null;
 return jsonb_build_object(
  'shift',case when v_id is null then null else public.forma_cash_shift_json(v_id) end,
  'is_admin',public.forma_current_role()='admin',
  'movements',(select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc),'[]'::jsonb) from
    (select m.id,m.kind,m.amount,m.note,m.created_at,pm.code method_code,pm.name method_name,o.order_number,coalesce(u.display_name,u.email) author
     from public.forma_cash_movements m left join public.payment_methods pm on pm.id=m.payment_method_id
     left join public.orders o on o.id=m.order_id left join public.profiles u on u.id=m.created_by
     where m.shift_id=v_id order by m.created_at desc limit 150) t),
  'transfers',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'amount',t.amount,'note',t.note,'created_at',t.created_at,
     'direction',case when t.from_shift_id=v_id then 'sale' else 'entra' end,
     'other',coalesce(case when t.from_shift_id=v_id then pt.display_name else pf.display_name end,'')) order by t.created_at),'[]'::jsonb)
    from public.forma_cash_transfers t join public.forma_cash_shifts sf on sf.id=t.from_shift_id join public.forma_cash_shifts st on st.id=t.to_shift_id
    left join public.profiles pf on pf.id=sf.opened_by left join public.profiles pt on pt.id=st.opened_by
    where t.status='pendiente' and v_id in (t.from_shift_id,t.to_shift_id)),
  'others',(select coalesce(jsonb_agg(jsonb_build_object('shift_id',s.id,'name',coalesce(p.display_name,p.email))),'[]'::jsonb)
    from public.forma_cash_shifts s join public.profiles p on p.id=s.opened_by where s.closed_at is null and s.opened_by<>auth.uid()),
  'history',(select coalesce(jsonb_agg(public.forma_cash_shift_json(h.id) order by h.closed_at desc),'[]'::jsonb) from
    (select id,closed_at from public.forma_cash_shifts where opened_by=auth.uid() and closed_at is not null order by closed_at desc limit 10) h));
end $$;
revoke all on function public.forma_cash_my_shift() from public,anon;
grant execute on function public.forma_cash_my_shift() to authenticated;

-- Compatibilidad: la consulta anterior devuelve la caja propia (ya no «la única caja»).
create or replace function public.forma_cash_snapshot() returns jsonb
language plpgsql security definer set search_path to 'public','pg_temp' as $$
declare v_id uuid; v_s jsonb;
begin
 if auth.uid() is null or not public.forma_can_operate_cash() then raise exception 'Sin permisos para consultar caja' using errcode='42501'; end if;
 select id into v_id from public.forma_cash_shifts where opened_by=auth.uid() and closed_at is null;
 v_s:=case when v_id is null then null else public.forma_cash_shift_json(v_id) end;
 return jsonb_build_object('shift',v_s,'methods',coalesce(v_s->'methods','[]'::jsonb),
  'movements',(select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc),'[]'::jsonb) from
   (select m.id,m.kind,m.amount,m.note,m.created_at,pm.name method_name,m.order_id,o.order_number from public.forma_cash_movements m
    left join public.payment_methods pm on pm.id=m.payment_method_id left join public.orders o on o.id=m.order_id
    where m.shift_id=v_id order by m.created_at desc limit 80) t),
  'history','[]'::jsonb,
  'unlinked',(select jsonb_build_object('count',count(*),'total',coalesce(sum(p.amount),0)) from public.payments p
   where p.paid_at>=now()-interval '30 days' and not exists(select 1 from public.forma_cash_movements m where m.payment_id=p.id)
   and not exists(select 1 from public.profiles r where r.id=p.created_by and r.role='representative')),
  'representative_pending',(select jsonb_build_object('count',count(*),'total',coalesce(sum(p.amount),0))
   from public.payments p join public.payment_methods pm on pm.id=p.payment_method_id
   where pm.code='cash' and p.paid_at>=now()-interval '30 days' and exists(select 1 from public.profiles r where r.id=p.created_by and r.role='representative')));
end $$;

-- Control general (administración).
create or replace function public.forma_cash_admin_board() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 return jsonb_build_object(
  'open',(select coalesce(jsonb_agg(public.forma_cash_shift_json(id) order by opened_at),'[]'::jsonb) from public.forma_cash_shifts where closed_at is null),
  'to_review',(select coalesce(jsonb_agg(public.forma_cash_shift_json(id) order by closed_at desc),'[]'::jsonb) from public.forma_cash_shifts where difference_status='pendiente_revision'),
  'transfers',(select coalesce(jsonb_agg(jsonb_build_object('id',t.id,'amount',t.amount,'created_at',t.created_at,'from',pf.display_name,'to',pt.display_name)),'[]'::jsonb)
    from public.forma_cash_transfers t join public.forma_cash_shifts sf on sf.id=t.from_shift_id join public.forma_cash_shifts st on st.id=t.to_shift_id
    left join public.profiles pf on pf.id=sf.opened_by left join public.profiles pt on pt.id=st.opened_by where t.status='pendiente'),
  'refunds',(select coalesce(jsonb_agg(jsonb_build_object('order_id',c.order_id,'order_number',o.order_number,'paid_amount',c.paid_amount,
     'refunded_amount',c.refunded_amount,'reason',c.reason,'cancelled_at',c.cancelled_at) order by c.cancelled_at desc),'[]'::jsonb)
    from public.forma_order_cancellations c join public.orders o on o.id=c.order_id where c.refund_status in ('reintegro_pendiente','reintegro_parcial')),
  'unlinked',(select jsonb_build_object('count',count(*),'total',coalesce(sum(p.amount),0)) from public.payments p
   where p.paid_at>=now()-interval '30 days' and p.shift_id is null and not exists(select 1 from public.forma_cash_movements m where m.payment_id=p.id)
   and not exists(select 1 from public.profiles r where r.id=p.created_by and r.role='representative')));
end $$;
revoke all on function public.forma_cash_admin_board() from public,anon;
grant execute on function public.forma_cash_admin_board() to authenticated;

-- Informe por turno y por empleado (administración).
create or replace function public.forma_cash_report(p_from date,p_to date) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or public.forma_current_role() is distinct from 'admin' then raise exception 'Solo administración' using errcode='42501'; end if;
 if p_from is null or p_to is null or p_to<p_from or p_to-p_from>366 then raise exception 'Período inválido' using errcode='22023'; end if;
 return (with s as (
   select sh.id,sh.opened_by,coalesce(p.display_name,p.email) owner_name,sh.opened_at,sh.closed_at,sh.opening_cash,sh.counted_cash,sh.difference,sh.difference_status,
    coalesce(sh.expected_cash,public.forma_cash_expected(sh.id)) expected_cash,
    coalesce(sum(m.amount) filter(where m.kind='payment' and pm.code='cash'),0) cash_payments,
    coalesce(sum(m.amount) filter(where m.kind='payment' and pm.code<>'cash'),0) other_payments,
    coalesce(sum(m.amount) filter(where m.kind='expense'),0) expenses,
    coalesce(sum(m.amount) filter(where m.kind='withdrawal'),0) withdrawals,
    coalesce(sum(m.amount) filter(where m.kind='refund'),0) refunds,
    coalesce(sum(m.amount) filter(where m.kind='transfer_in'),0) transfers_in,
    coalesce(sum(m.amount) filter(where m.kind='transfer_out'),0) transfers_out,
    coalesce(sum(m.amount) filter(where m.kind='adjustment'),0) adjustments
   from public.forma_cash_shifts sh left join public.profiles p on p.id=sh.opened_by
   left join public.forma_cash_movements m on m.shift_id=sh.id left join public.payment_methods pm on pm.id=m.payment_method_id
   where sh.opened_at>=p_from and sh.opened_at<p_to+1
   group by sh.id,p.display_name,p.email)
  select jsonb_build_object('from',p_from,'to',p_to,
   'shifts',coalesce((select jsonb_agg(to_jsonb(s) order by s.opened_at) from s),'[]'::jsonb),
   'employees',coalesce((select jsonb_agg(jsonb_build_object('user_id',opened_by,'name',owner_name,'shifts',n,'cash_payments',cp,'other_payments',op,
      'expenses',ex,'withdrawals',wd,'difference',df)) from (select opened_by,owner_name,count(*) n,sum(cash_payments) cp,sum(other_payments) op,
      sum(expenses) ex,sum(withdrawals) wd,sum(coalesce(difference,0)) df from s group by opened_by,owner_name) e),'[]'::jsonb)));
end $$;
revoke all on function public.forma_cash_report(date,date) from public,anon;
grant execute on function public.forma_cash_report(date,date) to authenticated;
