# Aceptación comercial V1.0

**Fecha:** 25/11/2026.

**Dónde:** primero en el piloto (FORMA PRUEBAS) y después, igual, en FORMA PRODUCCIÓN antes de la primera venta real.

**Datos:**
- **Todo es ficticio.** Cliente «PRUEBA ACEPTACIÓN …», importes chicos.
- **En producción:** los pedidos de prueba se anulan con motivo «PRUEBA ACEPTACIÓN» y la caja de prueba se cierra antes de abrir la caja real. No se borra nada.

**Evidencia previa (servidor, base local, transacción revertida, 25/11):** los 12 casos tienen prueba automática aprobada. La tabla dice cuál. **Falta** hacerlos en pantalla, en el puesto real.

| # | Caso | Cómo se hace en pantalla | Resultado esperado | Prueba automática del servidor |
|---|---|---|---|---|
| 1 | Apertura de caja | Caja → Abrir mi caja con $5.000 | Caja abierta y esperado $5.000 | `cierre_v1` A1 |
| 2 | Venta rápida | Venta rápida: 1 artículo con stock | «✓ precio oficial» | `pos_casos` |
| 3 | Pago en efectivo | Paga $10.000 | Vuelto correcto, «cobrada y entregada», stock descontado | `pos_casos`, `pagos_tarjeta` 3 |
| 4 | Transferencia acreditada | Medio Transferencia; marcar la casilla solo tras verla acreditada | Sin la casilla no deja cobrar | `auditoria_preoperativa` 7, casilla de la pantalla |
| 5 | Pago combinado | Efectivo + tarjeta | Saldo 0; solo el efectivo suma a la caja | `pagos_tarjeta` 3 |
| 6 | Presupuesto sin cobro | Nuevo presupuesto con «A cotizar» | Se guarda; no cobra ni va a producción | `auditoria_preoperativa` 7, `cierre_v1` B1 |
| 7 | Presupuesto aceptado | Presupuestos → enviar → cobrar → confirmar | Pasa a «confirmado» sin perder renglones | `auditoria_preoperativa` 5, `cierre_v1` B2 |
| 8 | Confirmación con anticipo | Pedido de más de $50.000 con seña del 50 % | Confirmado con saldo; no se entrega hasta saldar | `auditoria_preoperativa` 12 a 14 |
| 9 | Producción y finalización | Producción → En producción → Terminado | Pedido «Listo»; un solo trabajo; sin receta no descuenta | `cierre_v1` B3 a B7 y C1 a C2 |
| 10 | Entrega sin deuda | Pedidos → entregar (retiro) o Entregas (envío) | Con saldo, rechazada; sin saldo, «entregado» | `cierre_v1` B8, `auditoria_preoperativa` 13 y 14 |
| 11 | Consulta de inventario | Inventario → buscar artículo e historial | Stock y movimientos con responsable | `inventario_trazabilidad` |
| 12 | Cierre de caja | Caja → Cerrar mi caja con lo contado | Diferencia 0 o con motivo; egresos mayores que la caja rechazados | `cierre_v1` A2 a A9, `pagos_tarjeta` 4 |

**Además, en el puesto real:**
- **Ticket:** imprimir, cancelar y reimprimir sin cobrar de nuevo (instalación, punto 5).
- **Lector:** escanear un artículo (instalación, punto 6).
- **Simultaneidad:** dos personas cobran el mismo pedido a la vez. El segundo cobro se rechaza o se ajusta al saldo.

## Planilla

| # | Fecha y hora | Quién | Resultado (OK / falla) | Observación |
|---|---|---|---|---|
| 1 | | | | |
| 2 | | | | |
| 3 | | | | |
| 4 | | | | |
| 5 | | | | |
| 6 | | | | |
| 7 | | | | |
| 8 | | | | |
| 9 | | | | |
| 10 | | | | |
| 11 | | | | |
| 12 | | | | |
| Ticket | | | | |
| Lector | | | | |
| Simultaneidad | | | | |

**Criterio:** los 12 casos OK y el ticket y el lector OK. Cualquier falla de dinero o datos es P0: esa operación no se habilita.
