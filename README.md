# SISTEMA FORMA — Desarrollo

Sistema comercial y operativo de **SOMOS FORMA** (La Rioja, Argentina).

## Versión candidata del piloto · 04/11/2026

- Correcciones locales sin publicar: XSS en `app.js`, acceso a Caja para el rol cajero, cierre de sesión, permisos de inventario (`20261104140000`), `forma_create_order` con `extensions.digest` (`20261104130000`), consolidación de pagos (`20261104120000`), migraciones duplicadas renombradas, íconos PWA y versiones de caché.
- Pruebas locales en PostgreSQL 17: reconstrucción desde cero, 59/59 pruebas funcionales, permisos de inventario 14/14. La prueba integral con Supabase real sigue pendiente.
- Documentos: [Roadmap](docs/ROADMAP_SISTEMA_FORMA.md) · [Puesta en marcha](docs/PROCEDIMIENTO_PUESTA_EN_MARCHA.md) · [Guía para el equipo](docs/GUIA_OPERACION_PILOTO.md).

## Estado verificado · 20/10/2026

- Repositorio privado: `juli007kk-hash/SISTEMAFORMA`.
- Rama de trabajo: `desarrollo/sprint-02-consolidacion`. Los cambios de este ciclo quedan en esta rama.
- Producción permanece fuera de alcance: no cambiar `main`, el Supabase de producción ni el sitio de producción.
- Supabase de pruebas: proyecto `exlrbhwrsqncxjrknpnn`.
- Sitio de desarrollo: https://sistemaforma.pages.dev/ (Cloudflare Pages), enlazado a `desarrollo/sprint-02-consolidacion`. Informes fue corregido en el build (`846dcf2`) y verificado en una captura ADMIN. Consultar los **check-runs** de GitHub para confirmar despliegues: los estados combinados pueden estar vacíos aunque Cloudflare haya publicado.
- Netlify de pruebas es un despliegue separado: su último deploy registrado es `6ad580b8f692e79a755a5636`, asociado a la rama `desarrollo/sprint-02-consolidacion` y al commit anterior `2683b1ba2aba5b00b1efbb2f9de142e7123cd29d`; la URL requiere inicio de sesión del equipo. No asumir que ambos sitios comparten artefacto o versión.

## Estado funcional

Los archivos de la rama incluyen catálogo y pedidos, administración de precios y usuarios, pagos, caja, inventario, producción, entregas, preventistas y recetas de materiales. Que un módulo exista en el código no significa que todos sus flujos hayan sido probados en la interfaz.

Ya se comprobó visualmente y con operaciones de prueba el flujo de pedidos, pagos, caja y producción, incluido el pedido de prueba #5. No repetir esa secuencia salvo que un cambio la afecte.

### Recetas de materiales

- Migración `202610190021_forma_material_recipes.sql` aplicada a Supabase de pruebas.
- `recipes.js` está incluido en `index.html`; `production.js` muestra el consumo previsto y confirma antes de terminar un trabajo.
- La finalización del trabajo invoca el descuento de receta en la misma transacción, con bloqueo de stock e idempotencia.
- Prueba transaccional ejecutada sobre el pedido de prueba #5 y revertida al finalizar:
  - Con receta y stock suficiente: descontó la cantidad calculada y creó una aplicación y un movimiento de consumo.
  - Reintento: informó que la receta ya estaba aplicada y no repitió el descuento.
  - Stock insuficiente: bloqueó la finalización y revirtió el intento parcial.
  - Sin receta: terminó sin crear consumos.
- Verificación posterior: el pedido #5 continúa entregado; el trabajo continúa terminado; el stock sigue en 8; no quedaron recetas, aplicaciones ni consumos de la prueba.

## Informes operativos · primera versión · 19/10/2026

