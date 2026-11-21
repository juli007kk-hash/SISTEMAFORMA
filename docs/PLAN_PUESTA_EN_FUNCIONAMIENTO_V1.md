# Plan de puesta en funcionamiento V1.0

**Base:** commit `b665521` y los documentos de lanzamiento (`CHECKLIST_LANZAMIENTO_V1.md`, `PROCEDIMIENTO_CARGA_MAESTRA.md`, `INSTRUCTIVO_PLANILLA_MAESTRA.md`).

**Estado:** todo está preparado en local y nada se ejecutó en remoto. Cada paso marcado ⚠ requiere tu autorización.

## 1. Versión de prueba actualizada en FORMA PRUEBAS (P0)

Un solo lanzador, `C:\FORMA\operacion\PUBLICAR_RECETAS_TRAZABILIDAD.cmd`, hace los cuatro pasos (script `33`). Cada paso se detiene si el anterior falló.

1. **Respaldo nuevo y restauración de prueba.** Contraseña de FORMA PRUEBAS una vez y contraseña local dos veces.
2. ⚠ **Migraciones `20261120120000` (encuadernados) y `20261121120000` (trazabilidad)** con el script `32`, en una sola transacción.
   - Antes de confirmar controla que no cambien pedidos, pagos, caja, stock, recetas, costos ni precios, y que las funciones nuevas no se puedan ejecutar sin sesión.
   - Si algo difiere, no se aplica nada.
3. ⚠ **Push solo de `piloto-20261106`**, sin forzar, esperando `0d61aec` en GitHub. Sube `b665521`.
4. **Prueba E2E del servidor**, revertida: puesto de venta (40), encuadernados (19) y trazabilidad (23) contra el catálogo y las funciones reales.

Después:

5. Verificar en la vista previa la caché `forma-staging-v19-20261121-tr` y `inventory.js?v=20261121-tr-1`. Yo lo hago en el navegador.
6. Prueba con Vani según `docs/PRUEBA_VANI_V1.md`.

**Nota:** las pruebas revertidas consumen números de pedido, así que la numeración salta. No afecta datos.

## 2. FORMA PRODUCCIÓN con base limpia (P0)

| # | Paso | Quién |
|---|---|---|
| 1 | Aprobaciones del checklist V1.0: planilla «LISTA PARA CARGAR», conteos del primer día, usuarios y roles, dirección y fecha de corte | Julián |
| 2 | **Ensayo local completo:** `12_construir_forma_produccion.ps1 -Ensayo -SinCatalogo` (ya actualizado: manifiesto con las 44 migraciones, rendiciones V1.1 excluida, solo esquema) → carga maestra en simulación sobre esa base → venta de prueba revertida | Claude + contraseña local |
| 3 | ⚠ **Crear el proyecto Supabase** «FORMA PRODUCCIÓN» en la misma región que FORMA PRUEBAS (us-east-2). La contraseña de la base la guarda Julián en su gestor | Julián |
| 4 | Ajustes en Supabase Auth: dirección del sitio de producción, confirmación por correo y registro público desactivado (los usuarios igual nacen inactivos) | Julián, guiado |
| 5 | ⚠ **Construir el esquema:** `12_construir_forma_produccion.ps1 -Ref <ref> -HostPooler <host> -SinCatalogo`. Se niega a correr sobre FORMA PRUEBAS, FORMA PEDIDOS o un proyecto con tablas | Claude + contraseña |
| 6 | **Verificar:** 44 migraciones registradas, 0 pedidos, 0 clientes y 0 productos, políticas de seguridad presentes, sin acceso anónimo a inventario, costos ni historial | Claude |
| 7 | **Usuarios:** cada persona crea su cuenta. Un paso controlado activa a Julián como administrador (script a preparar); el resto se habilita desde Equipo con rol y caja | Julián |
| 8 | **Respaldos:** adaptar `1_`, `2_` y `14_` (hoy fijos a FORMA PRUEBAS) para recibir el proyecto. Respaldo y restauración de prueba **antes y después** de la carga, y después uno diario | Claude prepara, Julián ejecuta |
| 9 | ⚠ **Carga maestra** por grupos (sección 4) | Claude + Julián |
| 10 | ⚠ **Pantalla:** en Cloudflare, variables de entorno `FORMA_SUPABASE_URL` y `FORMA_SUPABASE_PUBLISHABLE_KEY` del entorno de producción, que el build ya soporta, y la rama y dirección elegidas. Sin variables, sigue apuntando a FORMA PRUEBAS | Julián, guiado |

No se trasladan pedidos, clientes, cobros, cajas ni usuarios del piloto: el script lo controla.

## 3. Requisitos mínimos para activar un producto

