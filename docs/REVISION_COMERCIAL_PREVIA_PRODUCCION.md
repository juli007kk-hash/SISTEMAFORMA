# Revisión comercial previa a FORMA PRODUCCIÓN

**Fecha:** 25/11/2026.

**Alcance:** revisión dirigida, sin una auditoría nueva. Nada externo se modificó: FORMA PRUEBAS, FORMA PEDIDOS y WEB FORMA quedaron sin cambios.

## 1. Diferencias encontradas y correcciones

| # | Regla | Estado encontrado | Acción |
|---|---|---|---|
| 1–2 | Menos de $50.000: pago completo. Desde $50.000 inclusive: seña del 50 % | Exactamente $50.000 exigía pago completo (la regla usaba «mayor que») | **Corregido:** migración `20261125130000` (una línea en la política única del servidor) y la pantalla. Prueba: 50.000 → seña 25.000; 47.500 con media seña no se confirma |
| 3 | Excepciones solo por administración | **No existe ninguna excepción**: nadie puede saltear la seña | Se deja así: es más estricto, no más riesgoso. Una excepción autorizada sería una función nueva (V1.1) |
| 4–5 | Vigencia de 48 h; vencido → recotizar; aceptado conserva | Correcto: `quote_validity_hours=48`. Un vencido sin cobro se recotiza; uno con cobro verificado conserva el precio | — |
| 6 | Ninguna entrega con deuda | Correcto: servidor, tablero de entregas y cambio directo de estado | — |
| 7 | Transferencia y QR acreditados | Correcto como procedimiento: la casilla es obligatoria en pantalla. El servidor no puede verificar el banco | Restricción ya aceptada |
| 8 | Cobro por cara y consumo por hoja | Correcto (37 caras doble faz = 19 hojas) | — |
| 9 | Encuadernación por copia y hojas | Correcto: espiral de 19 hojas = un cobro de $2.000, no 19 | — |
| 10 | Históricos y discontinuados sin duplicar | Códigos únicos; los discontinuados no se migran | La reserva de códigos discontinuados sigue como P1 |
| 11 | Costo desconocido ≠ 0 | Un costo vacío queda vacío, pero un «0» escrito en la planilla se guardaba como 0 | **Corregido** en la carga: rechaza el 0 y pide dejar vacío |
| 12 | Precios anteriores conservados e historial | Correcto: los pedidos guardan su precio e historial con autor | — |
| — | **Zona horaria (La Rioja)** | El informe de cajas y la fecha por defecto de la pantalla de Caja usaban el día UTC: después de las 21:00, una caja figuraba en el día siguiente. Los informes de ventas ya usaban La Rioja | **Corregido:** migración `20261125140000` y `cash.js`. El resto muestra la hora de la computadora, así que **Windows debe estar en UTC−03:00** |

**Pruebas de hoy, después de las correcciones:** 777 locales aprobadas, 0 fallidas. Incluye la suite de cierre (23).

**Commit local:** `e6b648f`. No se publicó. Entra en la construcción de FORMA PRODUCCIÓN y, si querés, en una actualización del piloto.

**Sin prueba específica:** el informe de cajas con La Rioja. La migración se aplicó sin errores en la simulación, pero ningún caso ejercita el corte de las 21:00.

## 2. Grupo 1 del catálogo

**Archivo para aprobar:** `C:\FORMA\carga_maestra\PROPUESTA_GRUPO1_20261125.xlsx`, una copia: **la planilla original no se tocó.**
- Se completaron `accion`, `clasificacion` y `observaciones`.
- **No se cambió** ningún precio, variante ni regla avanzada.

| Estado | Productos | Variantes |
|---|---|---|
| **LISTO PARA CARGAR** | 20 | 70 |
| **REQUIERE APROBACIÓN COMERCIAL** | 8 | 26 |
| **PENDIENTE PARA V1.1** | 21 | 26 |

**Listo para cargar:**
- **Impresiones:** A4 (16 tramos), A5 y Oficio.
- **Ploteos:** A3, A2, A1 y 35×50, con 4 calidades cada uno, y medida personalizada a cotizar.
- **Encuadernaciones:** espiral y wire-o (clasificación «medida»).
- **Taller:** perforado, cambio de espiral, reencuadernado, desarmado, redondeo y folios A4 y oficio.
- **Laminados y plastificados.**
- **Fotos.**

