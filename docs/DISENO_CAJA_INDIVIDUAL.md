# SISTEMA FORMA — Diseño técnico: caja individual por empleado y turno (Paquete B)

Estado: **implementado en local** (`20261118120000_forma_individual_cash.sql`, `cash.js`), sin aplicar ni publicar. Requisito obligatorio de V1.0.

## 0. Decisiones definitivas (17/11) y cómo quedaron

| Decisión | Implementación |
|---|---|
| Cajón físico compartido; efectivo separado por empleado | Sin tabla de cajones: **un turno por persona** (`forma_one_open_shift_per_user`); varios turnos simultáneos |
| Julián, Lulú y Vani cobran según permisos | Abre caja quien tiene permiso de caja (admin o vendedora habilitada). **Todo cobro del personal exige el turno abierto de quien cobra** (`CAJA_NO_ABIERTA`); la preventista sigue fuera de la caja |
| Transferencia y QR no suman efectivo | Quedan en el turno de quien cobró (informe por empleado) y no entran al «efectivo esperado» |
| Pagos combinados | `forma_create_order` con `payments[]` y `forma_register_payments` (todo o nada, idempotente) |
| Traspasos con origen, destino y confirmación | Pendiente → confirma quien recibe → salida y entrada juntas; no se cierra con traspasos pendientes |
| Diferencias revisadas por administración | Diferencia ≠ 0 exige motivo y queda `pendiente_revision` hasta que admin la marca revisada (sin umbral: todas se revisan) |
| Retiros personales solo Julián y Lulú | `withdrawal` y `adjustment` solo admin; puede hacerlo sobre la caja de cualquier persona (queda quién lo registró) |
| Sin conexión no se imputa a turnos cerrados | La venta guarda el turno capturado (`cash_shift_id`); si se cerró, el servidor la rechaza (`CAJA_CERRADA`) y queda pendiente |
| Movimientos que no se borran | Disparador `forma_cash_immutable` en movimientos y turnos |
| Información por empleado y turno (luego sucursal) | `forma_cash_report` por turno y empleado; el turno conserva `branch_id` |

Las secciones siguientes son el diseño original de referencia; donde difieren, manda la tabla anterior (por ejemplo, no se creó `forma_cash_registers` porque hay un solo cajón).

## 1. Cómo funciona hoy (lo que hay que cambiar)

| Hoy | Problema |
|---|---|
| `forma_cash_shifts` con índice `forma_one_open_shift(branch_id)`: **una sola caja abierta por sucursal** | No puede haber dos turnos simultáneos |
| `forma_cash_open` elige «la primera sucursal activa» | Sin cajas físicas ni sucursales reales |
| `forma_cash_payment_trigger` asigna cada cobro a «la última caja abierta», sin importar quién cobró | Un cobro de Vani puede caer en la caja de Lulú; sin caja abierta el cobro queda «sin vincular» |
| `forma_cash_movements.kind`: opening, payment, expense, refund, adjustment | No hay traspasos ni retiros; `refund` no lo usa nadie |
| `forma_cash_close` calcula el esperado y guarda la diferencia | La diferencia no exige motivo ni aprobación |
| `forma_cash_snapshot` devuelve una sola caja | No hay vista por empleado ni informes por turno |

Se conservan: cobro idempotente (`forma_register_payment` + `forma_payment_requests`), un movimiento por cobro (`forma_cash_payment_once`), cobros de preventistas fuera de la caja del local (20261113130000) y el permiso de caja para vendedores (`forma_can_operate_cash`).

## 2. Modelo propuesto

**Caja** = cajón o punto de cobro físico (o virtual) de una sucursal. **Turno** = un empleado operando una caja desde que la abre hasta que la cierra. Cada turno pertenece a **un solo responsable**.

Reglas:

