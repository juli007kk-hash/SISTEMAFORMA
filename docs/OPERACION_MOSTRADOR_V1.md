# SISTEMA FORMA — Flujo operativo V1.0 de mostrador (venta rápida, cotizador, clientes, tickets)

Estado: **desarrollo local, probado en base local y con servidor simulado (catálogo real de FORMA PRUEBAS, solo lectura).
No aplicado en FORMA PRUEBAS ni publicado.** Migraciones locales nuevas: `20261114120000` (presupuestos) y
`20261114130000` (clientes, códigos, unidad de cobro, tipo operativo y tablero de producción con características).

## Venta rápida (Nueva venta)

- Campo **Código o escáner** siempre a la vista. Un escáner que funciona como teclado escribe el código y Enter;
  si se escanea sin tocar ningún campo, el código igual llega al buscador.
- Búsqueda **exacta** en este orden: código existente vinculado (por ejemplo, de barras) → código de variante (ej. 210101)
  → código maestro (ej. 420106). Si no hay coincidencia exacta, muestra resultados **por nombre**.
- Artículos de precio fijo (folios, plastificado A4, imanes…) se agregan con un escaneo; escanear otra vez suma una unidad.
  Los que necesitan cantidad o características (impresiones por tramo, encuadernados, paquetes) abren el configurador
  con lo escaneado ya elegido.
- Configurador: cada servicio muestra **solo sus opciones**, encadenadas (corrige que Fotos 10x15 quedara «a cotizar» por
  elegir «Polaroid» por defecto). Los paquetes cerrados (50/100 unidades, 50/100 hojas) se eligen como opción.
  Indicaciones para producción por renglón.
- Cobro en un clic («Cobrar total»); el estado pasa solo a Confirmado cuando el pago cubre el anticipo vigente.
- Al crear el pedido: **Imprimir ticket · Orden de producción · Nueva venta** (vuelve al código, sin pasar por el inicio).

## Cotizador de imprenta

Calculadora en impresiones A4, A5, oficio, fotocopias y papeles especiales: archivos × páginas × juegos, con faz.
Ejemplo obligatorio, 3 PDF de 20 páginas:

| Caso | Páginas por juego | Caras impresas | Hojas físicas |
|---|---|---|---|
| Doble faz, 1 juego | 60 | 60 | 30 |
| Doble faz, 2 juegos | 60 | 120 | 60 |
| Simple faz, 1 juego | 60 | 60 | 60 |
| 3 archivos de 21 páginas, doble faz | 63 | 63 | 33 (cada archivo empieza en hoja nueva) |

La cantidad a cobrar sale de la **unidad de cobro** de cada servicio (por cara o por hoja), que define Administración
(Admin → Códigos). **Hoy no está definida** para ningún servicio: la calculadora muestra el desglose y la cantidad se carga
a mano. Precio por tramo con los precios oficiales. Opción «Encuadernar cada juego con espiral» (A4/A5): un renglón por juego
con sus hojas físicas y el precio oficial por tramo de hojas. Todo queda guardado en las características del renglón.

## Clientes recurrentes

- En el pedido: **Cliente frecuente (teléfono o nombre)** → lista con cantidad de compras y última fecha → se elige y completa
  los datos. **Historial** con sus pedidos y **Repetir** (mismos productos y características, **precios vigentes**).
- Sin duplicados: el servidor reutiliza el cliente elegido o el que ya tiene ese teléfono (cualquier formato: +54 9…, 0…);
  no pisa el nombre, completa datos faltantes y actualiza la dirección a la última. Aviso en pantalla si el teléfono ya existe.
- Sin teléfono ni selección se registra un cliente nuevo (no se adivina por nombre).
- Las preventistas conservan su comportamiento actual (sus propios clientes).
- Instagram, email y dirección quedan plegados en «Más datos» (se abren solos al elegir envío).

## Tickets