- Migración `20261019172151_forma_admin_reports.sql` aplicada a Supabase de pruebas.
- La consulta es de solo lectura, requiere rol ADMIN, limita el rango a 366 días y usa fechas locales de La Rioja.
- Incluye pedidos y estados, cobros por medio de pago, productos vendidos, cierres de caja, producción, entregas, stock bajo y comisiones.
- `reports.js` está integrado en la pestaña Admin y los archivos `index.html` y `app.js` conectan la nueva vista.
- Validaciones ejecutadas: respuesta completa como administrador, rechazo del perfil vendedor, permiso denegado a `anon`, y sintaxis de los dos archivos JavaScript correcta.
- La falta de publicación de `reports.js` quedó corregida al incluirlo en `scripts/build-cloudflare.mjs`. La captura posterior mostró los indicadores cargados. No repetir el diagnóstico de módulo ausente.
- La comprobación visual de Informes ya se realizó; no equivale a una auditoría completa de todos los filtros.

## Entregas y delivery · 20/10/2026

- Migraciones aplicadas solo a pruebas:
  - `20261020172837_forma_delivery_integrity.sql`.
  - `20261020173131_forma_delivery_order_state_guard.sql`.
- Acceso a las RPC rechazado si falta sesión o perfil activo. El repartidor solo consulta y modifica sus entregas.
- Actualizaciones sin cambios devuelven `unchanged` y no duplican eventos; el historial compara también dirección, zona, observaciones y receptor.
- Entregas terminadas protegidas contra cambios; los reintentos idénticos no alteran datos.
- Reparto requiere responsable y dirección. Finalizar exige saldo cancelado y receptor.
- Los pedidos con delivery deben registrar salida y entrega mediante reparto; un cambio directo desde Pedidos no puede omitir ese recorrido. Los retiros pagados siguen habilitados.
- El tablero prioriza trabajos abiertos antes que entregados dentro del límite existente de 150 registros. Queda pendiente paginar el historial para consultar volúmenes mayores.
- `delivery.js` guía la secuencia, valida campos antes de enviar y distingue cambios de reintentos. `delivery-guard.js` orienta los envíos a Entregas.
- Prueba ejecutada: `supabase/tests/delivery_integrity.sql`. Diez grupos de comprobaciones: incorporación única; bloqueo de envío directo y retiro permitido; asignación sin duplicados; historial de dirección; aislamiento del repartidor; salida a enviado; deuda bloqueada; receptor, entrega y cierre; perfiles ausentes/inactivos; permisos de anon.
- Prueba aislada con usuarios y pedidos temporales, siempre revertida; cantidades finales: 6 pedidos, 0 entregas, 8 eventos, 3 usuarios y 3 perfiles. No se alteraron pedidos existentes ni se enviaron mensajes.
- JavaScript verificado por sintaxis y ejecución de manejadores con DOM simulado: responsable, dirección, saldo, receptor y envío válido; guardia de pedidos distingue delivery y retiro.
- Cloudflare confirmó publicación exitosa del commit de interfaz `6300daf`; el control de estructura de GitHub también pasó. Las publicaciones posteriores se comprueban mediante check-runs.
- Pendiente: comprobación visual del módulo publicado en una sesión real. Las pruebas de manejadores no sustituyen una prueba de navegador.
- Asesores de seguridad ejecutados: las RPC usan SECURITY DEFINER para operar con tablas cerradas por RLS; se verificaron los controles de acceso de Delivery. La revisión de permisos del resto de módulos continúa pendiente. Referencia: https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable
- El asesor informa protección de contraseñas filtradas desactivada; revisar antes de la puesta en producción: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

## Preventistas y trabajo sin conexión · 20/10/2026

