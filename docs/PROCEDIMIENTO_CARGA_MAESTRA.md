# Procedimiento de carga maestra única

**Estado:** preparado y probado en local. No se cargó nada ni se creó FORMA PRODUCCIÓN.

**Herramientas** (en `scripts/carga_maestra/`):

| Archivo | Qué hace |
|---|---|
| `generar_plantilla.ps1` | Crea la planilla maestra en Excel, prellenada con el catálogo de referencia y con la acción vacía |
| `carga_maestra.ps1` | Lee la planilla y hace la simulación o la carga |
| `motor_carga.sql` | Valida, carga y verifica usando **las mismas funciones de administración del sistema** (catálogo, variantes, códigos de barras, inventario, conteo) |

## 1. La planilla

Archivo: `C:\FORMA\carga_maestra\PLANILLA_MAESTRA_SISTEMA_FORMA.xlsx`.

| Hoja | Contenido | ¿Se carga? |
|---|---|---|
| A_REVENTA | Artículos físicos con stock: precio, costo, código de barras, mínimo | Sí. Crea el producto, su ítem de inventario y el vínculo de stock |
| B_SERVICIOS | Servicios de la imprenta | Sí |
| C_PERSONALIZADOS | Productos personalizados, por medida y de diseño | Sí |
| D_VARIANTES | Opciones y precios por cantidad (tramos, paquetes) | Sí |
| E_INSUMOS | Materiales internos (no se venden) | Sí |
| F_INVENTARIO_INICIAL | **Solo conteo físico real**, con fecha y responsable | Sí: un movimiento «stock inicial» por ítem |
| G_HISTORICOS | Productos viejos a decidir | No. Si se conservan, se copian a A, B o C |
| H_DISCONTINUADOS | Registro de lo que ya no se vende | No. Si alguien marca para cargar un código de esta hoja, la carga lo rechaza |

**Columna «clasificacion»** (B y C): obligatoria para cargar. Viene vacía en todos los productos actuales: no se deduce automáticamente.
- Opciones: servicio, personalizado, medida o diseno.
- «reventa» o «insumo» detienen la carga y piden copiar la fila a A o E.
- El instructivo para completarla es [INSTRUCTIVO_PLANILLA_MAESTRA.md](INSTRUCTIVO_PLANILLA_MAESTRA.md).

**Columna «accion»** (A a E):
- **CARGAR:** alta, o actualización si el código ya existe.
- **DESACTIVAR:** deja de venderse; el historial se conserva.
- **PENDIENTE o vacía:** no se carga.

Así se decide fila por fila qué se conserva, qué se desactiva y qué se incorpora.

## 2. Validaciones (antes de escribir)

**Formato:**
- Acción válida, campos obligatorios, números con punto decimal y sin separador de miles, tramos coherentes.
- Características `clave=valor`.
- Reglas de precio conocidas.

**Códigos:**
- Formato válido.
- Únicos entre productos, variantes, códigos de barras, artículos e insumos, en la planilla y en la base.
- Un código de barras no puede repetir un código interno.

**Duplicados:**
- Mismo código dos veces en la planilla.
- Un nombre que ya existe en otro producto.
- Un producto existente sin código se reconoce por su nombre y **recibe** el código, en lugar de duplicarse.

**Coherencia:**
- La variante debe tener su producto.
- Un precio fijo necesita precio o variantes; un precio por tramos o configurado necesita variantes.
- Un discontinuado no se puede cargar.
- El conteo de F debe corresponder a un artículo (A) o insumo (E), con fecha y responsable.

**Conteo ya cargado:** nunca se suma dos veces. Si difiere, se rechaza y se indica corregirlo con «Corrección» en Inventario.

## 3. Pasos de la carga única

Las contraseñas las escribe el responsable.

1. **Decisiones comerciales aprobadas** (ver la lista al final) y planilla completa: acción y códigos en cada fila, conteo físico hecho.
2. **FORMA PRODUCCIÓN creada** (requiere autorización): base limpia con todas las migraciones, sin datos del piloto, y los usuarios definitivos dados de alta.
3. **Respaldo** de la base de destino (vacía).
4. **Simulación, sin escritura:**
   ```
   powershell -File carga_maestra.ps1 -Planilla <planilla.xlsx> -Modo Simulacion -Proyecto <ref> -AdminEmail <email del admin>
   ```
   - Hace la carga completa con las funciones reales y la **revierte**.
   - Deja `informe_filas.csv` (ALTA, MODIFICACION, SIN CAMBIOS, DESACTIVACION, PENDIENTE, ERROR, con el motivo de cada uno) y `verificacion.csv`.
   - Si hay errores, se corrige la planilla y se repite. Lista para cargar recién cuando dice **«LISTA PARA CARGAR»**.
