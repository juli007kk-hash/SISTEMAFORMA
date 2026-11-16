# SISTEMA FORMA — Prueba integral en el local (flujo operativo V1.0)

Dónde: computadora del local, Chrome, https://piloto-20261106.sistemaforma.pages.dev · base FORMA PRUEBAS.
Duración estimada: 40 minutos. Todo con datos ficticios **PRUEBA E2E**; los importes salen de los precios oficiales y no
son dinero real. Antes y después: control de solo lectura `C:\FORMA\operacion\9_control_e2e.ps1` (etiquetas `antes` y `final`).

## Cuentas

| Quién | Cuenta | Estado |
|---|---|---|
| Ventas (Vani en la prueba) | PRUEBA E2E Ventas | Activa |
| Caja, producción e informes | Admin (Julián) | Activa |
| Reparto (opcional) | PRUEBA E2E Reparto | **No existe**: sin ella la entrega se prueba como retiro en el local |

Conviene usar dos ventanas de Chrome: una normal con Admin y otra de incógnito con Ventas.

## 0. Preparación del equipo (Admin, 10 min)

| # | Acción | Esperado |
|---|---|---|
| 0.1 | Chrome: permitir ventanas emergentes para el sitio (ícono de la barra de direcciones) | Los tickets se abren para imprimir |
| 0.2 | Ticketera **Ethernet**: debe estar instalada como impresora de Windows (Configuración → Impresoras; con el driver del fabricante o por IP). Elegirla en el diálogo de impresión de Chrome: márgenes «Ninguno», escala 100 % | Aparece en la lista de impresoras de Chrome. Si no aparece, el sistema no puede imprimir en ella (no hay impresión directa por red) |
| 0.3 | Nueva venta → elegir **Ticket 80 mm** o **58 mm** → **Probar ticketera** | El texto entra completo, sin cortes ni hoja A4 en blanco. Si sale cortado, probar el otro ancho |
| 0.4 | Escáner en modo teclado con Enter al final (configuración de fábrica habitual) | — |
| 0.5 | Admin → **Códigos** → vincular 2 códigos de barras reales de librería a sus códigos internos (ej. un folio → `420106`) | «Código vinculado» y aparecen en la lista |
| 0.6 | Nueva venta → sin tocar ningún campo, escanear uno de esos códigos | Se agrega el artículo al pedido y aparece el aviso «Agregado». Escanear otra vez suma una unidad. **Vaciar el pedido después** |
| 0.7 | Ejecutar el control `antes` | 0 cajas abiertas |

## 1. Presupuesto de WhatsApp (Ventas)

| # | Acción | Esperado |
|---|---|---|
| 1.1 | Nueva venta → Impresiones A4 → B/N, doble faz → calculadora: 3 archivos, 20 páginas, 1 juego; marcar «Encuadernar cada juego» | 60 caras impresas, 30 hojas físicas; se cobran 60 caras con el precio oficial del tramo |
| 1.2 | Indicaciones: `PRUEBA E2E - no producir` → Agregar | En el pedido: impresión + 1 espiral de 30 hojas |
| 1.3 | Pedido → cliente `PRUEBA E2E Cliente Local`, teléfono `0000000001`, Estado **Presupuesto**, pagado 0 → Crear pedido | Pedido creado; ofrece Ticket / Orden / Nueva venta |
| 1.4 | Presupuestos | Figura «En preparación», con importe y vencimiento |
| 1.5 | Copiar mensaje (pegarlo en un bloc de notas, **no enviarlo**) → Marcar enviado → Cliente aceptó | Etiquetas: «Enviado» → «Confirmado · pendiente de pago» |
| 1.6 | Producción | **No** aparece (falta el cobro) |

## 2. Caja y cobro verificado

| # | Quién | Acción | Esperado |
|---|---|---|---|
| 2.1 | Admin | Caja → Abrir caja con efectivo inicial **10.000** | Caja abierta |
| 2.2 | Ventas | Presupuestos → en el presupuesto: importe = total, Efectivo → Registrar cobro → confirmar «pago acreditado» | «Cobro registrado… ya podés habilitarlo» |
| 2.3 | Ventas | Habilitar para producción | Sale de Presupuestos; pasa a Pedidos «confirmado» |
| 2.4 | Admin | Caja | El cobro figura en efectivo; efectivo esperado = 10.000 + total |

## 3. Producción con características

| # | Acción | Esperado |
|---|---|---|
| 3.1 | Producción (Admin o Ventas) | Trabajos del pedido con Faz, Color, Archivos, Páginas, Caras, **Hojas físicas** e indicaciones |
| 3.2 | **Imprimir orden** | Orden en la ticketera: número grande, cliente, retiro, renglones con características, **sin importes** |
| 3.3 | Cada trabajo: En producción → Guardar; Terminado → Guardar | El pedido pasa a «Listo» |

## 4. Venta rápida consecutiva y cliente frecuente (Ventas)

