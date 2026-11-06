-- SISTEMA FORMA | Sprint 1 | Consolidación del módulo de pagos.
-- Registra en el historial de migraciones los objetos que ya existen en FORMA PRUEBAS
-- y que solo estaban en 01_PAGOS_ATOMICOS_PREPARACION.sql.
-- Definiciones verificadas contra el respaldo del 04/11/2026 (pg_dump 17.11):
-- tabla, restricciones, RLS, permisos y cuerpo de la función son idénticos al estado real.
-- Es idempotente: en una base donde los objetos existen no cambia el comportamiento.

create table if not exists public.forma_payment_requests (
  request_id uuid primary key,
  order_id uuid not null references public.orders(id),
  payment_method_id uuid not null references public.payment_methods(id),
  amount numeric(14,2) not null check (amount > 0),
  payment_id uuid references public.payments(id),
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
alter table public.forma_payment_requests enable row level security;
-- Sin políticas a propósito: solo se accede mediante forma_register_payment (SECURITY DEFINER).
revoke all on public.forma_payment_requests from public, anon, authenticated;
grant all on public.forma_payment_requests to service_role;

create or replace function public.forma_register_payment(
  p_order_id uuid,
  p_method_id uuid,
  p_amount numeric,
  p_request_id uuid
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
DECLARE
  v_uid uuid := auth.uid();
  v_role text;
  v_existing public.forma_payment_requests%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_payment_id uuid;
  v_paid numeric(14,2);
  v_amount numeric(14,2);
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Sesión requerida' USING ERRCODE='28000'; END IF;
  SELECT role INTO v_role FROM public.profiles WHERE id=v_uid AND active=true;
  IF v_role NOT IN ('admin','seller') OR v_role IS NULL THEN
    RAISE EXCEPTION 'Sin permiso para cobrar' USING ERRCODE='42501';
  END IF;
  IF p_order_id IS NULL OR p_method_id IS NULL OR p_request_id IS NULL
     OR p_amount IS NULL OR p_amount <= 0 OR p_amount <> round(p_amount,2) THEN
    RAISE EXCEPTION 'Datos de pago inválidos' USING ERRCODE='22023';
  END IF;
  v_amount := p_amount;
  IF NOT EXISTS (SELECT 1 FROM public.payment_methods WHERE id=p_method_id AND active=true) THEN
    RAISE EXCEPTION 'Medio de pago no disponible' USING ERRCODE='22023';
  END IF;

  -- La clave única serializa reintentos simultáneos y conserva exactamente un resultado.
  INSERT INTO public.forma_payment_requests(request_id,order_id,payment_method_id,amount,created_by)
  VALUES(p_request_id,p_order_id,p_method_id,v_amount,v_uid)
  ON CONFLICT (request_id) DO NOTHING;
  SELECT * INTO v_existing FROM public.forma_payment_requests WHERE request_id=p_request_id FOR UPDATE;
  IF v_existing.created_by IS DISTINCT FROM v_uid
     OR v_existing.order_id IS DISTINCT FROM p_order_id
     OR v_existing.payment_method_id IS DISTINCT FROM p_method_id
     OR v_existing.amount IS DISTINCT FROM v_amount THEN
    RAISE EXCEPTION 'Clave de reintento reutilizada con datos diferentes' USING ERRCODE='22023';
  END IF;
  IF v_existing.payment_id IS NOT NULL THEN
    SELECT * INTO v_order FROM public.orders WHERE id=p_order_id;
    RETURN jsonb_build_object('payment_id',v_existing.payment_id,'order_id',p_order_id,
      'paid_amount',v_order.paid_amount,'balance_due',v_order.balance_due,'replayed',true);
  END IF;

  SELECT * INTO v_order FROM public.orders WHERE id=p_order_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Pedido inexistente' USING ERRCODE='22023'; END IF;
  IF v_order.status = 'cancelado' THEN RAISE EXCEPTION 'No se puede cobrar un pedido cancelado' USING ERRCODE='22023'; END IF;

  -- El libro de pagos es la fuente contable, no el saldo enviado desde el navegador.
  SELECT COALESCE(sum(amount),0) INTO v_paid FROM public.payments WHERE order_id=p_order_id;
  IF v_paid + v_amount > v_order.total THEN
    RAISE EXCEPTION 'El pago supera el saldo del pedido' USING ERRCODE='22023';
  END IF;

  INSERT INTO public.payments(order_id,payment_method_id,amount,created_by)
  VALUES(p_order_id,p_method_id,v_amount,v_uid) RETURNING id INTO v_payment_id;
  UPDATE public.orders SET paid_amount=v_paid+v_amount,
    balance_due=GREATEST(0,total-v_paid-v_amount) WHERE id=p_order_id;
  UPDATE public.forma_payment_requests SET payment_id=v_payment_id WHERE request_id=p_request_id;

  RETURN jsonb_build_object('payment_id',v_payment_id,'order_id',p_order_id,
    'paid_amount',v_paid+v_amount,'balance_due',v_order.total-v_paid-v_amount,'replayed',false);
END;
$$;
revoke all on function public.forma_register_payment(uuid,uuid,numeric,uuid) from public, anon;
grant execute on function public.forma_register_payment(uuid,uuid,numeric,uuid) to authenticated, service_role;
