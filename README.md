# SISTEMA FORMA — Desarrollo

Sistema comercial y operativo de **SOMOS FORMA** (La Rioja, Argentina).

## Estado verificado · 19/10/2026

- Repositorio privado: `juli007kk-hash/SISTEMAFORMA`.
- Rama de trabajo: `desarrollo/sprint-02-consolidacion`. Los cambios de este ciclo quedan en esta rama.
- Producción permanece fuera de alcance: no cambiar `main`, el Supabase de producción ni el sitio de producción.
- Supabase de pruebas: proyecto `exlrbhwrsqncxjrknpnn`.
- Interfaz de pruebas conocida: https://sistemaforma.pages.dev/. La relación exacta entre ese despliegue y otros sitios de prueba no está confirmada; verificarla antes de atribuirle un commit.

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

## Próximos pasos

1. Verificar la versión publicada en el sitio de pruebas y confirmar qué rama o commit la alimenta. No asumir que Cloudflare Pages y Netlify publican el mismo código.
2. Probar en la interfaz el alta de una receta y la vista previa en producción, usando únicamente datos de prueba acordados. La prueba de base de datos anterior no sustituye esta comprobación visual.
3. Revisar permisos y flujos de caja, inventario, entregas y preventistas con sus roles; registrar como pendiente lo que no se haya probado.
4. Avanzar con informes operativos y comerciales, luego de revisar qué métricas y tablas ya ofrece el sistema.

## Reglas de seguridad

- No editar ni desplegar a producción.
- No modificar `main` durante el desarrollo.
- No guardar claves privadas, tokens ni archivos `.env` en el repositorio.
- Usar solo la clave pública de Supabase en el navegador.
- No crear pedidos, pagos ni movimientos ficticios persistentes para probar. Preferir una transacción que se revierta cuando el caso lo permita.
