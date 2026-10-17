# SISTEMA FORMA — Sprint 01 (preparación técnica, NO publicado)

## Alcance desarrollado

- Se reemplazó el registro de pagos del detalle de pedidos por una única llamada RPC `forma_register_payment`.
- La función SQL preparada registra el pago y recalcula el saldo dentro de una sola transacción.
- El servidor valida el rol activo (`admin`/`seller`), método de pago, monto, pedido no cancelado y sobrepagos.
- Clave idempotente UUID para reintentos de cobro; evita pagos duplicados al repetir una solicitud con la misma clave.
- Se deshabilita el botón mientras se procesa la solicitud.
- Se mantiene un identificador de reintento en almacenamiento local hasta recibir confirmación.

## Configuración obligatoria del entorno

Esta copia de desarrollo **no contiene URL ni clave de producción**. Antes de abrirla, configurar `config.js` con la URL y clave pública de un **proyecto Supabase de pruebas**. En Netlify de pruebas, configurar `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` y `SUPABASE_SECRET_KEY` para ese mismo proyecto. No subir claves privadas al código.

## Estado: pendiente de integración y pruebas

**No aplicar la SQL ni publicar el frontend todavía.** El flujo de creación de pedidos sigue utilizando operaciones separadas y no es idempotente. La política de pagos existente permite escrituras directas de administradores y las políticas de pedidos permiten actualizar campos monetarios: hay que cerrarlas antes de declarar el blindaje completo. Es imprescindible validar funciones con usuarios admin y seller en un entorno de pruebas separado. El portal cliente sigue siendo preview.

## Pruebas requeridas

1. Admin: crear pedido de prueba y cobrar importe parcial. Verificar que `paid_amount = SUM(payments.amount)` y saldo correcto.
2. Seller: registrar cobro autorizado por RPC sin permiso directo para insertar en `payments`.
3. Dos cobros concurrentes que excedan el saldo: exactamente uno debe aprobarse.
4. Reenviar misma clave de solicitud: un único pago; respuesta `replayed=true`.
5. Reenviar misma clave con otro importe: rechazo.
6. Pedido cancelado: rechazo.
7. Pago superior al saldo: rechazo.
8. Usuario inactivo/no autenticado: rechazo.
9. Error de red tras aceptación del servidor: reintento sin duplicación.
10. Intento de escritura directa en `payments` o modificación de `orders.paid_amount` desde navegador: rechazo una vez cerrado el blindaje.

## Siguientes desarrollos prioritarios

- Alta atómica de pedido, cliente, renglones y anticipo, con clave de idempotencia.
- Guardas SQL de transición de estado: no producir sin cumplir la política de pago.
- Auditoría de pagos, estados y precios, sin eliminación irreversible.
- Separación de entornos Supabase (prueba/producción) y conexión de código a GitHub privado.
- Roles de representante, producción, delivery y caja, una vez seguro el núcleo de pedidos.

## Seguridad

No incluir claves privadas, contraseñas, datos reales de clientes ni archivos `.env` en repositorios. La clave pública de Supabase en el frontend no es una clave de servicio. Revisar las variables de entorno de Netlify al desplegar.
