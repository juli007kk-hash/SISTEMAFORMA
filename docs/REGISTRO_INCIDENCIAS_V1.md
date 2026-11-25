# Registro de incidencias V1.0

**Desde:** 26/11/2026.

**Qué es:** un procedimiento simple, sin módulo nuevo. Se lleva en una planilla compartida con estas columnas, o en un cuaderno junto al mostrador.

## Reglas para todo el personal

1. **No borrar** movimientos, pedidos ni cobros.
2. **No repetir** un cobro cuyo resultado no está claro: primero se busca el pedido en **Pedidos** («Pagado» y «Saldo»).
3. **No alterar datos** para «arreglar» un error: nada de egresos, ajustes ni anulaciones inventados.
4. **Si involucra dinero o seguridad** (cobro dudoso, caja que no cierra, acceso indebido), se avisa a administración **en el momento** y se anota.

## Columnas

| Campo | Qué se escribe |
|---|---|
| N.º | Correlativo (1, 2, 3…) |
| Fecha y hora | Cuándo pasó, no cuándo se anotó |
| Usuario | Quién estaba usando el sistema (nombre, nunca la contraseña) |
| Módulo | Venta rápida, Presupuestos, Pedidos, Caja, Producción, Entregas, Inventario, Catálogo, Impresión, Otro |
| Operación realizada | Qué se estaba haciendo, paso a paso. Número de pedido si existe |
| Resultado esperado | Qué tendría que haber pasado |
| Resultado observado | Qué pasó, con el mensaje textual de la pantalla |
| Captura | Nombre del archivo de la captura (Windows + Shift + S) o «foto en el celular de …» |
| Prioridad | P0, P1 o P2 (tabla de abajo) |
| Estado | Abierta, En revisión, Resuelta o No reproducible |
| Resolución | Qué se hizo, quién y cuándo |

## Prioridades

| Prioridad | Cuándo | Qué se hace |
|---|---|---|
| **P0** | Riesgo de dinero, datos o seguridad: cobro duplicado o perdido, caja que no cierra sin explicación, entrega sin pago, alguien ve lo que no debe, el puesto no puede vender | Se suspende **esa operación** (no todo el sistema), se avisa a Julián en el momento y se usa el talonario si hace falta vender |
| **P1** | Se puede seguir operando con un procedimiento, pero conviene corregirlo pronto | Se anota y se revisa en la semana |
| **P2** | Mejora o comodidad | Se anota para una versión futura |

## Revisión

- **Al cierre de cada día:** administración lee las incidencias abiertas.
- **Una vez por semana:** se pasan las P1 y P2 a la lista de mantenimiento y se envían a Claude las que requieren corrección, con la captura.

## Ejemplo

| N.º | Fecha y hora | Usuario | Módulo | Operación | Esperado | Observado | Captura | Prioridad | Estado | Resolución |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 26/11 10:42 | Vani | Impresión | Venta #41 cobrada, «Imprimir ticket» | Sale el ticket | Chrome mostró «impresora sin conexión» | captura_1042.png | P1 | Resuelta | Impresora sin papel; reimpreso desde Pedidos, sin cobrar de nuevo (Julián, 10:50) |
