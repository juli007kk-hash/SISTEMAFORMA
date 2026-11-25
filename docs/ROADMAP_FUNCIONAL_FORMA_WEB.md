# Roadmap funcional: FORMA WEB e integraciones

**Fecha:** 22/11/2026.

**Qué es:** un registro de lo que viene después, separado de los bloqueantes de lanzamiento. Nada de esto se desarrolla ahora.

**Estados:**
- **Existe:** el dato o la función ya están en SISTEMA FORMA.
- **Parcial:** hay una base, pero falta para el canal externo.
- **Pendiente:** no existe.

## 1. Decisiones comerciales ya aprobadas (vigentes en el sistema)

| Decisión | Dónde vive hoy |
|---|---|
| SISTEMA FORMA es la fuente central de datos: local, web, WhatsApp, agentes e integraciones | Arquitectura (un solo catálogo y un solo motor de precios en el servidor) |
| Precio oficial calculado por el servidor, el mismo para todos los canales | Motor de precios (`forma_price_quote`) |
| Seña del 50 % en pedidos de más de $50.000; hasta ese monto, pago total | Política comercial, parámetro único (`production_full_payment_limit`) |
| Recargo por cuotas del 12 % | Política comercial |
| Impresiones cobradas por cara; consumo de papel por hoja física | Catálogo (`print_unit`) y recetas |
| Encuadernación cobrada y consumida por copia | Reglas del catálogo y recetas (`20261120120000`) |
| No se entrega con saldo pendiente; no existe entrega a crédito | Servidor (entregas y estados) |
| Transferencia, QR y tarjeta se registran solo ya acreditados | Procedimiento y casilla en la pantalla |
| Corte de internet: talonario numerado y carga posterior | Procedimiento |
| Discontinuados: no se migran y su código no se reutiliza | Planilla maestra (hoja H); la reserva de códigos queda pendiente (P1) |
| Costo desconocido: se deja vacío, no impide vender y no se calcula rentabilidad con él | Inventario (costo opcional) |
| Recetas activas solo con insumos contados; sin consumos duplicados | Recetas y procedimiento |
| Una sola carga maestra controlada, ampliable por grupos | Planilla y script de carga |

**Decisiones comerciales pendientes:**
- papeles especiales: producto propio o recargo;
- unidad de cobro de fotocopias y papeles especiales;
- mínimo de 6 del imán Polaroid;
- tarifas de envío vigentes;
- clasificación y códigos de los productos actuales.

## 2. Necesidades futuras

