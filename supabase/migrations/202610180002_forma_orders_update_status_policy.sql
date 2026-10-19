-- SISTEMA FORMA / staging: permitir cambios de estado sin abrir otros campos.
-- Evita el falso exito de PATCH sin filas afectadas por RLS.
revoke update on table public.orders from authenticated;
grant update(status) on table public.orders to authenticated;

drop policy if exists forma_orders_update_status on public.orders;
create policy forma_orders_update_status
on public.orders
for update to authenticated
using (
  public.forma_current_role() in ('admin','seller','cashier','production')
)
with check (
  public.forma_current_role() in ('admin','seller','cashier','production')
  and (
    status not in ('en_produccion','listo','enviado','entregado')
    or coalesce(paid_amount,0) >=
      case when coalesce(total,0) > 50000 then coalesce(total,0)*0.5 else coalesce(total,0) end
  )
);