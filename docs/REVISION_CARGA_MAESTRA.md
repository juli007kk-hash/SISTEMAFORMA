# Preparación para la carga maestra: revisión de la administración permanente

**Fecha:** 20/11/2026.
**Alcance:** revisión del código vigente en FORMA PRUEBAS (migraciones hasta 20261118140000, `catalogo.js`, `inventory.js`, `recipes.js`, `operacion.js` y `pos.js`).
**Qué no se hizo:** no se ejecutó ninguna carga, ni se modificaron datos o código, ni se publicó nada.

## 1. Qué ya funciona y está comprobado

| Área | Cómo funciona | Comprobado en |
|---|---|---|
| Alta, edición, activación y desactivación de productos, variantes y categorías | Desde pantalla (Admin → Catálogo), solo administración. **Nada se borra**: desactivar oculta el producto para vender y conserva pedidos e historial | Suite `catalogo_admin` (35), pantalla en FORMA PRUEBAS |
| Códigos únicos | El código interno de producto, el de variante y el código de barras no se pueden repetir entre sí; la base lo controla. Las categorías tampoco se repiten por nombre | Suite catálogo |
| Sinónimos, unidad de cobro, tipo operativo, destacado, imagen y descripción | Se editan en la ficha del producto | Pantalla |
| Tramos y paquetes | No admite tramos superpuestos. Un paquete se cobra una sola vez. El servidor valida cada precio | Motor de precios (30) y E2E 40/40 |
| Historial de precios | Cada cambio de precio queda registrado automáticamente. Los pedidos guardan su propio precio | Suite catálogo |
| Importación de artículos | Vista previa completa, códigos existentes o repetidos rechazados, errores de formato por fila, botón de confirmación, informe de resultado. Si se repite, no duplica: las filas ya cargadas aparecen como «DUPLICADO» | Suite catálogo |
| Stock de artículos físicos | El stock baja al confirmar la venta, una sola vez por renglón. Se repone al anular. Devoluciones parciales sin superar lo vendido | Stock (42) y E2E |
| Movimientos de inventario | Entrada y salida con motivo: compra, stock inicial, consumo, devolución, merma o corrección. No se permite stock negativo. Los movimientos no se borran | Pantalla de inventario y auditoría |
| Separación entre stock y recetas | Un producto descuenta stock directo **o** consume insumos por receta, nunca las dos cosas | Reglas en la base |
| Recetas | Desde pantalla (Admin → Recetas de insumos), por producto o variante. Consumen por unidad vendida o por hoja física. Se aplican **una sola vez**, al terminar el trabajo, y se resta lo consumido a mano. Queda una constancia de lo consumido | Suites de producción |
| Auditoría | Conciliación de inventario y de ventas con stock (saldos negativos, consumos mal vinculados, operaciones repetidas) | Pantalla de inventario |

## 2. Existe, pero hay que completarlo o verificarlo

| Tema | Situación | Prioridad | Se resuelve con |
|---|---|---|---|
| **Receta de encuadernados (espiral y wire-o)** | El puesto guarda en esos renglones la cantidad de **hojas** de cada copia (por ejemplo 19), y una receta «por unidad» multiplica por esa cantidad: consumiría 19 espirales en lugar de 1. Además, si la receta pide más stock del que hay, **no deja terminar el trabajo** | **P0 si se cargan recetas de encuadernado**; si no, P1 | Corrección técnica pequeña: una migración nueva que tome 1 por renglón en productos que se cobran por medida. Hasta entonces, **no cargar recetas de espiral ni de wire-o** |
| **Recetas con insumos sin stock contado** | Si un insumo tiene una receta activa y su stock está en 0 o mal contado, producción no puede terminar el trabajo | **P0 operativo** | Regla de carga: una receta se activa recién cuando su insumo tiene el conteo real cargado |
| Importación solo para artículos de precio fijo (stock o servicio simple) | No importa variantes, tramos, descripciones, imágenes ni unidad de cobro. Los servicios configurables (impresiones, fotos, stickers, etc.) no entran por planilla | P1 | Para la carga inicial: un script de datos con vista previa y aprobación, armado a partir de la planilla aprobada, igual que el catálogo vivo de FORMA PRUEBAS. No es una función nueva |
| Importación sin modificaciones | Solo da altas. Un código existente se rechaza; no se distinguen los artículos «a modificar» de los «sin cambios» | P1 | La carga inicial no lo necesita: en una base limpia todo es alta. Después, los cambios se hacen en pantalla. Que la planilla también modifique sería una función nueva para más adelante |
| Lectura de la planilla | Si el separador es la coma, un nombre con coma se corta | P2 | Pegar directamente desde Excel, que usa tabulación, o usar «;» |
| Historial de inventario | Muestra fecha, motivo y cantidad (últimos 30). **No muestra quién lo hizo** (se guarda, pero la pantalla no lo lee) ni permite una observación | P1 | Corrección técnica pequeña |
| Corrección de diferencias «con autorización» | Solo administración puede ajustar, pero no hay doble aprobación | P2 | Por ahora es suficiente: solo Julián y Lulú son administradoras |
| Historial de precios | Se registra, pero no hay pantalla para consultarlo | P2 | Pantalla de consulta, más adelante |
| Informes | Ventas, cobros por medio, 10 productos más vendidos, diferencias de caja, producción y stock bajo mínimo. **No calcula rentabilidad ni valoriza el stock** | P1 para rentabilidad | Requiere costos confiables (ver 3) |
| Stock por variante | Se puede vincular desde Operación, pero el alta rápida y la importación crean un artículo por producto | P2 | Configuración: cada artículo físico (cada color o modelo) es un producto propio con su código |