| Necesidad | Qué existe hoy | Estado | Qué falta |
|---|---|---|---|
| **Catálogo web conectado al sistema** | Productos, variantes, categorías, imagen principal, destacado, sinónimos y descripción. Sin sesión ya se lee el catálogo activo; `cliente.html` es una página pública básica | Parcial | **Consulta pública controlada** (una vista o función de solo lectura con los campos comerciales), en lugar de leer las tablas directamente. Imágenes múltiples, plazos y restricciones (hoy solo en la planilla) |
| **Precios y disponibilidad centralizados** | Motor de precios en el servidor; stock por artículo vinculado | Parcial | Cotización pública limitada (sin sesión interna) y disponibilidad expresada como «hay» o «no hay», sin mostrar cantidades ni costos |
| **Cotizador de impresiones y personalizaciones** | Configuradores del puesto (páginas, faz, color, copias, terminaciones) y reglas del catálogo | Parcial | Llevar esos configuradores a la web usando el mismo motor de precios; cotizador de ploteos y medidas; definir sublimación |
| **Carga de archivos** | Tabla `forma_order_files` en el esquema; Storage no se usa | Pendiente | Bucket privado, límites de tamaño y tipo, enlace al renglón del pedido, revisión de archivos |
| **Pedidos con distintas configuraciones** | Configuración por renglón y trabajos agrupados (impresión y terminaciones) | Existe (interno) | Exponerlo en el alta de pedidos web, con validación del servidor |
| **Carrito persistente** | Carrito y trabajos pausados por usuario y por equipo (interno) | Parcial | Carrito del cliente web, guardado en el servidor |
| **Delivery calculado por distancia** | Tarifas por tramos como variantes de «Envíos» (hasta 2 km $1.500, +2 a 3 km $2.000, +3 a 4 km $3.500, +4 km $4.000, cuya vigencia está pendiente); dirección del cliente; tablero de reparto | Parcial | Ver la sección 3 |
| **Consulta del estado del pedido** | Estados internos e historial de eventos; tabla `forma_public_order_access` en el esquema | Parcial | Enlace o código de consulta para el cliente, mostrando solo estado y fechas |
| **Mercado Pago y bancos** | Medios de pago manuales con conciliación diaria | Pendiente | Cobro en línea con confirmación automática (webhook), conciliación con el extracto, reintegros |
| **WhatsApp y agentes de IA** | Datos centrales disponibles; ninguna integración | Pendiente | Consulta de catálogo, precios y estado con permisos propios; derivación a una persona; registro de conversaciones. Nunca con claves secretas |
| **Representantes y cuentas empresariales** | Módulo de preventistas (comisiones; rendiciones V1.1 sin publicar) | Parcial | Publicar rendiciones V1.1 tras revisarlas; cuentas de empresa con varios contactos |
| **Convenios y precios por cliente** | Precio especial por renglón en presupuestos | Parcial | Listas de precios por cliente o grupo, con vigencia |
| **Inventario compartido** | Stock único por ítem; sucursal (`branch_id`) prevista pero sin uso | Parcial | Ubicaciones, reserva de stock para pedidos web, conversión de unidades |
| **Historial de clientes** | Búsqueda e historial de pedidos por cliente | Parcial | Ficha editable, preferencias, consentimiento de contacto |
| **Promociones y paquetes** | Paquetes por cantidad en variantes; categoría «Promociones» | Parcial | Promociones con vigencia, cupones y combos de productos distintos |
| **Proveedores y compras** | Trazabilidad de entradas (referencia, costo y responsable) e historial de costos | Parcial | Proveedores, órdenes de compra y comprobantes |
| **Rentabilidad** | Costos opcionales por ítem | Pendiente | Margen por producto, usando solo costos conocidos |
| **Registro general de incidencias** | Incidencias por módulo: caja, reparto, anulaciones | Parcial | Registro único con seguimiento |

## 3. Delivery automático (para una versión posterior)

**Objetivo:** calcular el envío desde el local hasta el domicilio del cliente.

1. **Geocodificar la dirección** del cliente, con confirmación en un mapa.
2. **Distancia por recorrido** (no en línea recta) desde el local.
3. **Zona de cobertura:** fuera de la zona, «a coordinar» o rechazo.
4. **Reglas comerciales configurables desde administración:**
   - tramos de distancia y precio;
   - recargos por horario o urgencia;
   - envío gratis desde cierto monto.

   Todo con historial.
5. **Precio de envío calculado por el servidor** con el mismo motor de precios, para que web, WhatsApp y local den lo mismo.
6. **Tarifa manual autorizada** (P1 del lanzamiento) como excepción, con motivo y registro.
7. **Datos al reparto:** dirección normalizada, zona y orden sugerido de visitas.

**Restricciones:** no contratar servicios de mapas sin una evaluación de costos. No reemplazar las tarifas sin una decisión comercial.

## 4. Contrato sugerido entre SISTEMA FORMA y FORMA WEB (para acordar)

- **Lectura pública:**
  - catálogo activo: nombre, descripción, categoría, imágenes, variantes y opciones, unidad de cobro;
  - precio oficial calculado;
  - disponibilidad en «hay» o «no hay»;
  - plazo y restricciones.
- **Escritura:** alta de pedido web por una función con validación completa del servidor (precio, seña, stock) y una clave de reintento, igual que el puesto de venta.
- **Nunca expuesto:** costos, proveedores, caja, clientes de terceros, inventario detallado ni datos de personal.
- **Autenticación de canales:** cada canal con su permiso propio; ninguna clave secreta en el navegador ni en los agentes.
