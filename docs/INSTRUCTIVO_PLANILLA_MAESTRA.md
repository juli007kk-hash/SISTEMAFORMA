# Cómo revisar la planilla maestra (Julián y Lulú)

**Archivo:** `C:\FORMA\carga_maestra\PLANILLA_MAESTRA_SISTEMA_FORMA.xlsx`

## Abrirla

1. En el Explorador de Windows entrá a `C:\FORMA\carga_maestra` y hacé **doble clic** en `PLANILLA_MAESTRA_SISTEMA_FORMA.xlsx`. Se abre en Excel.
2. Si Excel muestra «Vista protegida» o «Habilitar edición», tocá **Habilitar edición**.
3. **Antes de cambiar nada**, hacé una copia de trabajo: Archivo → Guardar como → mismo nombre con la fecha (por ejemplo `..._revision_2026-11-25.xlsx`). Trabajen siempre sobre una sola copia, para no tener dos versiones.
4. Abajo están las hojas: INSTRUCCIONES, A_REVENTA, B_SERVICIOS, C_PERSONALIZADOS, D_VARIANTES, E_INSUMOS, F_INVENTARIO_INICIAL, G_HISTORICOS y H_DISCONTINUADOS.

## Qué está bloqueado y por qué

Las hojas están protegidas **sin contraseña**, solo para evitar cambios por error:
- la fila de títulos y la de ayuda (filas 1 y 2);
- los **códigos que ya existen** (celdas grises de la columna `codigo_interno` en B y `codigo_variante` en D);
- la columna gris **`codigo_producto`** de D, que es una fórmula: copia sola el código del producto buscándolo por su nombre.

Si Excel avisa «La celda está protegida», es una de esas celdas: no hace falta cambiarla.

## Qué completar, fila por fila

**1. Hoja B_SERVICIOS** (los 49 productos actuales):

| Columna | Qué poner |
|---|---|
| `accion` | Elegir de la lista. **CARGAR**: se usa. **DESACTIVAR**: no se vende más. **PENDIENTE**: falta decidir. Vacío equivale a pendiente |
| `clasificacion` | Elegir de la lista (**obligatoria para cargar**). Ver la tabla de clasificación |
| `codigo_interno` | Solo en las filas que dicen «FALTA CÓDIGO INTERNO». Al completarlo, las variantes de ese producto en D lo toman solas |
| `precio` | Solo si el precio fijo cambia y está **aprobado**. Las impresiones, fotos, encuadernados y demás tienen el precio por variante, en D |
| `unidad_impresion` | Fotocopias y papeles especiales: **cara** u **hoja**, cuando lo decidan. Si no, vacío |
| `reglas_avanzadas` | **No tocar**: son las reglas de cobro de espiral, wire-o, stickers, envíos e imán. Sin ellas se cobraría mal |
| `sinonimos`, `descripcion`, `imagen`, `destacado` | Opcionales |

**Clasificación:**

| Opción | Es… | Ejemplos |
|---|---|---|
| servicio | trabajo de la imprenta sin stock propio | impresiones, fotocopias, encuadernados, laminados, envíos |
| personalizado | producto hecho a pedido, con producción | tazas, invitaciones, stickers, imanes |
| medida | fabricación por medidas | ploteos, lonas, vinilos |
| diseno | servicio profesional de diseño | diseño gráfico |
| reventa | artículo físico que se compra y se vende | **copiar la fila a A_REVENTA** con su precio y código de barras, y dejar esta fila en PENDIENTE |
| insumo | material interno que no se vende | **copiar la fila a E_INSUMOS** con su unidad de consumo, y dejar esta fila en PENDIENTE |

Si una clasificación no es clara, se deja **vacía**: la carga no avanza con esa fila hasta que se decida.

**2. Hoja D_VARIANTES** (las 122 opciones y precios por cantidad):
- `accion`: CARGAR, DESACTIVAR o PENDIENTE.
- `precio`, `desde` y `hasta`: solo si cambian y están aprobados.
- Para una opción nueva, se agrega una fila al final: escribí el nombre del producto en `producto` (igual que en B, C o A) y completá `codigo_variante`, `nombre`, `caracteristicas` (por ejemplo `tamano=A4; faz=doble`), `precio`, `desde` y `hasta`.

**3. Hojas A_REVENTA, C_PERSONALIZADOS y E_INSUMOS:** productos e insumos nuevos, una fila por cada uno, con su código único.

**4. Hoja F_INVENTARIO_INICIAL:** solo después del **conteo físico real**, con código, cantidad contada, fecha y quién contó. No se copian cantidades de planillas viejas.

**5. Hojas G_HISTORICOS y H_DISCONTINUADOS:** registro de lo viejo. **No se cargan.** Si un histórico se conserva, se copia a A, B o C.

## Reglas para no romper nada

- Números **sin separador de miles** y con **punto** decimal: `1500` o `12.5`, nunca `1.500,50`.
- No borrar filas: si algo no va, se marca **DESACTIVAR** o **PENDIENTE**.
- No cambiar los títulos de las columnas ni el nombre de las hojas.
- Para pegar desde otra planilla: clic derecho → **Pegar valores**, para no arrastrar formatos ni fórmulas.
- Una celda vacía significa «no se sabe». No completar con estimaciones.

## Cuando terminen

1. Guardar y avisar a Claude.
2. Claude corre la **simulación**, que no escribe nada, y devuelve un informe por fila: alta, modificación, sin cambios, desactivación, pendiente o error con su motivo.
3. Se corrige lo que haga falta y se repite la simulación hasta que diga «LISTA PARA CARGAR».
4. La carga definitiva necesita FORMA PRODUCCIÓN creada y tu autorización.