1. Un empleado tiene como máximo **un turno abierto**; una caja tiene como máximo **un turno abierto**. Varias cajas pueden estar abiertas a la vez (varios empleados en simultáneo).
2. **Todo cobro en efectivo exige que quien cobra tenga su turno abierto** y entra en ese turno. Ya no hay efectivo «sin vincular».
3. Los cobros no efectivo (transferencia, QR, tarjetas) se atribuyen al turno abierto de quien cobra para los informes, pero **no suman al efectivo esperado**.
4. El dinero entre turnos se mueve solo con **traspasos**: un registro, dos movimientos (salida y entrada) creados juntos al aceptarlo. Nunca se cuenta como ingreso.
5. Los movimientos no se editan ni se borran: las correcciones son movimientos nuevos con motivo.
6. Cerrar con diferencia exige motivo; por encima de un umbral, la aprobación de administración.

### 2.1 Tablas

| Tabla | Cambio |
|---|---|
| `forma_cash_registers` (nueva) | `id, branch_id (not null), code unique, name, active, created_at`. Se crea `CAJA-1` en la sucursal actual. Altas solo admin |
| `forma_cash_shifts` | + `register_id` (not null tras el backfill), + `difference_reason`, `difference_status` (`sin_diferencia`, `justificada`, `pendiente_aprobacion`, `aprobada`), `difference_approved_by`, `difference_approved_at`, `forced_close_reason`. **Se eliminan** `forma_one_open_shift` y `forma_one_open_cash_shift_per_branch`. **Nuevos únicos**: un turno abierto por `register_id` y uno por `opened_by` |
| `forma_cash_movements` | `kind` agrega `transfer_out`, `transfer_in`, `withdrawal` (retiro hacia administración o tesorería) y `refund`, que ya existe, ahora vinculado al reintegro. + `transfer_id`, + `order_id` (reintegros), + `reason`. Movimientos inmutables: se revoca update/delete y un trigger lo impide incluso con funciones internas |
| `forma_cash_transfers` (nueva) | `id, from_shift_id, to_shift_id, amount (>0), payment_method_id (efectivo), status (pendiente/aceptado/rechazado/anulado), note, created_by, created_at, resolved_by, resolved_at`. Único `(transfer_id, kind)` en movimientos: no hay doble entrada |
| `payments` | + `shift_id` (turno donde entró) y + `collected_by` (hoy `created_by`). Para lo histórico queda nulo; los cobros viejos ya tienen su movimiento |
| `forma_order_cancellations` (Paquete A) | `refund_status` agrega `reintegrado` y `reintegro_parcial`, + `refunded_amount` |
| `app_settings` | `cash_difference_threshold` (importe a partir del cual la diferencia necesita aprobación; lo define administración) |

### 2.2 Funciones