| # | Acción | Esperado |
|---|---|---|
| 4.1 | Nueva venta → escanear el código vinculado dos veces → escribir `420107` + Enter | Folio × 2 y Plastificado A4 en el pedido |
| 4.2 | Pedido → «Cliente frecuente»: escribir `0000000001` | Aparece PRUEBA E2E Cliente Local con 1 compra → elegirlo |
| 4.3 | Historial | Muestra el pedido anterior con «Repetir» (no hace falta repetirlo) |
| 4.4 | Cobrar total → Crear pedido | Estado Confirmado; **no** crea otro cliente |
| 4.5 | Imprimir ticket | Ticket comercial con productos, total, pagado y saldo $0 |
| 4.6 | Nueva venta | Vuelve al campo de código, listo para el próximo cliente |

## 4b. Stock de artículo físico (requiere la migración `20261116120000` aplicada)

Se usa un ítem de inventario **ficticio** para no alterar existencias reales; el vínculo se quita al terminar.

| # | Quién | Acción | Esperado |
|---|---|---|---|
| 4b.1 | Admin | Inventario y stock → Nuevo insumo `PRUEBA E2E Folio (inventario)`, unidad `unidades`, stock inicial **10** | Stock 10 |
| 4b.2 | Admin | Admin → Códigos → Tipo operativo: Folio A4 = «Artículo físico con stock» → Stock de artículos físicos: vincular Folio A4 al ítem PRUEBA E2E, 1 por venta | «Vinculado»; stock actual 10 |
| 4b.3 | Ventas | Nueva venta → escanear el Folio 3 veces | Aviso con stock 10 |
| 4b.4 | Ventas | Pedido → cliente PRUEBA E2E Cliente Local → **Presupuesto** (pagado 0) → Crear | Stock sigue en **10** (un presupuesto no descuenta) |
| 4b.5 | Ventas | Nueva venta → 3 folios → Cobrar total → Crear | Stock **7** (descuenta al confirmar la venta cobrada) |
| 4b.6 | Ventas | Repetir el envío (doble clic en Crear) | Un solo pedido; stock sigue en 7 |
| 4b.7 | Ventas | Pedidos → ese pedido → Cancelar pedido | Stock **10** (anulación); en el historial del ítem figuran «Venta −3» y «Anulación de venta +3» |
| 4b.8 | Ventas | Nueva venta → 11 folios → Cobrar total → Crear | Rechazado: «No hay stock suficiente…»; el carrito se conserva. Vaciarlo |
| 4b.9 | Ventas | Vender 2 folios cobrados | Stock 8; el pedido queda **«Listo» sin pasar por Producción** (no aparece en el tablero) |
| 4b.10 | Ventas | Pedido mixto: 1 folio + Plastificado A4, cobrado | Stock 7; en Producción aparece **solo el plastificado**; al terminarlo, el pedido queda «Listo» |
| 4b.11 | Ventas + Admin | Marcar entregado el pedido de 4b.9; Admin → detalle → Devolución de artículos: 1 | Stock 7 → 8 tras la devolución |
| 4b.12 | Admin | Desvincular el Folio A4 y volver su tipo a «Sin definir»; desactivar el ítem PRUEBA E2E | Las ventas reales del folio no descuentan hasta cargar el conteo real |

## 5. Borrador y operación interrumpida (Ventas)

| # | Acción | Esperado |
|---|---|---|
| 5.1 | Agregar cualquier producto → Pedido → nombre `PRUEBA E2E Borrador` → Guardar borrador y atender a otro cliente | Pedido vacío; «Borradores (1)» |
| 5.2 | Agregar otro producto y recargar la página (F5) | El pedido en curso sigue ahí |
| 5.3 | Borradores → Recuperar | Vuelve el borrador; el pedido que estaba en curso queda guardado como borrador |
| 5.4 | Eliminar ambos borradores y vaciar el pedido | «Borradores (0)» |

## 6. Entrega, cierre e informes

| # | Quién | Acción | Esperado |
|---|---|---|---|
| 6.1 | Ventas | Pedidos → pedido del punto 1 (Listo) → Estado «entregado» → Guardar | Entregado (saldo $0) |
| 6.2 | Admin | Caja → Cerrar contando exactamente el efectivo esperado | Diferencia $0; caja cerrada |
| 6.3 | Admin | Admin → Informes (hoy) | Venta total y cobrado = los dos pedidos; presupuestos sin cobro aparte |
| 6.4 | — | Control `final` | 0 cajas abiertas; pedidos PRUEBA E2E entregado/confirmado |

Si un paso falla: anotar número, mensaje exacto y captura; no corregir datos a mano. Los pedidos PRUEBA E2E quedan como
registro de prueba en FORMA PRUEBAS (no se borran).

## Qué confirma esta prueba que no se pudo probar sin el local

Escáner físico, ticketera real (ancho, corte, márgenes), uso en la pantalla de la computadora del negocio con el menú lateral,
y el circuito completo con dos personas en simultáneo.
