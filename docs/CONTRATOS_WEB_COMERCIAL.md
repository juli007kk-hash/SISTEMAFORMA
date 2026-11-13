# FORMA WEB COMERCIAL — Contratos y servicios compartidos (preparación, 13/11/2026)

No se construye la tienda todavía. Este documento fija los contratos para que la web use **el mismo núcleo** (FORMA PRODUCCIÓN)
sin duplicar precios ni exponer datos internos. Base: [ARQUITECTURA_ECOSISTEMA_FORMA.md](ARQUITECTURA_ECOSISTEMA_FORMA.md).

## Requisitos previos (bloqueantes)

| Requisito | Estado |
|---|---|
| Cuentas nuevas de Auth sin acceso de personal | **Hecho localmente**: `20261113140000` (perfil nace desactivado; probado en el circuito G) |
| Registro público | Sigue **desactivado** hasta implementar cuentas de cliente |
| Reducir permisos de `anon` a lo estrictamente público | Pendiente (hoy los bloquea RLS) |
| Tarifas de delivery y reglas comerciales en el servidor | Pendiente (hoy en `cliente.js`) |

## Servicios del núcleo (funciones del servidor, `security definer`, sin acceso directo a tablas)

| Función (propuesta) | Quién | Entrada | Salida | Reglas |
|---|---|---|---|---|
| `forma_public_catalog()` | Público | — | Categorías, productos y variantes activos con columnas explícitas | Sin costos ni `metadata` interna |
| `forma_public_quote(items, delivery)` | Público | Productos, variantes, cantidades, tipo de entrega/zona | Precios por línea, subtotal, delivery, anticipo exigido | Misma lógica que `forma_create_order` (precio oficial, encuadernado, stickers, 100 %/50 %) |
| `forma_public_create_order(payload, request_id)` | Invitado o cliente | Datos de contacto, ítems cotizados, entrega | Pedido, número y enlace privado de seguimiento | Idempotente; límite por IP/email; `source_channel='web'`; PRICE_CHANGED si cambió el precio |
| `forma_public_order_status(token)` | Quien tenga el enlace | Token privado | Estado, saldo y archivos del pedido | Usa `forma_public_order_access` (hash del token, vencimiento) |
| Carga de archivos | Invitado o cliente | Archivo por URL firmada | Registro en `forma_order_files` | Storage **privado**, tamaño y tipos limitados |
| Pagos online (función Edge + webhook) | Proveedor de pagos | Notificación firmada | `forma_register_payment` del servidor | Solo un pago acreditado cuenta; un comprobante subido no es pago |
| Cuenta de cliente (opcional) | Cliente | Auth del cliente | Sus pedidos | Tabla de clientes vinculada a `customers`; nunca un perfil de personal |

## Datos y compatibilidad

- Los pedidos web usan las mismas tablas (`orders`, `order_items`, `payments`): aparecen en el sistema interno, producción y caja sin cambios.
- Los precios salen solo de `products`/`product_variants`: una sola fuente para mostrador, preventistas y web.
- Futuro: aliados (`forma_partners`), notificaciones/WhatsApp (`forma_notifications`), automatizaciones y agentes de IA sobre eventos de pedido.

## Decisiones pendientes antes de construir

Proveedor de pagos · tarifas de delivery por zona · tamaño y tipos de archivos · plazos de producción por servicio · política de
invitados y seguimiento · dominio comercial.
