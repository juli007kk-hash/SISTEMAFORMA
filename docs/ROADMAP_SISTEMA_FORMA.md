# SISTEMA FORMA — Roadmap

Actualizado: 04/11/2026. Rama: `desarrollo/sprint-02-consolidacion`.

> **Decisión del 13/11/2026:** SISTEMA FORMA es un ecosistema con un núcleo de datos único y dos productos:
> **SISTEMA FORMA INTERNO** (personal y preventistas) y **WEB COMERCIAL FORMA** (público y clientes).
> Orden: 1) interno en funcionamiento (prioridad absoluta) · 2) experiencia de preventistas · 3) web comercial · 4) aliados,
> automatizaciones e IA. Arquitectura, reutilización y bloqueos: [ARQUITECTURA_ECOSISTEMA_FORMA.md](ARQUITECTURA_ECOSISTEMA_FORMA.md).
> La "VERSIÓN 2 — PLATAFORMA COMERCIAL" de abajo pasa a ser la base de la web comercial (fase 3).
> Bloqueante para abrir registro de clientes: hoy cada usuario nuevo de Auth queda como vendedor activo.

Este documento reúne las ideas y decisiones desarrolladas hasta hoy (README, `docs/01_PLAN_INTEGRACION_FORMA.md`,
`docs/02_CRITERIOS_ACEPTACION.md`, `SPRINT_01_ESTADO_Y_PRUEBAS.md` y los `readme*.txt` de versiones anteriores).
No inventa funciones: cada ítem indica su estado real.

**Cómo leer los estados**

| Estado | Significado |
|---|---|
| ✅ Probado | Probado en PostgreSQL local (28/28 migraciones, 59/59 pruebas funcionales, pruebas de `supabase/tests/`) y/o en el Supabase de pruebas según el README |
| 🟡 Implementado, sin prueba integral | El código existe; falta la prueba de extremo a extremo con Supabase real |
| 🔧 Corregido localmente | Corrección hecha en la copia local, sin publicar |
| ⬜ Pendiente | No existe todavía |

---

## VERSIÓN 1 — SISTEMA INTERNO (piloto operativo)

### Módulos esenciales

| Módulo | Estado | Notas |
|---|---|---|
| Inicio de sesión y sesión | 🟡 | Supabase Auth, renovación automática. 🔧 Cerrar sesión borra sesión y perfil guardados |
| Usuarios y roles | 🟡 | Alta, cambio de rol y desactivación por la función `forma-admin-users`. Roles: admin, seller, cashier, production, delivery, representative |
| Clientes | 🟡 | Se cargan junto con el pedido (no hay ficha de clientes separada) |
| Catálogo y precios | 🟡 | Precios editables por admin (política solo admin) |
| Presupuestos | ✅ base / 🟡 interfaz | Estado `presupuesto`; productos "a cotizar" no admiten pago |
| Pedidos | ✅ base / 🟡 interfaz | `forma_create_order`: precios recalculados en el servidor, idempotente. Pedidos sin conexión con cola por usuario |
| Pagos y anticipos | ✅ base / 🟡 interfaz | `forma_register_payment`: idempotente, sin sobrepagos, no cobra cancelados |
| Caja | ✅ base / 🟡 interfaz | Apertura, movimientos, cierre por efectivo. 🔧 El rol cajero ahora ve Caja |
| Inventario | ✅ base / 🔧 | Crear y ajustar por función. 🔧 Edición e historial: migración `20261104140000` (falta aplicar en Supabase) |
| Producción | ✅ base / 🟡 interfaz | Tablero, avance, recetas y consumo de materiales con idempotencia |
| Entregas | ✅ base / 🟡 interfaz | Asignación, en camino, entregado con receptor; bloqueo con saldo pendiente |
| Informes | 🟡 | Solo admin, rango hasta 366 días |
| Administración básica | 🟡 | Usuarios, precios, inventario, recetas, informes |
| Seguridad de la interfaz | 🔧 | XSS corregido en `app.js` (17 puntos); probado con datos maliciosos simulados |

### Pendientes técnicos de la versión 1

