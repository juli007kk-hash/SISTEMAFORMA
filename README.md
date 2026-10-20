# SISTEMA FORMA — Desarrollo

Sistema comercial y operativo de **SOMOS FORMA** (La Rioja, Argentina).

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

## Próximos pasos

1. Revisar Preventistas, comisiones y funcionamiento sin conexión; comprobar permisos con perfiles ausentes/inactivos.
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
