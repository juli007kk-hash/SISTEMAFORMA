# SISTEMA FORMA — Solicitud única de autorización para la integración real (06/11/2026)

Entorno: Supabase **FORMA PRUEBAS** (`exlrbhwrsqncxjrknpnn`) y vista previa https://piloto-20261106.sistemaforma.pages.dev.
FORMA PEDIDOS, `main`, la rama de producción y el sitio principal **no se tocan**. Respaldo vigente: 06/11/2026, restaurado y verificado.
No contiene credenciales.

## 1. SQL exacto de inventario (`20261104140000`)

Archivo para el SQL Editor: [sql/sql_editor_inventario_20261104140000.sql](sql/sql_editor_inventario_20261104140000.sql), con los bloques A (estado previo), B (cambio), C (verificación) y R (reversión).

```sql
begin;
grant update (code, name, unit, min_stock, cost, active) on public.forma_inventory_items to authenticated;
grant select (item_id, quantity_delta, reason, created_at) on public.forma_stock_movements to authenticated;
commit;
```

**Revisión de mínimo privilegio:**
- Solo permisos por columna. RLS ya limita la edición de insumos (`forma_inventory_admin_update`) y la lectura del historial (`forma_stock_movements_read`) a **admin**.
- No se otorga lectura del costo (`cost` SELECT sigue cerrado), ni de quién hizo el movimiento ni del pedido asociado. `anon` no recibe nada.
- Es idempotente y no toca datos.
- Probado en local: 14/14.

## 2. Seguridad de producción: resultado de la revisión

| Capa | Hallazgo |
|---|---|
| Permisos de lectura (RLS) | **Origen principal.** `forma_orders_read` incluye `production`, y no hay restricción por columnas: puede leer `total`, `subtotal`, `paid_amount`, `balance_due`, `deposit_required` y `delivery_amount` de **todos** los pedidos. Por herencia (`forma_order_items_read`) también lee precios unitarios y totales de cada renglón |
| Función SQL | `forma_production_board()` le entrega `paid_amount` y `deposit_required` |
| Interfaz | La pestaña Pedidos (`select=*`) muestra los importes, y el tablero muestra "Pago: $…" |
| Sin exposición | Pagos y clientes (RLS ya excluye producción), materiales (sin costo), recetas |

**Corrección local** (`supabase/migrations/20261106130000_forma_production_financial_privacy.sql`, más `production.js` y `app.js`):
1. Producción deja de leer pedidos en forma directa. Con eso tampoco lee los renglones con precios.
2. El tablero le informa a producción si el pago **habilita** el trabajo (`payment_ok`), sin montos. Admin y ventas siguen viendo los importes.
3. La interfaz oculta Pedidos a producción y muestra "Pago habilitante registrado" o "Pago pendiente".
4. Las tareas no se bloquean: producción sigue usando el tablero, el avance, los materiales y las recetas (todas funciones del servidor).
5. No cambia ninguna regla comercial.

SQL para el SQL Editor: [sql/sql_editor_produccion_20261106130000.sql](sql/sql_editor_produccion_20261106130000.sql), con la reversión exacta a la política y la función anteriores.
**Pruebas** (base local `forma_test_b`, migración aplicada dentro de transacciones revertidas, 06/11/2026):

| Prueba | Resultado |
|---|---|
| Privacidad financiera de producción (`supabase/tests/production_financial_privacy.sql`) | **20/20**. Confirma el problema antes de corregir y su solución después. Producción sigue iniciando y completando trabajos, y consulta materiales y recetas |
| Permisos por módulo, con la corrección | 135 controles: aprobada |
| Datos propios, con la corrección | 49: aprobada |
| Entregas e integridad de preventistas, con la corrección | Aprobadas |
| Circuito de preventista, con la corrección | 26/26 |
| Interfaz (navegador, datos simulados) | Producción ve "Pago habilitante registrado" sin montos; ventas ve el importe; el nombre del producto se muestra escapado |
| Estado final | 0 pedidos, 0 usuarios y la política original intacta |
**Requiere publicar** `app.js` y `production.js` (nuevo commit en la rama del piloto) junto con la migración.

## 3. Estado de `forma-admin-users`

- **Desplegada y disponible** (comprobado solo con lecturas desde la vista previa): sin sesión responde 401 "Iniciá sesión", y CORS acepta el dominio de la vista previa.
- Para crear un usuario exige la sesión de un **admin activo**; la clave administrativa nunca llega al navegador. Pide contraseña de 12 caracteres o más y un rol válido.
- Crea la cuenta confirmada, sin enviar correo, y "eliminar" en realidad desactiva, así que el historial se conserva.
- Hallazgo menor: con un token inválido responde 500 en lugar de 401. No revela información.

## 4. Cuentas que necesitamos

Las crea el responsable desde **Admin → Usuarios** en la vista previa, iniciando sesión con su admin actual. Claude no crea cuentas ni ve contraseñas.

