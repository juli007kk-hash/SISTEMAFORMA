# Preparación de FORMA PRODUCCIÓN V1.0

**Fecha:** 25/11/2026.

**Base:** `PLAN_PUESTA_EN_FUNCIONAMIENTO_V1.md`, sección 2. Mismos scripts, sin rehacerlos.

**Estado:** preparado y ensayado en local. **Nada remoto se creó.** Los pasos marcados con ⚠ esperan la aprobación explícita de Julián.

## 1. Base de datos

| # | Paso | Estado |
|---|---|---|
| 1 | Manifiesto de 45 migraciones (agrega `20261125120000`, el límite de egresos). Excluye rendiciones V1.1 (`20261106120000`) | Hecho |
| 2 | **Ensayo local completo:** `ENSAYO_PRODUCCION.cmd` (script 37). Construye la base solo con el esquema (sin productos, ventas, cajas ni clientes). La respalda con `pg_dump`, la restaura en otra base y compara: migraciones, políticas, funciones, límite de egresos, sin acceso anónimo a caja, inventario ni costos, y conteos en 0 | Ver el informe de cierre |
| 3 | ⚠ **Crear el proyecto Supabase «FORMA PRODUCCIÓN»** (región us-east-2, plan gratuito; no contrata nada). Contraseña de la base en el gestor de Julián | **Espera aprobación** |
| 4 | Supabase Auth: dirección del sitio, confirmación por correo y registro público desactivado | Con el paso 3 |
| 5 | ⚠ **Construir el esquema:** `12_construir_forma_produccion.ps1 -Ref <ref> -HostPooler <host> -SinCatalogo`. Se niega a correr sobre FORMA PRUEBAS, FORMA PEDIDOS o un proyecto con tablas | **Espera aprobación** |
| 6 | Verificar: 45 migraciones registradas, 0 pedidos, clientes, cajas y productos, políticas presentes | Con el paso 5 |
| 7 | ⚠ **Respaldos:** adaptar `1_`, `2_` y `14_` para recibir el proyecto (hoy están fijos a FORMA PRUEBAS). Respaldo y restauración antes y después de la carga, y luego uno diario | Se prepara con el `ref` |
| 8 | ⚠ **Cloudflare:** variables `FORMA_SUPABASE_URL` y `FORMA_SUPABASE_PUBLISHABLE_KEY` del entorno de producción, y la dirección elegida. Sin variables, el build sigue apuntando a FORMA PRUEBAS | **Espera aprobación** |

**FORMA PEDIDOS no se toca en ningún paso.** No se copian pedidos, clientes, cobros, cajas ni usuarios del piloto.

## 2. Catálogo inicial: estado real de la Planilla Maestra

**Revisión del 25/11, solo lectura.** Archivo `C:\FORMA\carga_maestra\PLANILLA_MAESTRA_SISTEMA_FORMA.xlsx`, editado el 22/11.

| Hoja | Filas con datos | Marcadas CARGAR | Situación |
|---|---|---|---|
| B_SERVICIOS | 49 (precargadas desde FORMA PRUEBAS) | **0** | Sin `accion` y sin `clasificacion` (quedan pendientes por regla) |
| D_VARIANTES | 122 | **0** | Sin `accion` |
| A_REVENTA | 0 | 0 | Vacía |
| C_PERSONALIZADOS | 0 | 0 | Vacía |
| E_INSUMOS | 0 | 0 | Vacía |
| F_INVENTARIO_INICIAL | 0 | — | Vacía |

**Censo del 22/11** (`FORMA_CONTEO_FISICO_Y_COSTOS_2026-11-22.xlsx`, registro de trabajo, no es archivo de importación):
- **Reventa:** 19 artículos sugeridos, 0 unidades contadas.
- **Insumos:** 38 sugeridos, 0 contados.
- Sin códigos oficiales.
- Promociones en «REVISAR».

