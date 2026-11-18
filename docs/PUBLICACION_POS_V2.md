# Publicación controlada: núcleo comercial + puesto de venta (POS V2) en FORMA PRUEBAS

**Estado (17/11/2026):** todo está integrado y probado **solo en local**. No se aplicó ninguna migración remota, no se hizo push y no se publicó nada.
**Requiere autorización expresa** para cada paso marcado con ⚠.

## Qué se publica

| Pieza | Commit local | Base de datos |
|---|---|---|
| E1 Motor de precios único | d4e94f3 | `20261118130000_forma_price_engine.sql` (pendiente) |
| E2 Administración del catálogo | 5a63e4b | `20261118140000_forma_catalog_admin.sql` (pendiente) |
| E3 Búsqueda mejorada | 49bdc0d | — |
| POS V2 (`pos.js`, guardado compartido en `app.js`, tickets) | el de esta entrega | **ninguna migración nueva** |

**El puesto y las dos migraciones se publican juntos.** El puesto verifica cada precio con `forma_price_quote`, que llega con la migración 20261118130000. Si la página se publica sin ella, no deja cobrar: los renglones quedan «no se pudo verificar el precio oficial». Es seguro, pero inutilizable.

Ninguna de las dos migraciones cambia precios, la política de anticipo, la caja ni pedidos ya creados:

- La 130000 agrega reglas de producto en `metadata` y reemplaza las funciones de alta y recotización.
- La 140000 solo agrega funciones de administración.

## Pasos

1. **Respaldo nuevo de FORMA PRUEBAS** con `1_respaldo_forma_pruebas.ps1` y su restauración de prueba con `14_respaldo_y_restauracion.ps1`. Sin restauración correcta, no se sigue.
2. **Lectura previa (solo lectura).** Huella `md5` de `forma_create_order` y `forma_quote_action` tal como las dejó el 17/11, conteo de productos y variantes, y suma de precios. El script de aplicación se detiene si algo no coincide.
3. ⚠ **Aplicar las dos migraciones** en una sola transacción, con un script `26_aplicar_nucleo_comercial.ps1` que se prepara al autorizar, igual que el `22_`. Controles posteriores:
   - mismos productos, variantes y precios que antes;
   - reglas cargadas (stickers, espiral, wire-o, envíos);
   - funciones nuevas sin acceso anónimo;
   - una consulta de precio de ejemplo devuelve lo esperado (111 caras A4 B/N doble faz = $3.552).
4. **Copiar la rama local al clon** con `4_preparar_rama_piloto.ps1`, que sigue excluyendo el módulo de rendiciones V1.1, y **commit** con mensaje en archivo.
5. ⚠ **Push solo de la rama `piloto-20261106`** con `7_push_actualizacion_piloto.ps1 -EsperadoRemoto d00d3fa`. Se detiene si GitHub no está como se espera; producción no se toca. Cloudflare genera la vista previa.
6. **Verificación en la vista previa**, con quien tenga la sesión iniciada:
   - el puesto carga (caché `forma-staging-v18-20261118-pos`);
   - la búsqueda y el pedido se ven juntos a 1366×768;
   - un precio de cada tipo aparece con «✓ precio oficial».
7. ⚠ **Pruebas con escritura en FORMA PRUEBAS.** Crean registros ficticios persistentes («PRUEBA …»), así que se piden antes de hacerlas:
   - un presupuesto;
   - un pedido con producción cobrado y luego anulado;
   - una venta directa, solo si ya hay un artículo físico real con stock cargado.
8. **Prueba guiada con Vani** con `docs/prototipos/PRUEBA_GUIADA_POS_V1.md`, ahora sobre el sistema real.

## Ejecución autorizada (17/11, modo lanzamiento)

`C:\FORMA\operacion\28_lanzamiento_fase1.ps1` encadena estos pasos y cada uno se detiene si el anterior falló:

1. `14` respaldo y restauración.
2. `26_aplicar_nucleo_comercial.ps1` (controles en `aplicar_nucleo_comercial.sql`).
3. `7` push sin forzar, esperando `d00d3fa`. Solo corre si las migraciones se confirmaron.
4. `27_e2e_forma_pruebas.ps1`: los casos del puesto contra el servidor real, con usuarios y artículos «PRUEBA E2E» en una transacción **revertida**.

La sesión con Vani sigue `docs/PRUEBA_VANI_V1.md`.

## Antes de la prueba con Vani (datos, decisión del negocio)

- **Venta directa:** requiere al menos un artículo de librería marcado como «Artículo físico con stock», con stock inicial y vínculo de inventario. Hoy no hay ninguno en el catálogo real, y el stock inicial no se inventa.
- **Papeles especiales:** en el catálogo son un producto de impresión completo («Papel 150 g doble $1.000»), no un adicional. El puesto los trata como la impresión del trabajo. Si se cobran como recargo sobre la impresión común, hay que cargarlo así.
- **Papeles especiales y fotocopias sin unidad de cobro:** Administración debe indicar si se cobran por cara o por hoja (Admin → Precios). Mientras tanto, el puesto pide la cantidad a mano y lo avisa.
- **Sinónimos de búsqueda** («birome», «calcos», «casamiento»): se cargan por producto en Catálogo.
- **Imán Polaroid, mínimo 6:** el puesto muestra el aviso pero no lo exige. Sigue pendiente de decisión.

## Vuelta atrás

- **Pantalla:** volver a publicar la rama en `d00d3fa`, con un push del commit anterior autorizado.
- **Base:** las funciones anteriores se restauran desde el respaldo del paso 1, solo las definiciones, sin tocar datos. Las claves agregadas en `metadata` son inocuas para la versión anterior. Las funciones de administración del catálogo se pueden eliminar.
- **Pedidos creados con el puesto:** son pedidos comunes (mismas tablas, mismas funciones). No requieren conversión.