**Todo producto:**
- código interno único;
- nombre comercial;
- categoría;
- clasificación: servicio, personalizado, medida o diseño;
- unidad de cobro;
- una de estas formas de precio:
  - precio fijo aprobado;
  - variantes con precio aprobado (tramos o paquetes);
  - modalidad «a cotizar», que solo entra por presupuesto.

**Según el tipo:**
- **Artículo de reventa:** además, conteo físico verificado. Sin conteo queda PENDIENTE. El costo es opcional.
- **Servicio con reglas de cobro** (encuadernado por medida, stickers, envíos): con su columna `reglas_avanzadas` intacta.
- **Impresiones y fotocopias:** con la unidad de impresión definida (cara u hoja). Si falta, se carga la cantidad a mano.

Lo que no cumple queda **PENDIENTE**: no entra al catálogo operativo.

## 4. Importación por grupos aprobados

1. **Grupo 1, el núcleo del mostrador:** impresiones, fotocopias, encuadernados, laminados, fotos y envíos. Solo esas filas en CARGAR; el resto en PENDIENTE.
2. Simulación → revisión del informe (altas y cambios de precio) → aplicación → respaldo.
3. **Grupos siguientes** (personalizados, librería con conteo, insumos): se cambian sus filas a CARGAR **en la misma planilla** y se repite el paso 2. Lo ya cargado queda «SIN CAMBIOS».
4. Los pendientes nunca se cargan hasta que alguien los pase a CARGAR con sus datos obligatorios.
5. **Recetas:** al final, por pantalla, insumo por insumo contado.

## 5. Datos para el futuro sitio web

| Dato | Dónde queda hoy | Estado |
|---|---|---|
| Nombre comercial, descripción y categoría | Producto | Se carga |
| Imagen principal | Producto (`image_url`) | Se carga |
| Imágenes adicionales | Planilla (`imagenes_adicionales`) | Se conserva, no se carga aún (P2) |
| Variantes, opciones, tramos y paquetes | Variantes con características | Se carga |
| Precio oficial | Variante o producto; lo calcula el servidor (motor de precios) | Se carga |
| Disponibilidad | Stock del artículo vinculado | Se carga |
| Personalización | Variantes y modalidad «a cotizar» con la descripción del cliente | Se carga |
| Plazos y restricciones | Planilla (`plazo_dias`, `restricciones`) | Se conserva, no se carga aún (P2) |
| Destacados y sinónimos | Producto | Se carga |

Las tres columnas web de la planilla se agregaron el 21/11 y son informativas.

## 6. Acceso de los futuros canales (verificado en el esquema)

- **Datos administrativos protegidos:** costos, inventario, movimientos, historial de costos y de precios, códigos internos de stock, caja y clientes solo se leen con sesión y el rol que corresponde. Sin sesión no se accede.
- **Sin sesión hoy solo se lee el catálogo activo** (categorías, productos, variantes y precios) y los medios de pago.
- **Lo que no existe todavía (P2, proyecto web):**
  - una **consulta pública de solo lectura** con los campos comerciales (catálogo y disponibilidad en «hay» o «no hay», sin cantidades ni costos);
  - una **cotización pública** limitada que reutilice el motor de precios.

  Hoy el precio oficial y el stock solo los calculan usuarios internos. Ningún canal debe usar claves secretas: el build ya rechaza cualquier clave que no sea pública.

## 7. Antes de la primera venta real (P0)

- [ ] Pantalla de producción abierta: el encabezado y `config.js` apuntan a FORMA PRODUCCIÓN, no a FORMA PRUEBAS.
- [ ] Cada usuario entra con su cuenta y su rol. Vani: ventas con caja. Nadie de ventas ve Admin.
- [ ] Caja: el vendedor abre su caja con el efectivo inicial contado.
- [ ] Una cotización de cada grupo cargado muestra «✓ precio oficial» con el precio aprobado. El espiral se cobra por copia.
- [ ] Artículo con stock: el stock del sistema coincide con el conteo, y uno sin conteo no se deja vender.
- [ ] Un presupuesto «a cotizar» se guarda sin cobro.
- [ ] Ticket de prueba impreso. La impresora y el lector de códigos funcionan en la computadora del mostrador.
- [ ] Respaldo posterior a la carga hecho y restaurado.
- [ ] Plan B escrito: si se corta internet, qué se anota y cómo se carga después.

## P1: durante el uso
- Reserva de códigos discontinuados.
- Mostrar «sin costo» en lugar de $0.
- Aumento masivo de precios.
- Unidad de impresión de fotocopias y papeles especiales.
- Activar recetas a medida que se cuentan los insumos.

## P2: desarrollo futuro
- Consulta pública y cotización para la web y WhatsApp.
- Plazos, restricciones e imágenes múltiples en el sistema.
- Proveedores y compras con comprobante.
- Rentabilidad.
- Ubicaciones de stock.