**Conclusión: hoy no hay ningún grupo aprobado para importar.** Cargar ahora obligaría a inventar clasificaciones, cantidades o tarifas, y eso está prohibido.

**Para habilitar cada grupo:**

| Grupo | Qué falta | Quién |
|---|---|---|
| **1. Mostrador:** impresiones, fotocopias, encuadernaciones, plastificados, fotos, ploteos y envíos | Marcar `CARGAR` en las filas aprobadas de B y D; elegir `clasificacion`; confirmar los precios vigentes; decidir las **tarifas de envío vigentes** (las cargadas son las históricas: $1.500, $2.000, $3.500 y $4.000) | Julián (aprobación comercial) |
| **2. Reventa** | Código, precio y **cantidad contada** por artículo (en A y F). Sin conteo queda pendiente | Julián o Lulú |
| **3. Insumos y sublimación** | Cantidades contadas en unidad de consumo; costo solo si es verificable (si no, vacío, nunca 0); recetas recién después | Julián o Lulú |

**Procedimiento por grupo** (`PROCEDIMIENTO_CARGA_MAESTRA.md`):
1. Simulación contra la base de ensayo.
2. Revisión del informe (altas y cambios de precio).
3. ⚠ Aplicación en FORMA PRODUCCIÓN.
4. Respaldo.

## 3. Inventario: dos locales

**Limitación verificada:** el sistema lleva **un solo stock por artículo**. La columna de sucursal existe en el esquema, pero no se usa: no hay stock por ubicación ni traslados entre locales. **No se simula esa función.**

**Procedimiento manual verificable (desde el día 1):**
1. **Stock en el sistema = total de los dos locales** (Local 1: atención e impresión; Local 2: sublimación, plotter de corte y depósito).
2. **Conteo inicial por local:** en el censo ya existe la columna «Sector/área». Se cuenta por separado y se carga la suma.
3. **Traslados entre locales:** no cambian el total, así que **no se registran en el sistema**. Se anotan en una hoja «Traslados» (fecha, artículo, cantidad, de qué local a cuál, quién) para el control.
4. **Venta o consumo:** se registran como siempre y descuentan del total.
5. **Control semanal:**
   - contar los artículos de alta rotación en los dos locales;
   - comparar la suma con el sistema;
   - las diferencias se corrigen con un movimiento «Corrección» con motivo, hecho por administración.
6. **Mejora futura (no V1.0):** stock por ubicación con traslados.

## 4. Usuarios

| Persona | Rol | Caja | Cómo se crea |
|---|---|---|---|
| Julián | Administración | Sí | Crea su cuenta en FORMA PRODUCCIÓN; un paso controlado (script con la contraseña de la base, que escribe Julián) la activa como administración |
| Lulú | Administración | Sí | Crea su cuenta; Julián la activa desde **Equipo** con rol Administración |
| Vani | Ventas | Sí | Crea su cuenta; Julián la activa desde **Equipo** con rol Ventas y caja habilitada. **No** administración |

**Reglas:**
- Los usuarios nuevos nacen **inactivos** (migración `20261113140000`).
- Cada persona usa su propia cuenta.
- Nadie pide ni anota contraseñas.
- Las cuentas del piloto (FORMA PRUEBAS) no se trasladan.

**Estado:** no se crearon cuentas porque FORMA PRODUCCIÓN todavía no existe.

## 5. Aprobación pedida a Julián

**Acción:**
1. Crear el proyecto Supabase «FORMA PRODUCCIÓN», gratuito, en us-east-2.
2. Construir el esquema con el script 12 (45 migraciones, sin catálogo).
3. Activar tu cuenta de administración.
4. Adaptar los respaldos.

**Qué no incluye:**
- No toca FORMA PRUEBAS ni FORMA PEDIDOS.
- No carga productos.
- No cambia la pantalla que usa el personal.

**Después de la aprobación**, el catálogo se carga solo por grupos aprobados. Cloudflare se cambia recién cuando haya catálogo cargado y la aceptación comercial esté aprobada.
