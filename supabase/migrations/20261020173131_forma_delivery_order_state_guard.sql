-- Impide saltarse reparto mediante actualizaciones directas de pedidos.
CREATE OR REPLACE FUNCTION public.forma_guard_delivery_order_status()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
 IF NEW.delivery_type='delivery' AND NEW.status IN ('enviado','entregado') THEN
  IF NOT EXISTS (
   SELECT 1 FROM public.forma_delivery_jobs d
   WHERE d.order_id=NEW.id
     AND d.status=CASE WHEN NEW.status='enviado' THEN 'in_transit' ELSE 'delivered' END
  ) THEN
   RAISE EXCEPTION 'DELIVERY_REQUIERE_REPARTO: registrá la salida y la entrega desde Entregas y delivery'
     USING ERRCODE='23514';
  END IF;
 END IF;
 RETURN NEW;
END $function$;
REVOKE ALL ON FUNCTION public.forma_guard_delivery_order_status() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER forma_guard_delivery_order_status
BEFORE INSERT OR UPDATE OF status,delivery_type ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.forma_guard_delivery_order_status();