## 3. Qué falta realmente

| Falta | ¿Indispensable para operar? | Prioridad |
|---|---|---|
| **Proveedores, compras y recepción como comprobantes** (proveedor, factura, costo por compra) | **No.** La entrada «Compra / reposición» es una operación normal, no un ajuste manual. Lo que se pierde es la trazabilidad de a quién y a cuánto se compró | P1 |
| **Historial de costos**, costo promedio o costo por compra | El costo es uno solo por insumo y se pisa al editarlo. Sin esto no hay rentabilidad confiable | P1 |
| **Actualización masiva de precios** (por ejemplo +10 % por categoría) | Hoy se cambia variante por variante. Con inflación es una carga operativa real | P1 |
| Conversión de unidades de compra y de consumo (resma ↔ hoja) | No: se resuelve cargando el insumo en la unidad de consumo (hoja) y anotando 500 por resma | P2 |
| Ubicaciones de stock | No (un solo local) | P2 |
| Desperdicio como dato separado en la receta | No: se incluye en la cantidad, por ejemplo 1,05 hojas por hoja impresa. Conviene anotar el porcentaje en la planilla | P2 |
| Plazo de entrega, restricciones y disponibilidad pública para la web | No para el uso interno | P2 |

## 4. Qué impide hoy la carga inicial definitiva

Por el sistema, **nada técnico impide cargar el catálogo y el stock.** Lo que falta:

1. **Decisiones comerciales** (sección 8).
2. **Conteo físico** de artículos y de los insumos que se vayan a controlar. Lo ideal es hacerlo **antes** de la carga, para que el stock entre una sola vez con el alta. Si se cuenta después, hay que registrar «Stock inicial» artículo por artículo: no hay carga masiva de conteos.
3. **La planilla maestra aprobada**, fila por fila.
4. **Autorización para crear FORMA PRODUCCIÓN**, una base limpia sin las operaciones ficticias del piloto.
5. **Antes de cargar recetas de encuadernado:** corregir el consumo de espiral y wire-o (sección 2).

## 5. Qué se resuelve con configuración y datos

- **Discontinuados:** en FORMA PRODUCCIÓN no se cargan los productos B y C. Quedan en la planilla, marcados y sin migrar. Así no hacen falta estados nuevos ni hay riesgo de duplicarlos. Si un producto ya cargado se deja de vender, se desactiva y su historial queda.
- **Sin duplicados:** código interno obligatorio para todo, y una sola fila por artículo en la planilla. La vista previa rechaza los códigos repetidos. Los nombres parecidos no se detectan solos: hay que revisarlos en la planilla.
- **Insumos internos:** son ítems de inventario, no productos. Nunca aparecen en Venta rápida.
- **Servicios sin stock físico:** tipo «servicio» y sin vínculo de stock. Consumen insumos solo si tienen receta.
- **Desperdicio:** incluido en la cantidad de la receta.
- **Unidades:** cada insumo en su unidad de consumo.
- **Rentabilidad mínima:** cargar el costo de cada artículo físico solo cuando se conozca. Si no, se deja vacío.

## 6. Qué requiere corrección técnica (no se hizo)

1. **Consumo de recetas en productos cobrados por medida** (espiral, wire-o). P0 condicional.
2. **El historial de inventario muestra quién hizo cada movimiento y permite una observación.** P1.
3. **Script de carga inicial del catálogo de servicios** desde la planilla aprobada, con vista previa y controles, siguiendo el mismo procedimiento del despliegue. Es preparación de datos, no una función nueva.

## 7. Qué puede quedar para próximas versiones

Son P1 y P2:
- proveedores y compras con comprobante;
- historial de costos y rentabilidad;
- aumento masivo de precios;
- importación que también modifique;
- pantalla de historial de precios;
- ubicaciones y conversión de unidades;
- campos y consulta pública para la web y los agentes.

## 8. Preparación para la web y los agentes

**Qué existe hoy:**
- Cualquier visitante sin sesión puede **leer** las categorías, productos y variantes **activos** (lo permite la base).
- Los costos no son visibles: están en inventario, que solo ve administración.
- La consulta de precio oficial (`forma_price_quote`) exige sesión.

**Qué conviene dejar en la planilla desde ahora**, aunque se use más adelante:
- nombre comercial, descripción clara, categoría, imagen;
- variantes y opciones;
- unidad de cobro, precio y tramos;
- destacado y sinónimos;
- **plazo en días** y **restricciones** (por ejemplo «mínimo 6»), que hoy no tienen un campo propio y se cargarían cuando se habilite la web.