5. **Revisión del informe** por Julián: sobre todo los cambios de PRECIO (anterior → planilla) y las categorías nuevas.
6. **Carga real:** `-Modo Aplicar`. Pide la referencia del destino y la palabra CARGAR.
   - Repite la simulación dentro de la transacción.
   - **Confirma solo si no hay ningún error y la verificación contra la planilla es exacta.** Si no, revierte todo: no hay cargas parciales.
7. **Verificación final:** volver a correr la simulación con la misma planilla. Debe dar todo «SIN CAMBIOS» y 0 diferencias.
8. **Respaldo** inmediato después de la carga.
9. **Recetas:** se cargan por pantalla (Admin → Recetas), y solo para insumos que ya tienen su conteo.

**Reintentos:** si algo se corta, se vuelve a correr con la misma planilla. Lo ya cargado se reconoce por código («SIN CAMBIOS»), y el conteo inicial no se repite.

## 4. Después de la carga: no hace falta volver a cargar todo

- **Cambios del día a día:** por pantalla. Catálogo para productos, variantes, precios y códigos; Inventario para compras, ajustes y costos.
- **Cambios masivos:** se puede usar la **misma planilla** actualizada.
  - El script compara contra la base y aplica solo las altas, modificaciones y desactivaciones, mostrando antes cada cambio de precio.
  - Lo que no cambió queda «SIN CAMBIOS».
  - Siempre primero la simulación.
- **Lo único que no se recarga es el conteo inicial:** las diferencias de stock posteriores se registran como movimientos (compra, merma, corrección).

## 5. Base limpia: reglas de precio que viajan con la planilla

En FORMA PRUEBAS, las reglas de precio de espiral y wire-o (cobro por medida), stickers (adicional), envíos y fotos se cargaron por migración sobre productos que ya existían. **En una base limpia los productos se cargan después de las migraciones**, así que esas reglas van en la columna `reglas_avanzadas` y en la unidad de cobro de la planilla. Ya están prellenadas desde el catálogo de referencia. Sin ellas, por ejemplo, el espiral se cobraría por hoja.

## 6. Trazabilidad de costos y entradas de inventario

| Dato | Hoy | Falta |
|---|---|---|
| Fecha de cada movimiento | Sí | — |
| Responsable de cada movimiento | Sí, se guarda | La pantalla no lo muestra |
| Motivo | Sí (compra, stock inicial, consumo, devolución, merma, corrección) | — |
| Referencia de compra (factura o remito) y observación | **No** | Dónde anotarlas |
| Costo de cada compra | **No** | Solo existe un costo actual por ítem |
| Historial de cambios de costo (fecha y responsable) | **No** | El costo se pisa al editarlo |
| Fecha y responsable del conteo inicial | En el informe de carga y en la planilla | Que quede en el propio movimiento |

**Implementada localmente** en la migración `20261121120000_forma_inventory_traceability.sql`, con pantalla de Inventario y pruebas en `supabase/tests/inventario_trazabilidad.sql`. Está pendiente de publicar. Lo que incluye:

1. Tres columnas **opcionales** en los movimientos de inventario: `referencia` (factura o remito), `costo_unitario` y `nota`. Sin tabla de proveedores.
2. La función de movimiento existente acepta esos tres datos, sin cambiar sus validaciones. En la pantalla: tres campos opcionales al registrar una compra.
3. Un **historial de costos** automático, igual al historial de precios que ya existe: costo anterior, costo nuevo, fecha y responsable, cada vez que cambia el costo de un ítem.
4. El historial de movimientos de la pantalla muestra **quién** lo hizo, la referencia y la nota.

La carga maestra ya está preparada: si la columna `note` existe en la base, guarda en el movimiento de stock inicial «Conteo físico \<fecha\> · \<responsable\>».

**Recomendación:** aplicar esta corrección **antes** de la carga, para que el conteo inicial y las primeras compras queden con su referencia desde el primer día.

## 7. Decisiones comerciales pendientes antes de la carga

1. **Acción de cada fila** (CARGAR / DESACTIVAR / PENDIENTE) de los 49 productos y 122 variantes de referencia, y los productos nuevos que falten.
2. **Esquema de códigos internos** y **código para los 24 productos que hoy no tienen** (impresiones, fotos, encuadernados…). Sin código no se cargan.
3. **Papeles especiales:** producto propio, como hoy, o recargo sobre la impresión común.
4. **Unidad de cobro de fotocopias y papeles especiales:** por cara o por hoja.
5. **Imán Polaroid, mínimo 6:** exigido o solo aviso.
6. **Tarifas de servicios en revisión:** qué precios quedan como definitivos.
7. **Qué insumos se controlan desde el primer día**, quién cuenta y en qué fecha. Los costos desconocidos se dejan vacíos.
8. **Cada color o modelo de un artículo físico es un producto propio** con su código (confirmar).
9. **Aprobar la corrección mínima de trazabilidad** (sección 6) antes de la carga.
