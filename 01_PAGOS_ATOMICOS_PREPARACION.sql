-- SISTEMA FORMA | Sprint 01 | MIGRACION PREPARADA - NO APLICAR A PRODUCCION TODAVIA
-- Requiere desplegar simultáneamente el frontend actualizado, validar vendedor/admin,
-- y cerrar escrituras directas de pagos + campos financieros de pedidos.
-- Un respaldo interno ya existe, pero NO sustituye backup externo.

CREATE TABLE IF NOT EXISTS public.forma_payment_requests (
  request_id uuid PRIMARY KEY,
  order_id uuid NOT NULL REFERENCES public.orders(id),
  payment_method_id uuid NOT NULL REFERENCES public.payment_methods(id),
  amount numeric(14,2) NOT NULL CHECK (amount > 0),
  payment_id uuid REFERENCES public.payments(id),
  created_by uuid NOT NULL REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.forma_payment_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.forma_payment_requests FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.forma_register_payment(
  p_order_id uuid,
  p_method_id uuid,
  p_amount numeric,
  p_request_id uuid
) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $$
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
REVOKE ALL ON FUNCTION public.forma_register_payment(uuid,uuid,numeric,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.forma_register_payment(uuid,uuid,numeric,uuid) TO authenticated;

-- ANTES DE ACTIVAR: cerrar la política 'Admin manage payments' para escritura directa
-- y bloquear UPDATE de orders.paid_amount/balance_due por clientes autenticados.
-- Si se aplica la migración aislada sin esos cierres, NO se considera blindaje completo.