**Requiere tu aprobación:**
- **Fotocopias:** **no hay precio de 2 a 9 copias A4**; solo hay precio para 1 copia y para 10 o más. Comprobado: 5 copias quedan «A cotizar» y no se pueden cobrar. El piloto actual tiene el mismo hueco. Falta además decidir la unidad de cobro.
- **Papeles especiales:** producto propio o recargo.
- **Imán Polaroid:** el mínimo de 6.
- **Stickers, corte y armado de plancha, y diseño de stickers:** confirmar los precios.
- **Envíos:** confirmar si siguen vigentes $1.500 / $2.000 / $3.500 / $4.000.

**Pendiente para V1.1:** folletos, tarjetas, etiquetas, menús, talonarios, personalizados, promociones y diseño gráfico.

**Códigos propuestos:** los 16 productos con variantes **no tenían código**, y sin código la planilla no se podía cargar. Se propone el prefijo común de sus variantes, verificado sin choques:

| Producto | Código | Producto | Código |
|---|---|---|---|
| Impresiones A4 | 210000 | Encuadernado espiral | 430000 |
| Impresiones A5 | 220100 | Wire-O | 440100 |
| Impresiones Oficio | 220200 | Laminado térmico | 420100 |
| Fotocopias | 310000 | Plastificados | 420200 |
| Papeles especiales | 410000 | Fotos | 520100 |
| Plóter A3 | 710100 | Stickers y etiquetas | 510000 |
| Plóter A2 | 710200 | Envíos | 810200 |
| Plóter A1 | 710300 | Plóter 35x50 | 710400 |

**Simulación sin escrituras** sobre la base de ensayo de producción, con los 28 productos del Grupo 1 en CARGAR: **«LISTA PARA CARGAR»**.
- 134 altas y 0 diferencias con la planilla; 28 productos y 96 variantes.
- Suma de precios idéntica a la planilla: $168.986.
- Todos los productos clasificados, sin costos en 0 y sin códigos repetidos.
- **Cotizaciones reales:**

| Caso | Precio |
|---|---|
| 111 caras | $3.552 |
| 37 caras simple | $3.330 |
| Espiral de 19 hojas | $2.000 |
| Wire-O de 50 hojas | $3.200 |
| 5 plóter A3 | $10.000 |
| 15 fotos 10x15 | $12.000 |
| 10 planchas de stickers a prueba de agua | $30.000 |
| Fotocopias: 1 / 15 | $200 / $1.650 |

  Además, el imán conserva su mínimo de 6 y las 4 tarifas de envío se aceptan, mientras que una fuera del catálogo se rechaza.

## 3. Compatibilidad con WEB FORMA (verificada en el esquema)

- **Identificadores:** UUID en productos, variantes, pedidos, pagos, clientes e ítems, y códigos internos únicos (`master_code` y código de variante).
- **Catálogo:** un solo catálogo con categorías, productos y variantes; las características quedan en JSON.
- **Precios:** el precio oficial lo calcula el servidor (`forma_price_quote`), el mismo para todos los canales.
- **Pedidos:** estados con transiciones controladas; total, pagado, saldo y seña guardados.
- **Pagos:** clave de reintento por cobro.
- **Stock:** existencias por artículo con movimientos trazables.
- **Permisos:** RLS y funciones con rol. Sin sesión, solo el catálogo activo; nada de costos, caja ni clientes.
- **Auditoría:** eventos del pedido, historial de precios y de costos, con autor.

**No se agregó** nada que duplique el catálogo. La consulta pública y el alta de pedidos web siguen en el roadmap.

## 4. Puesto del negocio (NexusPOS 80 mm y lector ya instalados)

**No reinstalar controladores.** Prueba en esa computadora, en el piloto:
1. **Windows:** Configuración → Hora e idioma → zona **(UTC−03:00)** y hora automática activada.
2. **Ticketera:** pantalla de venta → «Configuración de la ticketera» → **Ticket 80 mm** → **Probar ticketera**. En el diálogo de Chrome:
   - destino: NexusPOS;
   - márgenes: Ninguno;
   - sin encabezados ni pies.
