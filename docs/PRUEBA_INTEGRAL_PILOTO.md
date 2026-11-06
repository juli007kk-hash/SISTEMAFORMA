# SISTEMA FORMA — Prueba integral del piloto (FORMA PRUEBAS)

Preparado: 04/11/2026. Usar **solo cuentas de prueba** y datos marcados **"PRUEBA E2E"**. Nunca datos reales de clientes.

**Dónde se prueba**
- **Vista previa local:** `http://localhost:8771` en Chrome o Edge de la computadora de desarrollo. Es la versión corregida y apunta a FORMA PRUEBAS. No cambia el sitio público.
- **Vista previa de Cloudflare:** una rama propia, por ejemplo `piloto-20261104`. Requiere autorizar un push.

**Cuentas de prueba necesarias** (las crea el responsable desde Admin → Usuarios; las contraseñas no se anotan en ningún archivo):

| Cuenta | Rol |
|---|---|
| prueba.admin | admin (puede ser la cuenta admin existente) |
| prueba.ventas | seller |
| prueba.caja | cashier |
| prueba.produccion | production |
| prueba.reparto | delivery |

---

## Parte A — Sin escribir en Supabase (solo lectura)

| # | Comprobación | Esperado | Estado 04/11 |
|---|---|---|---|
| A1 | Auth responde | Sí | ✅ v2.197.0 |
| A2 | Registro público desactivado | Sí | ✅ `disable_signup=true` |
| A3 | Función `forma-admin-users` desplegada | 401 "Iniciá sesión" sin sesión | ✅ |
| A4 | Funciones clave existen y rechazan al anónimo | 42501 | ✅ crear pedido, cobrar, abrir caja, ajustar stock, entregas, producción |
| A5 | El catálogo es público; pedidos y clientes no | Catálogo visible, 0 pedidos | ✅ 49 productos y 5 medios de pago visibles; 0 pedidos y 0 clientes para el anónimo |
| A6 | Iniciar sesión con cada rol (no escribe datos) | Menú correcto por rol; el cajero ve Caja | ⬜ requiere las cuentas |
| A7 | Admin → Usuarios: la lista carga | Lista de usuarios | ⬜ |
| A8 | Pedidos, Producción, Entregas e Informes cargan sin error | Sin mensajes de error | ⬜ |
| A9 | Cerrar y volver a abrir la aplicación | La sesión sigue; los datos se ven igual | ⬜ |

## Parte B — Con escritura en FORMA PRUEBAS (requiere autorización)

| # | Paso (rol) | Esperado |
|---|---|---|
| B1 | Vendedor: carrito → cliente "PRUEBA E2E 1" → **Presupuesto** | Pedido creado; total = carrito |
| B2 | Vendedor: crear el mismo pedido con doble clic | Un solo pedido |
| B3 | Vendedor: cambiar a **Confirmado** sin anticipo | Rechazado ("completá el anticipo") |
| B4 | Admin o caja: **abrir caja** con $1.000 | Caja abierta |
| B5 | Vendedor: cobrar el anticipo **en efectivo** | Pago registrado y movimiento en caja |
| B6 | Repetir **Registrar pago** con el mismo importe tras simular corte (desconectar wifi al enviar) | Un solo pago |
| B7 | Cobrar más que el saldo | Bloqueado |
| B8 | Vendedor: **Confirmado** | Permitido |
| B9 | Producción: **En producción → Listo** | Estados actualizados; bloquea si falta el pago mínimo |
| B10 | Pedido de **retiro**: Listo → Entregado (saldo en $0) | Entregado |
| B11 | Pedido con **delivery** ("PRUEBA E2E 2"): Entregas → asignar → En camino → Entregado con receptor | Bloquea con saldo pendiente; con saldo en $0, entrega |
| B12 | Caja: **cerrar** con el efectivo contado | Esperado = apertura + efectivo; se calcula la diferencia |
| B13 | Producción y reparto intentan cambiar estados comerciales | Rechazado |
| B14 | Cajero intenta cobrar | Rechazado (regla actual; ver decisión n.º 1) |
| B15 | Pedido sin internet: crear con wifi desconectado → reconectar → Sincronizar | Se envía una sola vez |

## Parte C — Inventario y administración

| # | Paso | Esperado | Requisito |
|---|---|---|---|
| C1 | Admin → Inventario: ver lista | Carga | — |
| C2 | Crear insumo "PRUEBA E2E" y ajustar stock | Funciona | — |
| C3 | **Editar** el insumo y ver su **historial** | Funciona | Migración `20261104140000` aplicada |
| C4 | Vendedor no ve Admin | No hay botón | — |
| C5 | Admin cambia el precio de una variante de prueba y lo restaura | Guardado | — |
| C6 | Informes: rango del día | Muestra los movimientos de la prueba | — |

## Al terminar

- Cancelar los pedidos "PRUEBA E2E" desde la aplicación. No se borran.
- Anotar resultados y números de pedido.
- Cualquier resultado distinto al esperado **bloquea** el uso con clientes hasta corregirlo.