- Migración `20261020174348_forma_representative_access_guards.sql` aplicada únicamente al Supabase de pruebas. Las cuatro RPC de preventistas y tasas rechazan sesiones sin perfil activo.
- Pruebas reversibles en `supabase/tests/representative_integrity.sql`: habilitación; tasa idempotente; atribución del pedido; comisión sobre subtotal; cambios/suspensión no retroactivos; cancelación sin comisión; aislamiento entre preventistas; rechazo de administración por un preventista y de pedidos de preventistas deshabilitados; rechazo de perfiles ausentes/inactivos.
- No se configuraron tasas comerciales reales ni se habilitaron usuarios reales. Después del rollback quedan 6 pedidos, 3 usuarios, 0 preventistas y 0 tasas.
- Corregido fallo de `requestId` fuera de alcance que impedía guardar pedidos offline.
- Los pedidos se guardan antes de enviarlos, con identificador estable y propietario. Los reintentos usan ese identificador y la RPC existente valida idempotencia.
- La sincronización evita ejecuciones simultáneas en la misma pestaña y vuelve a leer la cola al retirar un pedido confirmado, conservando nuevas entradas. No envía pendientes de otra cuenta ni entradas antiguas sin propietario.
- Una respuesta perdida conserva el pedido. Un rechazo HTTP 4xx durante la creación restaura el carrito si continúa vacío y la cuenta es la misma.
- Perfil offline guardado por usuario únicamente tras una consulta online de un perfil activo. Un fallo de red al renovar sesión no elimina las credenciales. Esto permite preparar pedidos offline, pero el servidor vuelve a comprobar permisos al sincronizar.
- Preventistas muestra los pendientes locales y sus errores. Las comisiones se consultan online.
- Service worker actualizado: prepara los 10 scripts exactos referenciados por index.html, incluidos sus parámetros de versión; mantiene páginas de acceso del personal y cliente separadas; prepara imágenes de catálogo cuando existe conexión. No cachea llamadas a la API ni escrituras.
- Pruebas con DOM y red simulados: guardado offline, respuesta perdida, cola por propietario, sincronización simultánea con nuevas entradas, falta de espacio local, inicio offline con sesión vencida y rechazo de precio restaurando carrito. Sintaxis de los tres JS válida.
- Prueba de worker simulada: los 10 scripts de index se incluyen, fallback de navegación correcto y solicitudes externas/POST excluidas. Falta validar con navegador real y en la tablet, incluidos almacenamiento y descarga efectiva de imágenes.
- Pendientes de operación: configurar usuarios y tasas reales; resolver de forma asistida pedidos antiguos sin propietario y pendientes cuyo precio haya cambiado. Estos registros se conservan, no se reasignan ni se reprician automáticamente.
- Límites existentes: tablero 100 pedidos y vista de comisiones 200; el resumen de comisiones actual corresponde a esos 200. Revisar paginación y totales globales antes de usar volúmenes mayores.
- Asesor de seguridad ejecutado; persisten advertencias generales documentadas en la sección Delivery. No equivale a una auditoría completa de permisos de la aplicación.

## Revisión de pendientes con precios actualizados · 21/10/2026

- Preventistas incorpora «Reintentar / revisar precio» para pendientes de la cuenta actual. Primero reintenta la versión guardada para recuperar un pedido que ya hubiera sido aceptado.
- Ante PRICE_CHANGED o DELIVERY_PRICE_CHANGED consulta el catálogo online y muestra importes anteriores/nuevos, pago conservado, saldo y estado. El usuario confirma antes de enviar la propuesta; puede volver sin cambiarla.
- Conserva el mismo identificador de idempotencia y guarda las versiones previas. Si otra pestaña aceptó una versión anterior, recupera ese resultado sin generar otro pedido.
- Si el anticipo resulta insuficiente, un pedido confirmado pasa a esperando_confirmacion. Un total menor al pago, productos no disponibles o una cotización con pago requieren revisión administrativa.
- Pruebas simuladas: ocho casos de lógica (recálculo, pago superior, paquetes, respuesta perdida, recuperación de versión aceptada, revisión obsoleta, propietario y recuperación previa); botones de vista previa, volver y confirmación con DOM simulado. Sintaxis JS verificada.
- El sitio Cloudflare abre la pantalla de ingreso. Este navegador no tiene sesión iniciada: la prueba visual autenticada y en tablet sigue pendiente. No se crearon pedidos, pagos ni movimientos para esta verificación.
- No se modificó Supabase ni producción. Las entradas antiguas sin propietario siguen conservadas y sin reasignar.

## Permisos de Caja y Producción · 21/10/2026

- Reproducido en staging: una sesión autenticada sin perfil podía consultar Caja, Producción y materiales. La causa era `NULL NOT IN (...)`, que no activa el rechazo dentro de un IF.
- Aplicada `20261021035439_forma_module_access_guards.sql`: nueve RPC ahora exigen usuario y rol activo reconocido, con rechazo SQLSTATE 42501. Se conservan los roles comerciales existentes y el resto de la lógica.
- Prueba ejecutada: `supabase/tests/module_access_guards.sql`, 135 casos (21 permitidos, 114 bloqueados), con rol Postgres authenticated/anon real y perfiles temporales. Cubre seis roles activos/inactivos, perfil ausente y sesión ausente. Las operaciones de escritura usan argumentos inválidos y verifican que solo los roles permitidos alcancen la validación de negocio; no equivale a repetir los procesos operativos completos.
- Rollback confirmado: antes y después quedan 3 usuarios, 6 pedidos, 7 pagos y 1 movimiento de stock. Ningún dato comercial modificado.