| Rol | Nombre visible | Correo sugerido | Para qué |
|---|---|---|---|
| Administrador | (se usa el admin existente) | — | Evitar un segundo admin. Si se quiere uno de prueba: "PRUEBA E2E Admin", que se desactiva al terminar |
| Vendedor | PRUEBA E2E Ventas | `<tu correo>+e2e-ventas@…` | Pedido, cobro, estados, entrega |
| Cajero | PRUEBA E2E Caja | `…+e2e-caja@…` | Turno, cobros, cierre |
| Producción | PRUEBA E2E Producción | `…+e2e-produccion@…` | Tablero sin importes |
| Reparto | PRUEBA E2E Reparto | `…+e2e-reparto@…` | Entregas asignadas |
| Preventista | PRUEBA E2E Preventista | `…+e2e-preventista@…` | Pedido en la calle, sin conexión |

- Usar direcciones con "+" de tu propio correo: llegan a tu bandeja y permiten recuperar la contraseña. Cada contraseña es distinta y de 12 caracteres o más; las guardás vos, fuera del sistema.
- **Preventista:** después de crearla, en Preventistas → habilitar con el código `PRUEBA-E2E` y fijar la **tasa provisional del 10 %** antes de que venda. La comisión no es retroactiva.

## 5. Plan de prueba integral

Detalle de cada paso: [PRUEBA_INTEGRAL_PILOTO.md](PRUEBA_INTEGRAL_PILOTO.md). Todos los datos llevan "PRUEBA E2E". Se hace en la vista previa.

| # | Paso | Quién | Resultado esperado |
|---|---|---|---|
| 0 | Anotar los conteos iniciales (pedidos, pagos, perfiles) | Admin | Base de comparación |
| 1 | Inicio de sesión con cada rol | Todos | Cada uno ve solo sus módulos. Producción **no** ve Pedidos |
| 2 | Caja abre turno | Caja | Turno abierto |
| 3 | Cliente "PRUEBA E2E Cliente 1" y presupuesto con 2 productos | Ventas | Precio oficial. Queda presupuesto, no pedido |
| 4 | Doble clic en Confirmar | Ventas | Un solo pedido |
| 5 | Confirmar sin anticipo | Ventas | Rechazado por pago mínimo |
| 6 | Cobro parcial y luego el resto (pedido de hasta $50.000: 100 %) | Ventas | Saldo correcto. Un sobrepago es rechazado. Un reintento no duplica el cobro |
| 7 | La caja refleja los cobros | Caja | Movimientos por medio de pago |
| 8 | Tablero de producción | Producción | Ve el trabajo **sin importes**. Inicia y completa; el pedido pasa a listo |
| 9 | Consumo de material del inventario | Producción | Baja el stock y queda el historial (admin lo ve) |
| 10 | Edición de un insumo | Admin | Funciona (requiere la migración 1). Ventas no puede |
| 11 | Entrega: retiro en local; y otro pedido con reparto asignado | Ventas / Reparto | Reparto ve solo lo suyo. No se entrega con saldo pendiente |
| 12 | Preventista: pedido en la calle, sin conexión, y sincronización | Preventista | Se sincroniza **una sola vez**. No ve pedidos ajenos ni costos |
| 13 | Ventas cobra y entrega el pedido de la preventista | Ventas | Comisión estimada = 10 % del subtotal |
| 14 | Seguridad cruzada | Todos | Cada rol rechaza lo que no le corresponde (cobro, estados, inventario, usuarios) |
| 15 | Cierre de caja | Caja | Efectivo teórico, contado y diferencia |
| 16 | PWA | Responsable | Instalar, cerrar, abrir, Ctrl+F5 y caché v5 |
| 17 | Limpieza | Admin | Cancelar los pedidos "PRUEBA E2E" y desactivar las cuentas de prueba |

## 6. Riesgos y reversión

| Operación | Riesgo | Reversión |
|---|---|---|
| Migración de inventario | Bajo: solo permisos | Bloque R (`revoke`) |
| Migración de producción | Bajo: un rol ve menos datos. Si una pantalla dependiera de leer pedidos como producción, fallaría (solo `app.js`, ya ajustado) | Bloque R: política y función anteriores exactas |
| Publicar `app.js` y `production.js` en la rama del piloto | Bajo: solo vista previa | Revertir el commit en la rama del piloto |
| Cuentas de prueba | Bajo | Desactivar (Admin → Usuarios) |
| Prueba integral | Bajo: quedan pedidos y pagos de prueba en FORMA PRUEBAS (la vista previa y el sitio principal comparten la base) | Cancelar los pedidos. Los pagos de prueba quedan registrados (no se borra historial). Respaldo del 06/11 |
| Hallazgo pendiente | El anticipo en efectivo de la preventista se suma a la caja abierta del local | Decisión comercial (módulo de rendiciones) |

## Autorizaciones solicitadas (marcar las aprobadas)

1. ☐ Aplicar `20261104140000` (inventario) en FORMA PRUEBAS. Lo pegás vos en el SQL Editor, o Claude te guía bloque por bloque.
2. ☐ Aplicar `20261106130000` (producción sin importes) en FORMA PRUEBAS.
3. ☐ Commit y push en `piloto-20261106` de `app.js`, `production.js`, la migración, la prueba y la documentación. Sin incluir el módulo V1.1.
4. ☐ Crear las 5 cuentas "PRUEBA E2E" (lo hacés vos) y habilitar a la preventista con la tasa del 10 %.
5. ☐ Ejecutar la prueba integral con datos "PRUEBA E2E" en la vista previa.
