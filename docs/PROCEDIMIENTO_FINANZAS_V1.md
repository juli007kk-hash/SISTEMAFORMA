# SISTEMA FORMA V1 — Procedimiento mínimo seguro: gastos, obligaciones y cuentas por pagar

V1.0 **no tiene** módulo de finanzas: no existen cuentas bancarias, proveedores, vencimientos ni avisos. Mientras tanto se usan dos registros con reglas fijas, uno en el sistema y uno en una planilla. El módulo de finanzas (V1.1) se apoya en la caja individual del Paquete B y podrá importar la planilla.

## 1. Qué va en el sistema y qué va en la planilla

| Movimiento | Dónde | Quién |
|---|---|---|
| Gasto pagado **en efectivo con dinero de la caja** (insumos chicos, envíos, limpieza) | Caja → Egreso, con motivo | Quien tiene su caja abierta |
| **Pago a proveedor** en efectivo desde la caja | Caja → Egreso + fila en la planilla (estado pagado) | Administración |
| **Retiro personal** de efectivo | Caja → Egreso + fila en la planilla | **Solo Julián o Lulú** |
| Gasto, proveedor o retiro pagado por **transferencia o tarjeta** (no sale del cajón) | Solo la planilla | Administración |
| **Obligaciones y cuentas por pagar** (alquiler, servicios, impuestos, facturas a pagar, cuotas) | Planilla, con vencimiento y estado pendiente | Administración |
| Reintegro de una venta anulada con cobros («reintegro pendiente») | Caja → Egreso con «REINTEGRO \| pedido n.º» + fila en la planilla | Solo administración |
| Ingreso de mercadería (stock) | Inventario → Compra (cantidad y costo). El pago va aparte, por las filas anteriores | Administración |

**Nunca** se usa el «Ajuste» de caja para registrar gastos: el ajuste es solo para corregir un error de conteo y siempre lleva su motivo.

## 2. Formato obligatorio del motivo en los egresos de caja

Hasta que existan categorías, el motivo empieza con el **tipo en mayúsculas** y lleva el resto separado por « | »:

```
GASTO | categoría | detalle | comprobante
PROVEEDOR | nombre del proveedor | factura o remito n.º
RETIRO PERSONAL | nombre
REINTEGRO | pedido n.º | motivo
```

Ejemplos: `GASTO | Limpieza | Lavandina y trapos | Ticket 0012-4589` · `PROVEEDOR | Papelera Norte | Factura B 0003-00001234` · `RETIRO PERSONAL | Julián`.

Con este formato, los egresos del informe de caja se pueden separar después por tipo, a mano o al importarlos en V1.1.

## 3. Planilla «Finanzas FORMA»

Plantilla con las columnas exactas: [plantillas/finanzas_v1.csv](plantillas/finanzas_v1.csv). Se abre en Excel o Google Sheets. Una fila por movimiento u obligación:

| Columna | Contenido |
|---|---|
| fecha | Fecha del gasto o de la factura |
| tipo | `GASTO`, `PROVEEDOR`, `RETIRO PERSONAL`, `OBLIGACION` o `REINTEGRO` |
| categoria | Alquiler, Servicios, Impuestos, Insumos, Sueldos, Mantenimiento, Publicidad, Otros |
| proveedor_o_beneficiario | Nombre |
| comprobante | Tipo y número de factura, ticket o recibo |
| importe | Importe total |
| medio | `CAJA` (efectivo del cajón), `BANCO <cuenta>`, `TARJETA <cuál>`, `MERCADO PAGO` |
| estado | `PENDIENTE` o `PAGADO` |
| vencimiento | Para obligaciones y cuentas por pagar |
| pagado_el | Fecha de pago efectivo |
| registrado_en_caja | `SI` si además se cargó como egreso de caja (medio CAJA) |
| responsable | Quién lo registró |
| nota | Libre |

## 4. Rutina

- **Al pagar en efectivo:** egreso en la caja con el formato del punto 2. Si es proveedor, retiro o reintegro, también la fila en la planilla con `registrado_en_caja = SI`.
- **Al recibir una factura o una obligación:** fila con `PENDIENTE` y su vencimiento. Agendar un recordatorio 3 días antes, en el calendario del teléfono, mientras no existan avisos del sistema.
- **Cada lunes (administración):** revisar los `PENDIENTE` que vencen en los próximos 7 días y decidir con qué dinero se pagan.
- **Cierre semanal:**
  1. Cada egreso de caja del informe tiene que tener su fila en la planilla cuando corresponde.
  2. Cada fila `BANCO` tiene que coincidir con el extracto.
  3. Los «reintegro pendiente» de anulaciones tienen que estar resueltos o justificados.
- **Saldo disponible estimado:** efectivo contado al cierre + saldos bancarios − obligaciones `PENDIENTE` de los próximos 30 días. Se calcula en la planilla, fuera del sistema.

## 5. Controles que esto garantiza y lo que todavía no

Garantiza:
- Todo efectivo que sale del cajón tiene motivo y responsable en el sistema.
- Las ventas, cobros y saldos de clientes siguen saliendo del sistema (Informes).
- Las obligaciones tienen vencimiento visible.

Todavía no:
- No hay avisos automáticos.
- No hay control de que la planilla esté completa.
- No se separan cuentas bancarias.
- No hay presupuestos ni proyecciones.
- La vendedora con permiso de caja **técnicamente puede** cargar un egreso con cualquier motivo: el retiro personal limitado a Julián y Lulú es una regla de trabajo hasta el Paquete B, que lo restringe por permiso.
