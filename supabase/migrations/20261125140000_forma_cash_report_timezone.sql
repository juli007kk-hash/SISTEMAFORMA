-- SISTEMA FORMA | Informe de cajas por día de La Rioja (como forma_admin_reports), no por el día UTC del servidor.
-- Antes, una caja abierta después de las 21:00 de La Rioja figuraba en el día siguiente. Solo cambia el filtro de fechas.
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
   where sh.opened_at>=(p_from::timestamp at time zone 'America/Argentina/La_Rioja') and sh.opened_at<((p_to+1)::timestamp at time zone 'America/Argentina/La_Rioja')
   group by sh.id,p.display_name,p.email)
  select jsonb_build_object('from',p_from,'to',p_to,
   'shifts',coalesce((select jsonb_agg(to_jsonb(s) order by s.opened_at) from s),'[]'::jsonb),
   'employees',coalesce((select jsonb_agg(jsonb_build_object('user_id',opened_by,'name',owner_name,'shifts',n,'cash_payments',cp,'other_payments',op,
      'expenses',ex,'withdrawals',wd,'difference',df)) from (select opened_by,owner_name,count(*) n,sum(cash_payments) cp,sum(other_payments) op,
      sum(expenses) ex,sum(withdrawals) wd,sum(coalesce(difference,0)) df from s group by opened_by,owner_name) e),'[]'::jsonb)));
end $$;
revoke all on function public.forma_cash_report(date,date) from public,anon;
grant execute on function public.forma_cash_report(date,date) to authenticated;
