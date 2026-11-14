# SISTEMA FORMA — Prueba E2E única de cierre del piloto V2

Vista previa https://piloto-20261106.sistemaforma.pages.dev · base FORMA PRUEBAS · un solo pedido ficticio · sin dinero real.
Antes de empezar y al terminar se ejecuta el control de solo lectura `C:\FORMA\operacion\9_control_e2e.ps1` (etiquetas `antes` y `final`).

## Datos ficticios

- Cliente: **PRUEBA E2E Cliente Cierre V2** · teléfono `0000000000` · dirección `PRUEBA E2E - sin dirección real`.
- Producto: cualquiera del catálogo, con precio oficial (no se cambian precios), en cantidad suficiente para que el total
  **supere $50.000**. Así el anticipo exigido es el 50 % y queda un saldo para probar el cobro y el bloqueo de entrega.
- Tipo de entrega: **envío a domicilio** (para que aparezca en Entregas). El costo de envío se deja como lo propone el sistema.
- En observaciones: `PRUEBA E2E - no producir`.

## Cuentas

| Paso | Cuenta | ¿Existe? |
|---|---|---|
| Venta, anticipo, saldo, asignación | PRUEBA E2E Ventas (vendedora) | Sí, activa |
| Abrir y cerrar caja | Admin (Julián), o PRUEBA E2E Ventas con «Habilitar caja» | Admin sí; habilitar caja requiere autorización |
| Producción | Admin (o Ventas: puede actualizar el tablero) | Sí |
| Confirmar entrega | Repartidor | **No hay cuenta de reparto.** Sin ella, la entrega la confirma Admin o Ventas asignándose a sí mismos |
| Informes | Admin | Sí |

Cuenta temporal recomendada (requiere autorización, no se crea sin ella): **PRUEBA E2E Reparto**, rol Repartidor, con un correo
propio del negocio. Es la única forma de ver la pantalla real de reparto. Al terminar se desactiva.

## Procedimiento

| # | Quién | Acción | Esperado |
|---|---|---|---|
| 1 | Claude/Julián | Control `antes` | 0 cajas abiertas; sin pedidos PRUEBA E2E abiertos |
| 2 | Caja | Caja → Abrir caja con efectivo inicial **10.000** | Caja abierta; Inicio la muestra abierta |
| 3 | Ventas | Nueva venta → producto → cliente ficticio → envío → generar pedido | Pedido creado; aparece en Pedidos e Inicio |
| 4 | Ventas | Intentar confirmar sin anticipo | Rechazado o queda esperando confirmación |
| 5 | Ventas | Registrar anticipo del **50 %** en **efectivo** | Pedido confirmado; saldo = 50 %; el cobro aparece en Caja |
| 6 | Producción | Producción → trabajo del pedido → En producción → Terminado | Pedido pasa a «Listo» |
| 7 | Ventas | Entregas → asignar responsable y dirección → guardar | Entrega «Asignada» |
| 8 | Reparto | Marcar «En reparto», luego intentar «Entregado» | Rechazado: «El pedido tiene saldo pendiente» |
| 9 | Ventas | Cobrar el saldo (transferencia) | Saldo $0 |
| 10 | Reparto | «Entregado» con nombre de quien recibe | Pedido «Entregado» con fecha |
| 11 | Caja | Ver Caja: efectivo esperado = 10.000 + anticipo | Coincide; la transferencia figura aparte |
| 12 | Caja | Cerrar caja contando exactamente el esperado | Diferencia $0; caja cerrada |
| 13 | Admin | Admin → Informes del día | Cobrado = anticipo + saldo; pedido entregado sin saldo |
| 14 | Claude/Julián | Control `final` | 0 cajas abiertas; pedido PRUEBA E2E entregado, saldo 0 |

Si un paso falla: anotar el número, el mensaje exacto y detenerse. No corregir datos a mano.

## Limpieza

El pedido queda como registro de prueba identificado (no se borran pedidos ni pagos). Si se autoriza una cuenta de reparto
temporal, se desactiva al terminar. Si se habilitó caja a PRUEBA E2E Ventas, se quita al terminar.

## Comprobaciones visuales (Julián)

**Computadora (pantalla ancha):**
1. Menú lateral a la izquierda con Inicio, Nueva venta, Pedidos y demás; nada superpuesto.
2. Inicio: tarjetas legibles, números alineados, colores de marca (fucsia, negro, amarillo) y tipografía Montserrat.
3. Nueva venta: catálogo, configurador y pedido en curso cómodos de usar con mouse.
4. Pedidos: el detalle abre y se cierra bien; los estados se distinguen.
5. Caja y Admin → Usuarios: botones claros; «Desactivada» en las cuentas inactivas.

**Celular:**
1. Barra inferior: todas las secciones accesibles deslizando; ningún botón cortado.
2. Encabezado sin amontonarse; el saludo entra en una línea.
3. Nueva venta: elegir producto, cantidad y cliente con el pulgar, sin zoom.
4. Pedido sin conexión (modo avión): se guarda y se envía una sola vez al volver la señal.
5. Recuperar contraseña desde el celular: el enlace abre la pantalla de nueva contraseña.