- ⬜ Prueba integral con Supabase real (inicio de sesión → cliente → presupuesto → pedido → pago → caja → producción → entrega).
- ⬜ Aplicar en Supabase de pruebas la migración de inventario `20261104140000` (y `20261104130000`, sin efecto allí).
- ⬜ Alinear el historial de migraciones remoto antes de usar `supabase db push` (faltan versiones de 12 dígitos).
- ✅ Restauración del respaldo ensayada en PostgreSQL local (04/11/2026): 0 errores, datos consistentes. ⬜ Ensayarla en un proyecto Supabase descartable, con dueños y permisos.
- ⬜ Política de seguridad de contenido (CSP) como segunda barrera contra XSS.
- ⬜ Reducir permisos innecesarios: `anon` con todos los permisos sobre tablas principales; `authenticated` con `DELETE`/`TRUNCATE` en `orders` (hoy bloqueados por RLS / no expuestos por la API).
- ⬜ Paginación: tablero de entregas (150), pedidos (100), comisiones (200).
- ⬜ Pedidos pendientes guardados en el dispositivo: aislarlos también a nivel de almacenamiento (hoy la interfaz los filtra por usuario).
- ⬜ Recuperación asistida de pendientes antiguos sin propietario.
- ⬜ Comprobación visual en tablet y celular.
- ⬜ Activar protección de contraseñas filtradas en Supabase Auth.
- ⬜ Mantener desactivado el registro público: cada usuario nuevo de Auth queda como vendedor activo.
- ⬜ Las pruebas de `supabase/tests/` deben correr cada una en su transacción e incorporarse a la validación automática.
- ⬜ Cargar insumos y recetas reales (hoy: 1 insumo, 0 recetas). No inventar consumos.

### Decisiones comerciales pendientes (no se cambian sin aprobación)

1. **Cobro por cajero**: hoy solo admin y vendedor cobran pedidos; el cajero abre y cierra caja.
2. **Cobro sobre presupuestos**: hoy se permite registrar pagos en estado `presupuesto`.
3. **Alcance del vendedor**: hoy cualquier vendedor puede cobrar cualquier pedido.
4. **Efectivo sin caja abierta**: hoy el pago se registra sin movimiento de caja ("sin vincular").
5. **Anticipo mínimo**: código actual 100 % hasta $50.000 y 50 % por encima. Confirmar. En el portal de clientes se definió que la seña del 50 % se calcula sobre productos, sin delivery (no implementado en el sistema interno).
6. **Recargo por cuotas 12 %**: validado en servidor; confirmar política.
7. Comisión del preventista y modelo de liquidación.
8. Tarifas y radio de delivery (definición de prueba del portal: hasta 2 km $1.500; 2–3 km $2.000; 3–4 km $3.000; 4–5 km $3.500; más de 5 km $5.000).
9. Autorización y límites de cobros por repartidor.
10. Política de clientes invitados, archivos, plazos y comunicaciones.
11. Dónde operar el piloto: hoy el backend es el Supabase **de pruebas** (FORMA PRUEBAS, plan Free, sin respaldos automáticos). FORMA PEDIDOS (producción anterior) está pausado.

---

## VERSIÓN 2 — PLATAFORMA COMERCIAL

