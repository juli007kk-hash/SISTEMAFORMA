# Conciliación: Documento Maestro V4 (17/10/2026) frente al estado actual (04/11/2026)

El V4 es una **referencia funcional histórica**. Menciona FORMA PEDIDOS y Netlify. La infraestructura actual es FORMA PRUEBAS,
GitHub y Cloudflare Pages: esas referencias no son instrucciones.

| Clave | Significado |
|---|---|
| **P** | Implementado y probado (PostgreSQL local y/o staging, según README) |
| **I** | Implementado, pendiente de integración (falta la prueba con Supabase real o publicar) |
| **Pa** | Parcialmente desarrollado |
| **N** | No desarrollado |
| **D** | Decisión comercial pendiente |

## Perfiles (V4 §3)

| Requisito V4 | Estado | Detalle actual |
|---|---|---|
| Admin: todo, sin borrar trazabilidad ni dejar el sistema sin admin | P / I | Protege al último admin y la autodegradación (`forma_admin_update_profile`). Sin registro de auditoría general (N) |
| Vendedor: pedidos de la sucursal, cotiza, cobra por función segura, sin ver costos | P / I | Cobra con `forma_register_payment`; el costo de insumos está oculto. Abrir y cerrar turno: hoy solo admin y caja (D) |
| Representante: solo lo propio, presupuestos, ventas, cobros, rendiciones, comisiones, objetivos, QR, offline | Pa | Ver "Preventistas" |
| Producción: cola, archivos, prioridades, sin ver importes | Pa | Cola y estados P; archivos N; la regla "sin ver importes" no está garantizada en el tablero |
| Delivery: solo envíos asignados | P | Probado (49 controles de datos propios) |
| Cliente: invitado, archivos, pago, seguimiento privado | N | Portal en vista previa sin pedidos (V2) |
| Aliado: beneficio / código / QR | N | Solo la tabla `forma_partners` (V2) |

## Flujo de pedido (V4 §4)

| Requisito V4 | Estado | Detalle |
|---|---|---|
| Cliente nuevo o existente | Pa | Se carga junto con cada pedido; no hay búsqueda ni reutilización de clientes existentes |
| Cotización válida y precio oficial en el servidor | P | `forma_create_order` recalcula; PRICE_CHANGED |
| Presupuesto ≠ pedido; caducidad 72 h hábiles | Pa | Hay estado `presupuesto`; la caducidad no existe (N) |
| Pago: hasta $50.000, 100 %; por encima, 100 % o 50 % | P | En el servidor y la interfaz |
| No habilitar con comprobante no acreditado | P | Solo pagos registrados cuentan |
| Sin sobrepago, sin reintentos duplicados, sin editar el total pagado | P | 59/59 + simulación de interfaz |
| Cobros mixtos | Pa | Varios pagos con distintos medios: sí. Mercado Pago: N |
| Archivos (100 MB, Storage privado) | N | |
| Diseño: versiones y 3 cambios | N | |
| Comprobante interno no fiscal | P / I | Comprobante imprimible; facturación electrónica: N |

## Representantes (V4 §5)

| Requisito V4 | Estado | Detalle |
|---|---|---|
| Tablet o teléfono | I | Interfaz responsive; comprobación en dispositivos pendiente |
| Carrito y presupuesto offline con sincronización idempotente | Pa / P-simulado | Cola por usuario, misma clave al reintentar, revisión ante cambio de precio. Probado en simulación; falta en un dispositivo real. No se declara offline completo |
| Precio oficial bloqueado | P | PRICE_CHANGED probado |
| Descuentos solo con regla autorizada | N / D | No existen descuentos |
| Comisión por servicio, sobre cobro neto, sin delivery | Pa / D | Hoy: **una tasa por preventista sobre el subtotal**, no retroactiva. Tasas por familia (`forma_commission_rules`) sin uso |
| Efectivo cobrado: pendiente de rendir | N / D | La preventista no registra cobros posteriores; sí puede cargar un anticipo al crear el pedido |
| Liquidación semanal o quincenal | N / D | La tabla `forma_commission_settlements` existe sin flujo |
| Panel: clientes, pedidos, ventas, comisiones, objetivos, ranking, rendir, liquidar | Pa | Existen pedidos atribuidos, comisión estimada y pendientes offline. Objetivos, ranking, rendir y liquidar: N |

## Delivery, caja, stock y producción (V4 §6–7)

| Requisito V4 | Estado |
|---|---|
| Estados de entrega con responsable, dirección, receptor y bloqueo por saldo | P |
| Incidencia / reprogramado | Pa (estado `failed`; sin reprogramación) |
| Tarifas por km | D (en el sistema interno se eligen variantes de "envios") |
| Caja: apertura, fondo, movimientos, efectivo teórico y contado, diferencia | P |
| Stock con movimientos y auditoría | P (ajustes) / I (edición e historial, migración pendiente) |
| Códigos de seis dígitos por familia | Pa (24 productos sin código maestro, según V4) |
| Producción habilitada por pago, con colas | P |
| Lector de códigos de barras | N |

## Arquitectura (V4 §9)

| Propuesta V4 | Decisión actual |
|---|---|
| Netlify | **Reemplazado** por Cloudflare Pages |
| React + TypeScript + Vite | **No adoptado**: se mantiene JavaScript sin dependencias. La migración queda como propuesta futura |
| Repositorio Git con staging | Hecho: GitHub + FORMA PRUEBAS |
| Respaldo externo y restauración | P local (04/11/2026). En un proyecto Supabase: N |

## Criterios del piloto V4 (§12)

| Criterio | Estado |
|---|---|
| Venta de mostrador completa con trazabilidad | P local / pendiente con Supabase real |
| Pedido de cliente invitado con archivos y link | N (V2) |
| Pedido externo offline sincronizado una sola vez | P simulado / pendiente en dispositivo real |
| Producción no ve importes; delivery solo lo asignado | Delivery P; producción Pa |
| El vendedor cobra sin modificar historial; el representante no ve pedidos ajenos | P |
| Sin producir sin anticipo; sin cobrar por encima del saldo | P |
| Caja con diferencias; stock descontado | P |
| Respaldo restaurable; pruebas en móvil, tablet y escritorio | Restauración P local; dispositivos pendientes |

## Decisiones abiertas del V4 que siguen abiertas

Comisiones por familia · liquidación (semanal o quincenal) · tarifas de delivery · precios y costos vigentes ·
urgencias · topes de descuento · turnos reales y fondo de caja · ficha de dirección y horario · 3 administradores con 2FA.
Se suman las decisiones del roadmap: cobro por cajero, cobro sobre presupuestos, alcance del vendedor, efectivo sin
caja abierta, anticipo de la preventista y rendición.