- **Ticket comercial**: pedido, cliente, renglones con características, envío, recargo, total, pagado, saldo y pagos.
  En presupuestos aclara «No es comprobante de pago».
- **Orden de producción**: número grande, URGENTE, cliente y teléfono, retiro o envío con dirección, cada renglón con
  cantidad, código, características e indicaciones, observaciones y casillas Producido / Controlado / Entregado.
  **Sin importes** (también desde el tablero de Producción, botón «Imprimir orden»).
- Impresión por el diálogo del navegador, con ancho 80 mm o 58 mm (selector en Nueva venta) y botón **Probar ticketera**.
  No se asume impresión directa silenciosa ni ESC/POS.

## Continuidad operativa

- **Borradores** en el dispositivo: «Guardar borrador y atender a otro cliente»; «Borradores (n)» para recuperar o eliminar.
  Recuperar con un pedido en curso guarda primero el actual (no se pierde nada).
- El carrito y los datos del pedido se conservan si se cierra o recarga la página (operación interrumpida).
- Pendiente de pago (Presupuestos) separado de pendiente de producir (Producción, solo con el anticipo cobrado).
- Producción recibe las características, indicaciones y observaciones de cada trabajo.

## Catálogo multirrubro (librería, imprenta, personalización, sublimación, cartelería)

Un solo catálogo y un solo motor de precios (`products` + `product_variants` + `forma_create_order`) para todos los rubros.

| Tipo operativo (Admin → Códigos) | Cómo funciona hoy | Pendiente |
|---|---|---|
| Artículo físico con stock (librería) | Producto de precio fijo; código interno o de barras; venta por escaneo | Descuento directo de stock al vender (hoy el stock se descuenta por recetas de producción) |
| Servicio configurable (impresiones, fotos, plastificados, encuadernados, stickers) | Variantes con atributos y tramos; configurador encadenado | Unidad de cobro por cara/hoja; precios faltantes (ver abajo) |
| Personalizado con producción (sublimación: tazas, remeras, etc.) | Producto + variantes (modelo, talle) + receta de insumos que se descuenta al terminar | Cargar productos, precios, insumos con costo y recetas |
| Por medidas y materiales (vinilos, cartelería, plotter de corte) | «A cotizar» con indicaciones (ya existe: ploteo a medida, señalética) | Fórmula ancho × alto × material (configurador por medidas) |
| Diseño profesional | «A cotizar» o precio fijo por pieza | Definir tarifas |

**Costo, precio y margen:** el costo existe en los insumos (solo administración); el precio en las variantes. El margen
por producto necesita costo por receta (insumos × cantidad) — disponible cuando se carguen recetas con costo.
**Altas desde administración:** hoy Administración edita precios, insumos, recetas, códigos y tipo operativo; **crear categorías,
productos y variantes nuevos requiere un editor de catálogo** (pendiente; hoy se hace con SQL controlado).

## Información comercial que falta (no se inventó)

1. Unidad de cobro de impresiones A4, A5, oficio, fotocopias y papeles especiales: ¿por cara impresa o por hoja física?
   (los precios de doble faz son menores que los de simple: sugiere «por cara», pero lo debe confirmar SOMOS FORMA).
2. Fotocopias A4 de 2 a 9 copias: no hay tramo oficial (existe «1 copia» y «+10»).
3. Encuadernado de más de 400 hojas y oficio: sin precio.
4. Códigos de barras existentes: hay que cargarlos (Admin → Códigos, uno por uno o importando una lista).
5. Sublimación, vinilos y cartelería: productos, precios, insumos y costos.

## Pruebas

`supabase/tests/quotes_inbox.sql` (48) · `supabase/tests/operacion_mostrador.sql` (clientes, códigos, unidad de cobro,
tipo operativo, características en producción, 40 ventas seguidas con reintentos) · regresión completa.
Ejecutar: `C:\FORMA\operacion\16_pruebas_presupuestos.ps1` (base local, todo revertido).