3. **Venta de prueba** y su ticket. Después: cancelar una impresión → la pantalla sigue usable → reimprimir desde Pedidos sin cobrar de nuevo.
4. **Lector:** con el cursor en el buscador de Venta rápida, escanear un artículo con código cargado.
5. **Fechas:** la hora del ticket y de Caja coincide con el reloj.

Detalle completo: `INSTALACION_PUESTO_MOSTRADOR_V1.md`.

## 5. El ensayo de producción sigue siendo válido

El ensayo construyó, respaldó y restauró el esquema con 45 migraciones; las dos copias quedaron idénticas.

Las dos migraciones nuevas solo reemplazan una función cada una. Se aplicaron sin errores sobre esa base en la simulación. El manifiesto de la construcción real ya lleva **47**.

## 6. Acciones externas (piden tu autorización)

| # | Acción | Quién | Notas |
|---|---|---|---|
| 1 | **Crear el proyecto Supabase «FORMA PRODUCCIÓN»**: plan gratuito, región us-east-2 | Julián, en supabase.com | La contraseña de la base va solo a tu gestor. Me pasás el **identificador del proyecto** y el **host del Session pooler**, que no son secretos |
| 2 | **Auth:** Site URL = dirección de producción; confirmación por correo activa | Julián, guiado | Los usuarios nuevos nacen inactivos |
| 3 | **Construir el esquema:** script 12 con `-Ref`, `-HostPooler` y `-SinCatalogo` (47 migraciones) | Claude lanza, vos escribís la contraseña | Se niega a correr sobre FORMA PRUEBAS, FORMA PEDIDOS o un proyecto con tablas |
| 4 | **Respaldo y restauración** de la base vacía | Claude prepara, vos ejecutás | Scripts 1, 2 y 14 adaptados al nuevo proyecto |
| 5 | **Cargar el Grupo 1:** primero simulación, después «Aplicar» sobre producción y otro respaldo | Claude + vos | Solo las filas que apruebes en la propuesta |
| 6 | **Usuarios:** cada persona crea su cuenta; un paso controlado activa a Julián como administración; Lulú (administración) y Vani (ventas con caja) se activan desde Equipo | Julián, Lulú y Vani | Nadie comparte contraseñas |
| 7 | **Cloudflare:** recomendado que el sitio principal `sistemaforma.pages.dev` pase a producción | Claude sube, vos configurás las variables | Ver abajo |
| 8 | **Aceptación:** los 12 casos y la ticketera y el lector, antes de la primera venta real | Julián y Vani | `ACEPTACION_COMERCIAL_V1.md` |

**Detalle del paso 7:**
1. Variables `FORMA_SUPABASE_URL` y `FORMA_SUPABASE_PUBLISHABLE_KEY` **solo en el entorno «Production»** del proyecto de Cloudflare Pages.
2. Avance directo (sin forzar) de la rama de producción de Cloudflare, `desarrollo/sprint-02-consolidacion` (hoy `d66b63d`, versión de octubre), hasta el commit final del piloto.

**Resultado:**
- `sistemaforma.pages.dev` → FORMA PRODUCCIÓN.
- `piloto-20261106…` → sigue en FORMA PRUEBAS, porque las vistas previas no reciben esas variables.

**Esto modifica la rama principal:** requiere tu autorización expresa.

## 7. Decisión

**PREPARADO PARA INSTALAR, CON UNA CONDICIÓN PENDIENTE: la aprobación comercial del Grupo 1.**
- Reglas comerciales correctas, con las dos correcciones de hoy.
- Sin fallos críticos conocidos.
- Base limpia con permisos y trazabilidad.
- Respaldos verificados.
- Configuración de producción preparada.

**Para dar el sistema por instalado:**
- **Tus respuestas:**
  - aprobar las 20 filas listas y los 16 códigos propuestos;
  - decidir las 5 consultas comerciales (fotocopias de 2 a 9 copias, papeles especiales, mínimo del imán, stickers y envíos), o dejarlas pendientes;
  - autorizar las acciones 1 a 7.
- **Las pruebas en el puesto:** ticketera y lector.