**Para los canales futuros:** recomiendo una consulta pública de solo lectura con los campos comerciales, en lugar de dejar leer las tablas completas, y una cotización pública limitada. Es P2 y queda para el proyecto web.

## 9. Migración a FORMA PRODUCCIÓN (propuesta)

1. Base nueva con el esquema vigente (migraciones), **sin datos del piloto**: ni pedidos, pagos, cajas, clientes ni movimientos.
2. Se cargan **solo los grupos A, E y F** aprobados, y D a medida que se aprueben:

| Grupo | Qué es | Se carga |
|---|---|---|
| **A** | Productos activos que se venden hoy | Sí, con su precio aprobado |
| **B** | Productos históricos para revisar | No, hasta decidirlo |
| **C** | Discontinuados | No (quedan en la planilla como registro) |
| **D** | Pendientes de cargar | Cuando se aprueben, por pantalla o importación |
| **E** | Insumos internos | Sí, con su conteo real. Recetas solo con stock contado |
| **F** | Servicios sin stock físico | Sí, con variantes y tramos aprobados |

3. **Orden de carga:**
   1. categorías;
   2. servicios con variantes (script con vista previa);
   3. artículos físicos con su conteo (importación);
   4. insumos con su conteo;
   5. códigos de barras;
   6. recetas.
4. **Controles:** antes de confirmar, conteos por grupo y suma de precios iguales a la planilla. Respaldo inmediato después de la carga.

## 10. Planilla maestra definitiva (esquema, sin datos)

Un solo libro con seis hojas. **Una celda vacía significa «no se sabe»: no se completa con estimaciones.** Columnas con * obligatorias.

**Hoja PRODUCTOS** (una fila por producto o servicio)

`codigo_interno*` · `grupo*` (A/B/C/D/F) · `nombre_comercial*` · `categoria*` · `tipo_operativo*` (stock / servicio / personalizado / medida / diseno) · `forma_precio*` (fijo / tramos / configurado / a cotizar) · `precio` (solo si es fijo) · `unidad_cobro` · `descripcion` · `sinonimos` (separados por coma) · `imagen` · `destacado` (sí/no) · `plazo_dias` · `restricciones` · `aprobado` (sí/no) · `observaciones`

**Hoja VARIANTES** (servicios con opciones, tramos o paquetes)

`codigo_producto*` · `codigo_variante*` · `nombre*` · `caracteristicas*` (por ejemplo `tamano=A4; faz=doble; color=B/N`) · `precio*` · `desde` · `hasta` · `aprobado`

**Hoja STOCK_INICIAL** (solo artículos físicos contados)

`codigo_interno*` · `unidad*` · `cantidad_contada*` · `fecha_conteo*` · `contado_por*` · `stock_minimo` · `costo_unitario` (solo si se conoce) · `observaciones`

**Hoja INSUMOS**

`codigo_insumo*` · `nombre*` · `unidad_consumo*` (hoja, metro, unidad…) · `cantidad_contada` · `fecha_conteo` · `stock_minimo` · `costo_unitario` · `equivalencia_compra` (por ejemplo «resma = 500 hojas», informativo) · `proveedor_habitual` (informativo)

**Hoja RECETAS**

`codigo_producto*` · `codigo_variante` (vacío = todas) · `codigo_insumo*` · `cantidad_por_unidad*` (incluye desperdicio) · `base*` (unidad / hoja física) · `desperdicio_pct` (informativo) · `aprobado`

**Hoja CODIGOS_BARRAS**

`codigo_barras*` · `codigo_interno*` (de producto o variante)

**Cómo se usa cada hoja:**
- Artículos físicos (stock, precio fijo): PRODUCTOS + STOCK_INICIAL + CODIGOS_BARRAS se convierten directamente al formato del importador que ya existe.
- Servicios: PRODUCTOS + VARIANTES van por el script de carga controlada.

## 11. Decisiones comerciales que necesitan tu aprobación antes de la carga

1. **La clasificación A a F de cada producto** del catálogo actual (49 productos y 122 variantes en FORMA PRUEBAS) y de los que falten.
2. **Papeles especiales:** ¿producto de impresión completo, como hoy, o recargo sobre la impresión común?
3. **Unidad de cobro de fotocopias y papeles especiales:** ¿por cara o por hoja?
4. **Imán Polaroid, mínimo 6:** ¿se exige o es solo un aviso?
5. **Tarifas de servicios en revisión:** qué precios quedan como definitivos.
6. **Esquema de códigos internos:** ¿se mantienen los códigos numéricos actuales (por ejemplo 210114) y se define una regla para librería (por ejemplo LIB-…)?
7. **Qué insumos se controlan desde el primer día** y si se cargan recetas al inicio o después del primer mes. Recomendación: empezar con los artículos físicos y unos pocos insumos críticos (papel común, papel fotográfico, planchas de stickers), y sin recetas de encuadernado hasta la corrección.
8. **Fecha y responsables del conteo físico.** Los costos desconocidos se dejan vacíos.
9. **Discontinuados:** confirmar que no se migran (recomendado) en lugar de cargarlos inactivos.
10. **Artículos con colores o modelos:** confirmar que cada uno es un producto propio con su código.