| Operación comprobada | Roles permitidos con perfil activo |
| --- | --- |
| Consultar, abrir, cerrar caja y registrar movimiento manual | admin, cashier |
| Consultar/actualizar producción y previsualizar recetas | admin, seller, production |
| Consultar materiales y registrar consumo manual | admin, production |

### Alcance pendiente de la revisión
- Esta prueba cierra los controles de entrada de las nueve RPC, no toda la auditoría.
- Acceso directo por RLS a entregas asignadas, registro del preventista y comisiones: cerrado y probado en la sección siguiente.
- Revisar transiciones directas de estado de pedidos por rol, permisos de columnas, endpoints de administración/cliente y Storage.
- La función administrativa de perfiles y la aplicación interna de recetas no son ejecutables por anon/authenticated según ACL comprobadas.
- Asesores: 16 tablas cerradas por RLS sin políticas (uso por RPC), 25 avisos de funciones SECURITY DEFINER accesibles a authenticated y protección de contraseñas filtradas desactivada. Los avisos de RPC no se eliminan quitando los permisos que requiere la app; necesitan validar cada control interno.
- Referencias: [funciones privilegiadas](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable), [tablas sin políticas](https://supabase.com/docs/guides/database/database-linter?lint=0008_rls_enabled_no_policy), [contraseñas filtradas](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

## Acceso directo a entregas y comisiones · 21/10/2026

- Reproducida lectura de tres registros propios por un perfil inactivo antes del cambio, en una transacción revertida.
- Aplicada en staging la migración `20261021041153_forma_owned_data_access_guards.sql`. Tres políticas SELECT ahora exigen rol activo además de propiedad. Delivery: admin o delivery asignado. Preventistas/comisiones: admin o representative propietario. No se amplían grants ni permisos de escritura.
- `supabase/tests/owned_data_access_guards.sql`: 49 comprobaciones aprobadas con rol Postgres authenticated/anon, seis roles comerciales activos e inactivos, sin perfil, sin sesión, aislamiento de registros ajenos y acceso administrativo.
- Suspender habilitación comercial (`forma_representatives.active=false`) conserva lectura de comisiones históricas si el perfil sigue activo; desactivar el perfil bloquea acceso.
- Fixtures revertidos. Estado final: 3 usuarios, 6 pedidos, 7 pagos, 1 movimiento de stock, 0 entregas, 0 preventistas y 0 comisiones. No se cambiaron registros reales ni producción.
- Asesor de seguridad ejecutado: permanecen las mismas categorías documentadas (RLS sin políticas para tablas cerradas, RPC SECURITY DEFINER y protección de contraseñas filtradas). Esta corrección no completa la revisión de estados directos de pedidos, endpoints ni Storage.
- Siguiente bloque: revisar restricciones de columnas y transiciones de pedidos por rol; luego continuar exportación de informes y validaciones visuales pendientes.

## Próximos pasos

1. Validar el uso sin conexión y la revisión de precios en navegador/tablet con sesión iniciada; definir recuperación asistida de entradas antiguas sin propietario.
2. Completar la matriz de permisos del resto de módulos y cerrar los hallazgos comprobados.
3. Configurar insumos y recetas con datos reales del negocio. Actualmente hay un insumo activo (Papel A4 75 g, 8 resmas) y ninguna receta; no inventar consumos.
4. Comprobar visualmente Delivery y completar paginación del historial.
5. Continuar exportación de informes y revisión integral antes de habilitar producción.

## Reglas de seguridad

- No editar ni desplegar a producción.
- No modificar `main` durante el desarrollo.
- No guardar claves privadas, tokens ni archivos `.env` en el repositorio.
- Usar solo la clave pública de Supabase en el navegador.
- No crear pedidos, pagos ni movimientos ficticios persistentes para probar. Preferir una transacción que se revierta cuando el caso lo permita.