| Función | Comportamiento |
|---|---|
| `forma_cash_open(p_register_id, p_opening_cash)` | Abre el turno del usuario en esa caja. Rechaza si el usuario o la caja ya tienen turno abierto. Fondo inicial ≥ 0 |
| `forma_cash_my_shift()` | Turno abierto del usuario: efectivo esperado, totales por medio, movimientos, traspasos pendientes de enviar y de recibir |
| `forma_register_payment(...)` (redefinida) | Igual a hoy, más: busca el turno abierto de quien cobra; si el medio es efectivo y no hay turno → `CAJA_NO_ABIERTA` (no se registra). Graba `shift_id` |
| `forma_register_payments(p_order_id, p_parts jsonb, p_request_id)` (nueva) | **Cobro combinado** en una operación: varias partes (medio + importe), todo o nada, con la misma idempotencia y el mismo tope de saldo |
| `forma_create_order(...)` (redefinida) | El cobro inicial sigue la regla del turno (efectivo exige turno abierto). Precios y anticipos sin cambios |
| `forma_cash_payment_trigger()` (redefinida) | Usa `new.shift_id`; ya no adivina «la última caja abierta». Preventistas, fuera, igual que hoy |
| `forma_cash_manual(p_kind, p_amount, p_method, p_reason)` | En el turno propio: `expense` y `adjustment` (motivo obligatorio). `withdrawal` solo admin o con aprobación |
| `forma_cash_transfer_create(p_to_shift, p_amount, p_note)` / `forma_cash_transfer_resolve(p_id, p_accept)` | Traspaso en dos pasos: lo crea el que entrega y lo acepta el que recibe. Al aceptar se crean juntos `transfer_out` y `transfer_in`. Mientras está pendiente no altera ningún esperado |
| `forma_cash_close(p_counted_cash, p_reason)` | Cierra el turno propio. Rechaza si tiene traspasos pendientes. Diferencia ≠ 0 → motivo obligatorio; sobre el umbral → `pendiente_aprobacion` |
| `forma_cash_force_close(p_shift_id, p_counted_cash, p_reason)` | Solo admin (empleado que se fue sin cerrar). Queda registrado como cierre forzado |
| `forma_cash_approve_difference(p_shift_id, p_note)` | Solo admin |
| `forma_cash_refund(p_order_id, p_amount, p_method, p_reason)` | Reintegro de una anulación con `reintegro_pendiente`: solo admin, nunca más que lo cobrado, sale del turno de quien entrega el dinero |
| `forma_cash_report(p_from, p_to, p_branch, p_register, p_user)` | Informe por turno, caja, empleado y día: fondo, cobros por medio, egresos, retiros, traspasos, reintegros, esperado, contado, diferencia y motivo |
| `forma_cash_admin_board()` | Admin: todos los turnos abiertos con su esperado actual y lo pendiente de aprobar |

**Fórmula del efectivo esperado** de un turno = fondo inicial + cobros en efectivo + traspasos recibidos − traspasos entregados − egresos − retiros − reintegros en efectivo ± ajustes.

### 2.3 Permisos

| Acción | Admin | Caja / vendedor con permiso de caja | Vendedor sin permiso | Producción, reparto, preventista |
|---|---|---|---|---|
| Abrir y cerrar el **propio** turno | Sí | Sí | No | No |
| Cobrar en efectivo | Con turno propio | Con turno propio | **No** (decisión D1) | No (preventista: igual que hoy) |
| Cobrar transferencia, QR o tarjeta | Sí | Sí | Sí (decisión D3) | No |
| Egreso o ajuste en el propio turno | Sí | Sí | No | No |
| Retiro personal o retiro a tesorería | Sí | No | No | No |
| Traspaso entre turnos | Sí | Sí, desde el propio | No | No |
| Ver turnos de otros, aprobar diferencias, cierre forzado, reintegros | Sí | No | No | No |

### 2.4 Cambio de turno (ejemplo)

1. Vani tiene abierto su turno en CAJA-1. Lulú llega y quiere tomar la caja.
2. Vani hace un traspaso del efectivo a Lulú. Antes, Lulú tiene que abrir su turno en otra caja; si es el mismo cajón, la opción es la siguiente.
3. Vani cierra contando lo que entrega. Lulú abre la caja con ese importe como fondo, y el sistema la vincula al cierre anterior («fondo recibido del turno de Vani»).
4. En los informes queda que el dinero pasó de un turno al otro, sin contarse dos veces.

### 2.5 Interfaces

| Pantalla | Cambio |
|---|---|
| `cash.js` → **Mi caja** | Elegir caja y fondo para abrir; esperado en vivo; cobros por medio; egresos con motivo; enviar y aceptar traspasos; cerrar con conteo y motivo |
| Administración → **Cajas** | Turnos abiertos por empleado, diferencias por aprobar, cierre forzado, reintegros pendientes, informe por caja, empleado y turno |
| Cobros (`app.js` detalle, `quotes.js`, Nueva venta) | Si el medio es efectivo y el usuario no tiene turno: «Abrí tu caja para cobrar en efectivo». Opción de **cobro combinado** (varias filas medio + importe) |
| Escritorio | Aviso «tu caja está cerrada» para quien puede cobrar |
| Anulación (Paquete A) | Botón «Registrar reintegro» para administración |

