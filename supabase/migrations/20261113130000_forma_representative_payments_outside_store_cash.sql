-- Los cobros que registra una preventista (anticipo al crear el pedido) NO entran al turno de caja del local:
-- ese dinero queda en poder de la preventista hasta su rendición, y sumarlo al cajón generaba diferencias falsas al cerrar.
-- La caja los informa aparte como "en poder de preventistas" (últimos 30 días). No cambia montos, pedidos, saldos ni comisiones,
-- ni permite a la preventista cobrar después: solo evita mezclar ese efectivo con el del local.
-- Requiere 20261113120000 (forma_can_operate_cash).
create or replace function public.forma_cash_payment_trigger()
returns trigger language plpgsql security definer set search_path=public,pg_temp as $$
declare v_shift uuid; v_user uuid;
begin
 if exists(select 1 from public.profiles p where p.id=coalesce(new.created_by,auth.uid()) and p.role='representative') then
  return new;
 end if;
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
revoke execute on function public.forma_cash_payment_trigger() from public, anon, authenticated;

-- Igual a la versión de 20261113120000, salvo "unlinked" (excluye cobros de preventistas) y el nuevo "representative_pending".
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
 (select 1 from public.forma_cash_movements m where m.payment_id=p.id)
 and not exists(select 1 from public.profiles r where r.id=p.created_by and r.role='representative')),
 'representative_pending',(select jsonb_build_object('count',count(*),'total',coalesce(sum(p.amount),0))
 from public.payments p join public.payment_methods pm on pm.id=p.payment_method_id
 where pm.code='cash' and p.paid_at>=now()-interval '30 days'
 and exists(select 1 from public.profiles r where r.id=p.created_by and r.role='representative'))
 ) into v_result;
 return v_result;
end $function$
;