| Tema | Estado | Definiciones conservadas |
|---|---|---|
| Portal de clientes (`cliente.html`) | 🟡 Vista previa | No crea pedidos, no sube archivos, no cobra. Accesos por necesidad con íconos, CTA "Elegir opciones" y "Pedir presupuesto", venta cruzada en el resumen, email e Instagram opcionales |
| Pedidos online | ⬜ | Pago al final del flujo (resumen → datos → entrega → archivos → pago). Hasta $50.000: 100 %; más: 100 % o seña 50 % |
| Pagos online (Mercado Pago) | ⬜ | Explicar diferencia entre Mercado Pago y transferencia. Un comprobante de transferencia **no** equivale a pago acreditado |
| Carga de archivos de clientes | ⬜ | Tabla `forma_order_files` existe; falta Storage privado y permisos |
| Seguimiento de pedidos por el cliente | ⬜ | Tabla `forma_public_order_access` existe; sin interfaz |
| Pedidos urgentes del cliente | ⬜ | Sujetos a disponibilidad de producción |
| Aliados comerciales | ⬜ | Solo existe la tabla `forma_partners` |
| Preventistas | 🟡 | Habilitación, pedidos offline, atribución y aislamiento probados en staging (README) |
| Comisiones | 🟡 | Sobre subtotal, cambios no retroactivos, cancelados sin comisión. Tasas reales sin definir. Liquidación y remisión de dinero ⬜ |
| Catálogo ampliado | ⬜ | Librería (lapiceras comunes y de gel, kit de tijeras por unidad, mapas Argentina / Planisferio / América), sublimación ("llaveros de remera"), papeles. Encuadernados desde $2.000 según hojas. Retirar productos residuales de negocios anteriores. Cotización para diseño, sublimación/personalizados y especiales |
| Escapar datos en `cliente.js` | ⬜ | Usa `innerHTML` con datos del catálogo (editable solo por admin) |

---

## VERSIÓN 3 — AUTOMATIZACIONES

| Tema | Estado | Notas |
|---|---|---|
| Notificaciones | ⬜ | Tabla `forma_notifications` existe; sin envío |
| WhatsApp | 🟡 manual | Botón desde el pedido con número normalizado 549… Automatización ⬜ |
| Seguimiento automático de pedidos | ⬜ | |
| Reportes avanzados y exportación | ⬜ | Informes básicos 🟡; exportación pendiente |
| Automatización comercial | ⬜ | |
| Integraciones futuras | ⬜ | Mercado Pago, mensajería, contabilidad: sin definir |
| Interfaz profesional | ⬜ parcial | Identidad: rosa #FF006E, amarillo #FFD60A, negro #111111, blanco; logo circular oficial; microanimaciones con `prefers-reduced-motion` |

---

## Ideas del Documento Maestro V4 y de la orden del 04/11/2026 que se conservan

Ninguna está implementada salvo que se indique. Conciliación completa en [CONCILIACION_V4.md](CONCILIACION_V4.md).

- **Preventistas (V1 → V2):** panel con Mis clientes, Mis ventas, Objetivos, Ranking, Pendiente de rendir y Pendiente de liquidar · QR personal · rendición del efectivo cobrado · liquidación semanal o quincenal (D) · comisiones por familia y servicio, sobre cobro neto y sin delivery (D) · descuentos con topes por rol (D) · preventistas adicionales.
- **Ventas:** búsqueda y reutilización de clientes existentes · caducidad de presupuestos (72 h hábiles, V3) · cobros mixtos con Mercado Pago · comprobante interno no fiscal y luego factura electrónica (ARCA) · lector de códigos de barras · registro general de auditoría.
- **Producción:** archivos privados, versiones de diseño (3 cambios incluidos), producción sin ver importes (hoy la lista de Pedidos muestra totales a producción).
- **Delivery:** franja prometida, incidencia y reprogramación, prueba de entrega, tarifas por zona (D).
- **Administración:** 3 administradores con 2FA (D), alertas de stock, códigos de seis dígitos por familia.
- **Futuro:** aliados con beneficios y condiciones especiales, seguimiento privado, notificaciones y WhatsApp automatizados, informes avanzados, integraciones de inteligencia artificial, vinculación con FORMA DESIGN, posible migración a React + TypeScript (propuesta V4, no adoptada).
## Historial de referencias

- Prueba local integral (04/11/2026): reconstrucción desde cero, idempotencia de migraciones correctivas, 59/59 pruebas funcionales, 135 + 49 controles de permisos existentes.
- Correcciones del 04/11/2026: `forma_create_order` con `extensions.digest` (migración `20261104130000`), consolidación de pagos (`20261104120000`), permisos de inventario (`20261104140000`), XSS y cajero en `app.js`, cierre de sesión, íconos PWA y versiones de caché.
- Migraciones con versión duplicada renombradas: `202610180003`, `202610180004`, `202610180006`.