### 2.6 Sucursales

`register.branch_id` determina la sucursal del turno, y por él la de los cobros y movimientos. Los informes filtran por sucursal y consolidan. Para la segunda sucursal faltará además asignar sucursal a los usuarios y al stock; eso no entra en este paquete, pero el diseño no lo impide.

## 3. Migración y compatibilidad

1. **Precondición: ninguna caja abierta.** La migración se detiene si hay un turno abierto.
2. Se crea `CAJA-1`, se completa `register_id` de los turnos históricos y se reemplazan los índices.
3. Se redefinen `forma_register_payment`, `forma_create_order`, `forma_cash_payment_trigger` y las funciones de caja, con guardas md5 como en las migraciones anteriores.
4. Los movimientos y cobros históricos no se tocan.

## 4. Riesgos para ventas y pagos existentes

| # | Riesgo | Mitigación |
|---|---|---|
| R1 | Se redefine `forma_create_order`, la función más sensible: precios, anticipos, clientes | Cambio acotado al cobro inicial; regresión completa (aceptación F1–F14, mostrador, presupuestos, stock, reventa, Paquete A) |
| R2 | Un vendedor sin permiso de caja ya no podrá cobrar en efectivo | Decisión D1; habilitar el permiso a quien cobra |
| R3 | **Pedidos guardados sin conexión** que se sincronizan con la caja ya cerrada: el cobro en efectivo sería rechazado | El pedido queda pendiente con un aviso claro; la regla exacta se decide en D6 |
| R4 | Cambia el significado de la pantalla Caja y del informe | Prueba operativa con dos turnos simultáneos antes de instalar |
| R5 | Doble conteo en traspasos | Un traspaso son dos movimientos creados juntos, únicos por traspaso; prueba específica |
| R6 | Cobros de preventistas | Siguen fuera de la caja del local; prueba de regresión |
| R7 | Turnos olvidados abiertos | Cierre forzado por admin con motivo; aviso en el escritorio |
| R8 | La migración con caja abierta | Precondición que detiene la migración |

## 5. Pruebas previstas (antes de pedir autorización)

- Dos turnos abiertos a la vez; cada cobro en su turno.
- Efectivo sin turno rechazado.
- Cobro combinado efectivo + transferencia: atómico e idempotente.
- Traspaso pendiente que no altera el esperado; aceptado = −X y +X; rechazado o anulado = nada; no se cierra con pendientes.
- Cierre con diferencia sin motivo rechazado; sobre el umbral queda pendiente y lo aprueba admin.
- Reintegro de una anulación: tope, solo admin, actualiza el estado.
- Cierre forzado.
- Informes por turno, caja y empleado que cuadran con los movimientos.
- Permisos por rol.
- Movimientos inmutables.
- Preventistas fuera de la caja.
- Regresión de todas las suites.

## 6. Decisiones que necesito de SOMOS FORMA

| # | Decisión | Propuesta |
|---|---|---|
| D1 | ¿Quién cobra efectivo? | Solo quien tiene permiso de caja y su turno abierto |
| D2 | ¿Cuántas cajas o cajones físicos hay y cómo se llaman? | `CAJA-1` (mostrador); otra si hay un segundo cajón |
| D3 | Transferencias y QR cobrados por alguien sin turno | Se permiten y figuran como «sin turno» en el informe del empleado |
| D4 | Umbral de diferencia que requiere aprobación | Lo fijan Julián o Lulú (por ejemplo, $1.000) |
| D5 | Retiros personales | Solo Julián o Lulú, siempre con motivo, desde su propio turno o desde tesorería |
| D6 | Pedido sin conexión con cobro en efectivo y caja cerrada | Queda pendiente hasta que alguien con turno abierto lo sincronice |
