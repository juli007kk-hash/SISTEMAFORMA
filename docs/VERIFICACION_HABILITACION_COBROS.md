# Verificación de habilitación: cobros, caja, permisos, conexión y pedidos

**Fecha:** 21/11/2026.

**Evidencia usada:**
- La corrida local completa del 21/11 a las 02:41: 487 pruebas aprobadas y 0 fallidas, además de permisos (135), datos propios (49) y entregas (10).
- Una prueba nueva de tarjetas: `supabase/tests/pagos_tarjeta.sql`, 13 de 13.
- La reproducción del doble clic en la pantalla real, con un servidor de simulación local.
- La E2E del servidor en FORMA PRUEBAS del 20/11: 40 de 40.

**Corrección hecha:** commit local `fa837fc` (doble clic en el cobro).

| # | Control | Resultado | Prueba o evidencia | Restricción operativa | Corrección |
|---|---|---|---|---|---|
| **1** | **PAGOS** | | | | |
| 1.1 | Efectivo, transferencia y QR | Aprobado | Caja: «Cobro en efectivo… entra en su turno», «Transferencia… NO suma efectivo», «QR… tampoco». POS: casos 501 (efectivo), 502 (transferencia) y 504 (QR) | — | — |
| 1.2 | Tarjeta de débito y crédito | Aprobado | `pagos_tarjeta` 13/13: cobro total con débito, seña con crédito, combinado, reintento, cierre, reintegro | — | — |
| 1.3 | Pagos parciales y combinados | Aprobado | Seña del 50 % ($70.000 → $35.000) · «Cobro combinado 3.000 + 4.390» · combinado de 3 medios · «Cobrar por encima del saldo: rechazado» | — | — |
| 1.4 | Pago registrado vs. pago verificado | Aprobado con restricción | Transferencia y QR exigen la casilla «Verifiqué que el dinero está ACREDITADO». Sin acreditación, el pedido se guarda sin cobrar y se cobra después («Pago tardío verificado») | **El servidor no puede comprobar el banco.** Un cobro registrado equivale a una acreditación declarada por quien cobra (queda su nombre y su turno). Transferencia, QR o tarjeta se registran solo después de verlos acreditados en la cuenta o la terminal | Ninguna obligatoria. Procedimiento: conciliación diaria (ver 2.4) |
| 1.5 | Reintentos y duplicados (servidor) | Aprobado | «Reintento con la misma clave: no duplica pedido ni cobro» · «Reintento del mismo cobro combinado: no duplica» · «40 pedidos (los reintentos no duplican)» · tarjeta: «Reintento… no duplica» | — | — |
| 1.6 | Doble clic en «Confirmar cobro» (pantalla) | **Aprobado tras la corrección** | **Antes:** 3 clics rápidos generaban **3 pedidos cobrados de $800**. **Después** (`fa837fc`): 1 pedido y el botón bloqueado en «Registrando…». Mismo arreglo en «Crear pedido» del carrito anterior (revisión de código, mismo patrón). Saldo, presupuestos, movimientos de caja y reintegros ya estaban protegidos | **La versión publicada hoy en FORMA PRUEBAS todavía tiene el defecto.** No usar dinero real antes de publicar `fa837fc` | Publicar `fa837fc`, que va junto con las migraciones pendientes |
| 1.7 | Anulaciones y devoluciones | Aprobado | Paquete A: solo administración anula lo cobrado; el reintegro de dinero no es automático («reintegro pendiente»); el stock se repone una vez. Caja: reintegro parcial y por transferencia. Tarjeta: reintegro por débito sin tocar efectivo | Los reintegros los registra administración | — |
| 1.8 | Saldos correctos | Aprobado | «Saldo del pedido: 10.000 − 7.000 = 3.000» · «Ningún pedido… con cobro mayor al total ni saldo negativo» (POS y tarjeta) | — | — |
| **2** | **CAJA** | | | | |
| 2.1 | Pago ↔ empleado ↔ turno | Aprobado | «Cada cobro entra al turno de quien cobra» · «Turno capturado de otra persona: rechazado» · «Ningún pago del local quedó sin turno» | — | — |
| 2.2 | Apertura y cierre | Aprobado | Una caja por persona; sin permiso de caja no se abre ni se cobra; no se cierra con un traspaso pendiente; cierre forzado de una caja olvidada solo por administración y con motivo | — | — |
| 2.3 | Diferencias | Aprobado | «Cerrar con diferencia sin motivo: rechazado» · «Con motivo… pendiente de revisión» · «Lulú revisa el cierre: queda quién y cuándo» | — | — |
| 2.4 | Conciliación por medio de pago | Aprobado con restricción | Informe del día por medio (Admin → Informes): débito 6.500, crédito 4.500, efectivo 2.000. Por empleado: efectivo y «otros medios» | El informe por empleado agrupa transferencia, QR y tarjetas como «otros». **Cada día:** comparar el informe por medio con el extracto del banco (transferencia y QR) y con el cierre de la terminal (tarjetas) | P1: detalle por medio y por empleado |
| 2.5 | Cajas individuales con efectivo físico compartido | Aprobado con restricción | Traspasos entre cajas con confirmación de quien recibe; «Traspasar más que el efectivo esperado: rechazado»; varias cajas abiertas a la vez | Si comparten un cajón, cada persona cuenta su parte al cerrar, o se usa un traspaso al cambiar de turno. Lo que el sistema separa es la responsabilidad, no el cajón | — |
| **3** | **PERMISOS** (servidor y base, no solo botones) | | | | |
| 3.1 | Vani: ventas con caja | Aprobado | Vendedora con permiso de caja: abre la suya, cobra, registra egresos propios. **No:** anula lo cobrado, reintegra, revisa cierres, ve el informe de cajas, ve cajas ajenas, cambia precios ni catálogo | Activar en Equipo «Ventas» con caja habilitada | — |
| 3.2 | Julián y Lulú: administración | Aprobado | Pruebas de administración: anulación, reintegros, revisión de cierres, catálogo, inventario, informes | — | — |
| 3.3 | Control en servidor y base de datos | Aprobado | Permisos por módulo: 135 controles (114 denegados y 21 permitidos) sobre funciones y tablas; datos propios: 49. Cada función de administración verifica el rol en el servidor | — | — |
| 3.4 | Costos y cambios administrativos protegidos | Aprobado | La columna de costo no se puede leer con sesión de usuario (permiso de columna). Inventario, historial de costos y catálogo de administración: solo administración («Ventas no consulta el historial ni los costos»). Sin sesión no se accede a ningún dato administrativo | — | — |
| **4** | **CONEXIÓN E INTEGRIDAD** | | | | |
| 4.1 | Corte durante la venta o el cobro | Aprobado con restricción | El pedido queda guardado en el equipo con su clave y se reenvía sin duplicar. La pantalla avisa: «No está cobrado en el sistema ni entregado hasta que se envíe». Si el turno se cerró antes de sincronizar, el servidor lo rechaza y no lo imputa a otro turno | Ver «Operación sin conexión» abajo | — |
| 4.2 | Doble clic en Confirmar | Aprobado tras la corrección | Ver 1.6 | Publicar `fa837fc` | Hecha |
| 4.3 | Reintento después de un error | Aprobado | Un precio rechazado restaura el pedido en pantalla (PRICE_CHANGED). Un reintento con la misma clave no duplica. Si el servidor no responde, no deja cobrar sin precio oficial | — | — |
| 4.4 | Dos empleados al mismo tiempo | Aprobado | El cobro bloquea la fila del pedido y vuelve a controlar el saldo dentro de la misma operación, con una clave por intento. Prueba intercalada: «Cobro intercalado de Lulú… entra en el turno de Lulú» y cobro por encima del saldo rechazado | — | — |
| 4.5 | Refresco o cierre accidental | Aprobado | El pedido en armado y los trabajos pausados se conservan por usuario y por equipo (prueba guiada del 18/11). Lo que se envió sin respuesta queda en la cola del equipo | Las pausas viven en el equipo donde se hicieron | — |
| **5** | **PEDIDOS Y PRODUCCIÓN** | | | | |
| 5.1 | Bloqueos por pago y saldo | Aprobado | «Por debajo de la seña mínima el servidor no confirma» · «Producción recibe solo los confirmados y pagados» · no se cobra un pedido anulado | — | — |
| 5.2 | Transiciones de estado | Aprobado | «Un pedido con producción NO se puede marcar entregado antes de producirlo» · «Un pedido entregado no se anula» · transiciones directas bloqueadas | — | — |
| 5.3 | Stock y consumo único de recetas | Aprobado | Stock: una baja por renglón y reposición única al anular (conciliación en 0). Recetas: aplicadas una vez, sin duplicar al reabrir; encuadernados por copia (19/19) | Las recetas se activan solo con el insumo contado | — |
| 5.4 | Entrega sin deuda | Aprobado | «Entrega con saldo bloqueada» (entregas) · la regla vale para todos, incluida administración | **No existe entrega a crédito autorizada.** Si hace falta, solo se entrega cuando el saldo está cobrado | P1, si el negocio necesita cuenta corriente de clientes |

