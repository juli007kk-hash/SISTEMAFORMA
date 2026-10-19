# SISTEMA FORMA — Desarrollo

Sistema comercial y operativo de **SOMOS FORMA** (La Rioja, Argentina).

## Estado verificado · 19/10/2026

- Repositorio privado: `juli007kk-hash/SISTEMAFORMA`.
- Rama de trabajo: `desarrollo/sprint-02-consolidacion`. Los cambios de este ciclo quedan en esta rama.
- Producción permanece fuera de alcance: no cambiar `main`, el Supabase de producción ni el sitio de producción.
- Supabase de pruebas: proyecto `exlrbhwrsqncxjrknpnn`.
- Interfaz que muestran las capturas: https://sistemaforma.pages.dev/ (Cloudflare Pages). El archivo `/reports.js` no se entrega como JavaScript en ese sitio; una solicitud directa devuelve la pantalla de acceso.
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
- Las capturas del 19/10 muestran que la pestaña Informes queda vacía. En `https://sistemaforma.pages.dev/reports.js` se recibe la pantalla de acceso en vez del archivo JavaScript, por lo que el sitio no está entregando ese recurso como módulo (puede ser un archivo ausente o una regla de fallback). El repositorio sí contiene `reports.js` y el script está referenciado en `index.html`.
- Commit `b462b8f`: `app.js` ahora muestra un mensaje visible si el módulo no está disponible; ambos archivos pasaron comprobación de sintaxis.
- Pendiente de publicación y comprobación: verificar en Cloudflare Pages qué rama/artefacto alimenta el sitio de pruebas, publicar todos los recursos necesarios y revisar Informes dentro de una sesión ADMIN.

## Próximos pasos

1. Confirmar qué rama o commit alimenta Cloudflare Pages y publicar el cambio solo en el sitio de pruebas.
2. Revisar con una sesión ADMIN el período actual, un período sin actividad y los filtros de fecha.
3. Revisar la matriz de permisos y completar pruebas de caja, inventario, entregas y preventistas por rol.
4. Continuar con exportación de informes y los módulos que falten después de la revisión funcional.

## Reglas de seguridad

- No editar ni desplegar a producción.
- No modificar `main` durante el desarrollo.
- No guardar claves privadas, tokens ni archivos `.env` en el repositorio.
- Usar solo la clave pública de Supabase en el navegador.
- No crear pedidos, pagos ni movimientos ficticios persistentes para probar. Preferir una transacción que se revierta cuando el caso lo permita.
