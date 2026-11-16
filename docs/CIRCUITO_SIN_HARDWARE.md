# SISTEMA FORMA — Circuito operativo sin hardware (FORMA PRUEBAS)

Objetivo: validar con datos reales del piloto todo lo que no depende de la ticketera ni del lector.
Base: FORMA PRUEBAS. Respaldo previo restaurado: `forma_pruebas_20261116_1358.dump` (se toma uno nuevo si hubo cambios).
Lo ejecuta Claude desde el panel del navegador con la sesión de **Admin** (Julián inicia sesión; Claude no ve contraseñas).

## Registros ficticios persistentes que se crean (requieren autorización)

Todos identificados «PRUEBA E2E». Quedan como historial en FORMA PRUEBAS (no se borran; FORMA PRODUCCIÓN nace limpia).

| # | Registro | Detalle |
|---|---|---|
| 1 | Cliente | `PRUEBA E2E Cliente Sin Hardware`, teléfono `0000000002` |
| 2 | Turno de caja | Apertura con efectivo inicial ficticio **10.000**; cierre al final con el esperado |
| 3 | Pedido A (imprenta) | Impresiones A4 B/N doble faz, 3 archivos × 20 páginas = 60 caras (precio oficial del tramo) + espiral A4 30 hojas (precio oficial). Presupuesto → cobro ficticio en efectivo del total → habilitado → Producción → terminado → retirado |
| 4 | Ítem de inventario | `PRUEBA E2E Folio (inventario)`, unidad `unidades`, stock inicial ficticio **10** |
| 5 | Vínculo temporal | Folio A4 (420106) como «Artículo físico con stock» vinculado al ítem del punto 4; al final se desvincula y vuelve a «sin definir» |
| 6 | Pedido B (librería) | Venta de 3 Folio A4 escribiendo `420106`, cobrada en efectivo → queda «Listo» sin Producción → entregado |
| 7 | Devolución | 1 folio del pedido B (repone stock: 10 → 7 → 8) |
| 8 | Ítem de inventario | Se desactiva al terminar |

No se crean usuarios, no se cambian precios ni stock real, no se toca FORMA PEDIDOS.

## Verificaciones

- Presupuesto en la bandeja con cotización por cara y espiral; no entra a Producción sin cobro.
- Cobro registrado en la caja abierta; al habilitar, Producción recibe 2 trabajos con características.
- Al terminar, el pedido queda «Listo» y se retira (entregado, saldo $0).
- Código `420106` encuentra el folio; venta confirmada descuenta 3 (10 → 7) una sola vez; sin trabajo de Producción.
- Devolución repone 1; historial del ítem: stock inicial, venta, devolución.
- Caja: efectivo esperado = 10.000 + cobros en efectivo; cierre con diferencia $0.
- Informes del día: venta total y cobrado coinciden con los dos pedidos; presupuestos sin cobro aparte.
