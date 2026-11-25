-- SISTEMA FORMA | Seña del 50 % desde el límite INCLUSIVE (regla comercial confirmada el 25/11/2026):
-- pedidos menores a 50.000 → pago completo; desde 50.000 → seña mínima del 50 %. Antes, exactamente 50.000 exigía pago completo.
-- Todo el servidor (alta de pedidos, presupuestos, guardias y la política de cambio de estado) lee esta función desde 20261117130000.
-- Pedidos existentes no cambian: deposit_required ya guardado se conserva.
create or replace function public.forma_policy_deposit(p_total numeric) returns numeric
language sql stable security definer set search_path='' as $$
 select case when coalesce(p_total,0)>=public.forma_policy_full_payment_limit() then round(p_total*0.5,2) else coalesce(p_total,0) end
$$;
revoke all on function public.forma_policy_deposit(numeric) from public,anon;
grant execute on function public.forma_policy_deposit(numeric) to authenticated;
