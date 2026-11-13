# SISTEMA FORMA — Controles de integración E2E: pedidos, cobros y caja (13/11/2026)

Dónde: vista previa https://piloto-20261106.sistemaforma.pages.dev con las cuentas reales de prueba "PRUEBA E2E".
Base: FORMA PRUEBAS. Todos los clientes de prueba se llaman "PRUEBA E2E …". No se usan datos de clientes reales.
No contiene contraseñas ni enlaces.

## Herramienta de control (solo lectura)

`C:\FORMA\operacion\9_control_e2e.ps1 -Etiqueta <nombre>` ejecuta `control_e2e.sql` en FORMA PRUEBAS dentro de una transacción
de solo lectura y guarda un archivo nuevo en `resultado_control_e2e\` (nunca sobrescribe). Muestra detalle solo de datos E2E; del resto, conteos.

| Sección | Qué controla | Alerta si |
|---|---|---|
| 0 | Conteos globales y E2E | Crece algo que no es E2E |
| 1 | Usuarios E2E: rol y estado | Rol distinto del previsto o inactivo |
| 2 | Pedidos E2E: total, pagado, suma de pagos, saldo | `PAGADO<>PAGOS`, `SALDO_INCORRECTO`, `SOBREPAGO`, `PRODUCCION_SIN_PAGO_MINIMO`, `ENTREGADO_CON_SALDO` |
| 3 | Cobros E2E | Dos cobros iguales en 10 s (doble clic), solicitudes sin pago, cobro sin movimiento de caja |
| 4 | Turnos de caja abiertos y cierres de 2 días | Turno E2E con movimientos no E2E, o turno abierto por un usuario no E2E |
| 5–7 | Producción, inventario y entregas de pedidos E2E | Estado inesperado, sin descuento de stock, reparto no asignado |
| 8 | Preventista E2E: tasa vigente y comisión esperada | Tasa distinta de 10 % o comisión distinta de subtotal × 10 % |

## Orden de los controles

| Momento | Etiqueta | Debe verse |
|---|---|---|
| Antes de empezar | `antes` | 0 pedidos E2E; **ningún turno de caja abierto**; usuarios E2E con su rol |
| Después de abrir caja (Caja) | `caja-abierta` | Un turno abierto por PRUEBA E2E Caja, sin movimientos no E2E |
| Después de pedidos y cobros (Ventas) | `cobros` | Sin alertas en 2 y 3; cada cobro una vez y en el turno E2E |
| Después de producción y entrega | `entrega` | Producción completada; stock descontado; entregado sin saldo |
| Después de la preventista | `preventista` | Pedido atribuido a PRUEBA-E2E, tasa 10 %, comisión = subtotal × 10 % al entregarse y cobrarse |
| Al cerrar caja | `cierre` | Turno cerrado: esperado = inicial + efectivo; diferencia registrada |

## Casos a ejecutar (pedidos, cobros y caja)

| # | Quién | Acción | Resultado esperado |
|---|---|---|---|
| 1 | Caja | Abrir caja con efectivo inicial (ej. 10.000) | Turno abierto; nadie más puede abrir otro |
| 2 | Ventas | Cliente "PRUEBA E2E Cliente 1", presupuesto con 2 productos | Precio oficial del catálogo; queda presupuesto |
| 3 | Ventas | Confirmar con doble clic | Un solo pedido |
| 4 | Ventas | Confirmar sin anticipo un pedido de hasta $50.000 | Rechazado: exige el 100 % (regla vigente) |
| 5 | Ventas | Cobro parcial en efectivo y luego el resto por transferencia | Saldo correcto; aparece en Caja por medio de pago |
| 6 | Ventas | Intentar cobrar más que el saldo | Rechazado |
| 7 | Ventas | Repetir el clic de cobro o recargar y reintentar | No se duplica (sección 3 sin "iguales_en_10s") |
| 8 | Producción / Reparto / Preventista | Intentar abrir Caja | No ven la pestaña; el servidor rechaza |
| 9 | Caja | Registrar un egreso con motivo | Baja el efectivo esperado |
| 10 | Caja | Cerrar con el efectivo contado | Esperado, contado y diferencia correctos |

**No se usa dinero real:** los cobros son registros de prueba. Durante la prueba no se registran operaciones reales del local; si
hubiera un turno abierto por un usuario no E2E, no se empieza (sección 4).
Los anticipos en efectivo de la preventista se suman a la caja abierta (comportamiento actual pendiente de decisión comercial):
en la prueba, esa caja es el turno E2E.

## Vendedor + caja (Vani) — preparado localmente, no publicado

- Vani conserva el rol **Vendedor**. Un admin le habilita el permiso adicional **«Operar caja»** en Admin → Usuarios (botón
  «Habilitar caja» / «Quitar caja»). Queda registrado quién lo habilitó o quitó y cuándo.
- Con el permiso: abre, registra egresos o ajustes, consulta y cierra la caja; sigue vendiendo y cobrando como vendedora; no obtiene
  funciones de admin. El cierre queda a su nombre. Sin el permiso, todo sigue igual que hoy.
- Solo se puede otorgar a un vendedor activo; si cambia de rol o se desactiva, el permiso deja de tener efecto.
- Archivos: `supabase/migrations/20261113120000_forma_staff_cash_capability.sql`, `supabase/tests/staff_cash_capability.sql`, `app.js`.
- **Control interno recomendado:** si la misma persona vende, cobra y cierra la caja, el admin debería revisar cada cierre
  (diferencia y egresos). No es una regla comercial nueva: es una recomendación de control.
- SQL para el SQL Editor, con estado previo, verificación y reversión: [sql/sql_editor_caja_combinada_20261113120000.sql](sql/sql_editor_caja_combinada_20261113120000.sql).
- Para usarlo en FORMA PRUEBAS hace falta autorizar la migración y publicar `app.js`. Sin la migración, la vista previa sigue
  funcionando igual (el vendedor no ve Caja).