## Operación sin conexión

**No hay operación sin conexión completa.** Sin internet:
- el sistema no puede verificar el precio oficial ni el stock;
- no puede confirmar la caja;
- el pedido queda solo en ese equipo hasta que vuelva la conexión.

**Procedimiento de contingencia (obligatorio):**
1. Si se corta internet, **no registrar cobros en el sistema**. Usar el talonario manual numerado: fecha, cliente, detalle, importe, medio de pago y quién cobró.
2. Transferencias y QR: verificar la acreditación en el celular del local.
3. Al volver la conexión, cargar cada venta del talonario con su medio de pago, en la caja de quien cobró, **antes de cerrar la caja**.
4. Si un equipo muestra «Pedido guardado en este equipo», tocar **Sincronizar** y confirmar que aparece en Pedidos antes de cerrar la caja. Si no se puede enviar, avisar a administración: no cargarlo otra vez.

## Decisión

### APTO CON RESTRICCIONES

Para registrar dinero real tienen que cumplirse las tres condiciones:
1. **Publicar la corrección del doble clic (`fa837fc`)** junto con las migraciones pendientes. La versión publicada hoy puede duplicar un cobro con doble clic.
2. **Procedimiento de contingencia manual** para cortes de conexión, en lugar de cobrar sin conexión en el sistema.
3. **Conciliación diaria por medio de pago** contra el banco y la terminal, y registrar transferencias, QR y tarjetas **solo ya acreditadas**.

Lo demás está comprobado y no requiere correcciones. Mejoras para después (P1):
- detalle por medio de pago en el informe por empleado;
- entrega a crédito autorizada, si se necesita.
