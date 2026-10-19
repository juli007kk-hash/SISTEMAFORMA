-- FORMA staging: Caja con turnos, movimientos, cierre y cobros automáticos.
create unique index if not exists forma_one_open_cash_shift_per_branch
on public.forma_cash_shifts(branch_id) where closed_at is null;
create unique index if not exists forma_cash_payment_once
on public.forma_cash_movements(payment_id) where payment_id is not null;

create or replace function public.forma_cash_open(p_opening_cash numeric)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_branch uuid; v_shift public.forma_cash_shifts;
begin
 if public.forma_current_role() not in ('admin','cashier') then raise exception 'Sin permisos para abrir caja'; end if;
 if p_opening_cash is null or p_opening_cash<0 or p_opening_cash>1000000000 then raise exception 'Importe inicial inválido'; end if;
 select id into v_branch from public.forma_branches where active order by created_at limit 1;
 if v_branch is null then raise exception 'No hay sucursal activa'; end if;
 if exists(select 1 from public.forma_cash_shifts where branch_id=v_branch and closed_at is null) then raise exception 'Ya hay una caja abierta'; end if;
 insert into public.forma_cash_shifts(branch_id,opened_by,opening_cash)
 values(v_branch,auth.uid(),p_opening_cash) returning * into v_shift;
 return jsonb_build_object('id',v_shift.id,'opening_cash',v_shift.opening_cash);
exception when unique_violation then raise exception 'Ya hay una caja abierta';
end $$;

create or replace function public.forma_cash_manual(p_shift_id uuid,p_kind text,p_amount numeric,p_method_id uuid,p_note text)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_shift public.forma_cash_shifts; v_move uuid; v_code text;
begin
 if public.forma_current_role() not in ('admin','cashier') then raise exception 'Sin permisos para registrar movimientos'; end if;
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
end $$;

create or replace function public.forma_cash_close(p_shift_id uuid,p_counted_cash numeric,p_notes text default null)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_shift public.forma_cash_shifts; v_expected numeric;
begin
 if public.forma_current_role() not in ('admin','cashier') then raise exception 'Sin permisos para cerrar caja'; end if;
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
end $$;

create or replace function public.forma_cash_payment_trigger()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_shift uuid; v_user uuid;
begin
 select s.id into v_shift from public.forma_cash_shifts s
 join public.forma_branches b on b.id=s.branch_id
 where s.closed_at is null and b.active order by s.opened_at desc limit 1 for update of s;
 if v_shift is null then return new; end if;
 select coalesce(new.created_by,auth.uid(),s.opened_by) into v_user from public.forma_cash_shifts s where s.id=v_shift;
 insert into public.forma_cash_movements(shift_id,payment_id,kind,amount,payment_method_id,note,created_by)
 values(v_shift,new.id,'payment',new.amount,new.payment_method_id,'Cobro de pedido',v_user)
 on conflict (payment_id) where payment_id is not null do nothing;
 return new;
end $$;
drop trigger if exists forma_cash_payment_auto on public.payments;
create trigger forma_cash_payment_auto after insert on public.payments
for each row execute function public.forma_cash_payment_trigger();

create or replace function public.forma_cash_snapshot()
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare v_shift public.forma_cash_shifts; v_result jsonb;
begin
 if public.forma_current_role() not in ('admin','cashier') then raise exception 'Sin permisos para consultar caja'; end if;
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
end $$;
revoke all on function public.forma_cash_open(numeric) from public,anon;
revoke all on function public.forma_cash_manual(uuid,text,numeric,uuid,text) from public,anon;
revoke all on function public.forma_cash_close(uuid,numeric,text) from public,anon;
revoke all on function public.forma_cash_snapshot() from public,anon;
grant execute on function public.forma_cash_open(numeric) to authenticated;
grant execute on function public.forma_cash_manual(uuid,text,numeric,uuid,text) to authenticated;
grant execute on function public.forma_cash_close(uuid,numeric,text) to authenticated;
grant execute on function public.forma_cash_snapshot() to authenticated;