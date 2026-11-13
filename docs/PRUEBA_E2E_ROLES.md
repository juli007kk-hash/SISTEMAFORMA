# SISTEMA FORMA — Pruebas E2E por rol: Caja, Producción, Reparto y Preventista (13/11/2026)

> **Alcance actualizado (13/11, personal real):** no se crean cuentas PRUEBA E2E de Caja, Producción, Reparto ni Preventista.
> La caja se prueba con PRUEBA E2E Ventas + «Habilitar caja» (caso Vani); las entregas, con la cuenta definitiva de Delivery;
> producción, con un admin; preventistas queda como función futura (pruebas locales 26/26). La privacidad de producción y
> preventista con cuenta real es opcional. Ver [ALTA_PERSONAL_DEFINITIVO.md](ALTA_PERSONAL_DEFINITIVO.md).

Vista previa https://piloto-20261106.sistemaforma.pages.dev · FORMA PRUEBAS · solo datos "PRUEBA E2E" · sin dinero real.
Cada persona inicia sesión con su cuenta y su contraseña (Claude no las ve). Antes y después de cada bloque se ejecuta el control
de solo lectura `9_control_e2e.ps1` con la etiqueta indicada ([CONTROLES_INTEGRACION_E2E.md](CONTROLES_INTEGRACION_E2E.md)).

**Requisitos:** cuentas PRUEBA E2E Caja, Producción, Reparto y Preventista creadas (Admin → Usuarios); preventista habilitada con
código `PRUEBA-E2E` y tasa 10 % **antes** de vender; control `antes` sin cajas abiertas (verificado el 13/11).

## Comprobación de privacidad con la sesión real (en el panel del navegador)

Con la cuenta ya iniciada, Claude ejecuta en la página consultas de la propia aplicación (`req`, con la sesión del usuario; no se
leen ni copian tokens). Resultado esperado:

| Consulta | Producción | Preventista | Reparto | Caja |
|---|---|---|---|---|
| `orders` (total, saldo) | **0 filas** | Solo los suyos | Solo asignados | Todos |
| `order_items` (precios) | **0 filas** | Solo de sus pedidos | Solo asignados | Todos |
| `payments` | 0 filas | Solo de sus pedidos | 0 filas | Todos |
| `customers` | 0 filas | **Solo los suyos** | 0 filas | Todos |
| `forma_production_board` | Trabajos **sin** `paid_amount` ni `deposit_required`; con `payment_ok` | Rechazado | Rechazado | Rechazado |
| `forma_representative_board` | Rechazado | Solo su ficha; `candidates` vacío | Rechazado | Rechazado |
| Costo de insumos (`forma_inventory_items.cost`) | Rechazado | Rechazado | Rechazado | Rechazado |
| `forma_cash_snapshot` | Rechazado | Rechazado | Rechazado | Permitido |
| Pestañas visibles | Producción (sin Pedidos) | Inicio, Pedidos, Preventistas | Inicio, Pedidos, Entregas | Inicio, Pedidos, Caja |

## Bloque Caja (etiqueta `caja-abierta`, luego `cierre`)

| # | Acción | Esperado |
|---|---|---|
| C1 | Abrir caja con efectivo inicial ficticio (ej. 10.000) | Turno abierto a nombre de PRUEBA E2E Caja |
| C2 | Intentar abrir otra caja | Rechazado: "Ya hay una caja abierta" |
| C3 | Ver cobros de Ventas en efectivo y transferencia | Aparecen por medio de pago; efectivo esperado = inicial + efectivo |
| C4 | Intentar cobrar un pedido | **Rechazado con la regla actual** (cobra admin o vendedor; decisión comercial pendiente) |
| C5 | Egreso con motivo (ej. 500 "PRUEBA E2E insumo") | Baja el efectivo esperado |
| C6 | Cerrar con el contado | Esperado, contado y diferencia registrados; turno cerrado |

## Bloque Producción (etiqueta `entrega`)

| # | Acción | Esperado |
|---|---|---|
| P1 | Entrar | Solo pestaña Producción; **no** aparece Pedidos |
| P2 | Ver el pedido E2E pagado | Muestra producto, cantidad, cliente y "Pago habilitante registrado", **sin importes** |
| P3 | Pedido E2E sin pago mínimo | No entra a la cola |
| P4 | Iniciar y completar | El pedido pasa a "en producción" y luego "listo" |
| P5 | Consumir material del inventario | Baja el stock; sin ver costos |
| P6 | Privacidad (tabla de arriba) | 0 pedidos, 0 renglones, 0 pagos, 0 clientes |

## Bloque Reparto (etiqueta `entrega`)

| # | Acción | Esperado |
|---|---|---|
| R1 | Ventas asigna el pedido E2E con delivery a PRUEBA E2E Reparto | Aparece solo a ese repartidor |
| R2 | Marcar "en camino" y "entregado" con receptor | Registrado con fecha |
| R3 | Pedido con saldo pendiente | No se puede entregar |
| R4 | Privacidad | Solo pedidos asignados; sin caja ni pagos |

## Bloque Preventista (etiqueta `preventista`)

| # | Acción | Esperado |
|---|---|---|
| V1 | Admin confirma habilitación y tasa 10 % vigente | Control sección 8: `PRUEBA-E2E`, habilitada, 10 % |
| V2 | Preventista: cliente "PRUEBA E2E Cliente Preventista" y pedido con precio oficial | Pedido atribuido a `PRUEBA-E2E` |
| V3 | Sin conexión: cargar un pedido y reconectar | Se sincroniza **una sola vez** |
| V4 | Privacidad | No ve pedidos ni clientes de Ventas ni de otras preventistas; sin costos |
| V5 | Intentar cambiar su tasa o cobrar después | Rechazado |
| V6 | Ventas cobra el total, producción completa y Ventas entrega | Comisión estimada = subtotal × 10 % (sección 8) |
| V7 | Anticipo en efectivo de la preventista | Se suma a la caja abierta (comportamiento actual; decisión comercial pendiente). En la prueba, es el turno E2E |

## Vendedor + caja (cuando se autorice la migración 20261113120000)

Admin → Usuarios → «Habilitar caja» sobre PRUEBA E2E Ventas → Ventas ve «VENDEDOR + CAJA», abre, cobra, registra egreso y cierra →
«Quitar caja» → Caja desaparece. SQL para el SQL Editor con reversión: [sql/sql_editor_caja_combinada_20261113120000.sql](sql/sql_editor_caja_combinada_20261113120000.sql).

## Limpieza

Cancelar los pedidos "PRUEBA E2E" (no se borran pagos ni historial), desactivar las cuentas de prueba, deshabilitar `PRUEBA-E2E` y
ejecutar el control `final`.
