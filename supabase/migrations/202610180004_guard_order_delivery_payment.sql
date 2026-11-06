-- SISTEMA FORMA / staging: validacion obligatoria de pagos al cambiar estado.
-- Se aplica en PostgreSQL, no solo en la interfaz, para proteger cualquier cliente API.
create or replace function public.forma_guard_order_status_payments()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_total numeric := coalesce(new.total, 0);
  v_paid numeric := coalesce(new.paid_amount, 0);
  v_due numeric := coalesce(new.balance_due, greatest(coalesce(new.total,0)-coalesce(new.paid_amount,0),0));
  v_required numeric;
begin
  v_required := case when v_total > 50000 then v_total * 0.5 else v_total end;
  if new.status in ('en_produccion','listo','enviado','entregado')
     and v_paid + 0.001 < v_required then
    raise exception 'PAGO_MINIMO_INSUFICIENTE: se requiere % para producir; abonado %',
      v_required, v_paid using errcode = '23514';
  end if;
  if new.status = 'entregado'
     and (v_due > 0.001 or v_paid + 0.001 < v_total) then
    raise exception 'ENTREGA_BLOQUEADA: se debe cancelar el saldo pendiente antes de entregar'
      using errcode = '23514';
  end if;
  return new;
end;
$$;

drop trigger if exists forma_guard_order_status_payments on public.orders;
create trigger forma_guard_order_status_payments
before insert or update of status on public.orders
for each row execute function public.forma_guard_order_status_payments();
