# Lanzamiento operativo V1.0: de FORMA PRUEBAS a una versión estable

**Fecha:** 21/11/2026.
**Alcance:** revisión de la estrategia aprobada contra las funciones existentes. No se desarrolló nada nuevo.

## 1. ¿El sistema actual soporta la estrategia?

| Necesidad | Cómo se resuelve hoy | ¿Bloquea? |
|---|---|---|
| Activar productos aprobados | Carga maestra (CARGAR) o Admin → Catálogo | No |
| Pendientes fuera de la venta | En la base nueva no se cargan (acción PENDIENTE). Un producto creado después se desactiva, o se carga «a cotizar»: solo entra por presupuesto. El puesto muestra solo productos activos | No |
| Discontinuados | No se migran. Si existen, «Desactivar» conserva el historial | No (ver P1-1) |
| Stock inicial y reposiciones | Conteo en la planilla (hoja F) o en Inventario. Compra o reposición con referencia y costo (trazabilidad local, falta publicar). Un artículo con stock 0 no se puede vender | No, después de P0-1 |
| Precios | Catálogo, con historial automático. Los pedidos guardan su precio | No |
| Costos | Costo opcional (vacío = desconocido) que no impide vender. Historial de costos (local) | No (ver P1-2) |
| Productos nuevos en el día a día | Admin → Catálogo: alta rápida de artículo con stock, o producto o servicio con variantes. Solo administración | No |
| Servicios sujetos a presupuesto | Precio «a cotizar» o variante sin precio → presupuesto, bandeja de presupuestos y precio especial por renglón. No se puede cobrar sin aprobar | No |
| Producir sin duplicar consumos | La receta se aplica una vez por trabajo. Un producto descuenta stock directo **o** por receta, nunca las dos cosas. Encuadernados por copia (corrección local) | No, después de P0-1 |
| Historial comercial | Nada se borra: desactivación, historial de precios y de costos, movimientos de stock y eventos de pedido | No |

## 2. Necesidades clasificadas

### P0: antes de operar con FORMA PRODUCCIÓN
1. ~~Terminar las pruebas locales pendientes.~~ **Hecho el 21/11.** Resultados:
   - trazabilidad 23/23 y encuadernados 19/19;
   - regresión completa sin fallas;
   - carga correcta con reintento sin cambios;
   - planilla con errores rechazada entera;
   - base limpia con las reglas de cobro conservadas (11/11).
2. **Actualizar la construcción de FORMA PRODUCCIÓN** (`12_construir_forma_produccion.ps1`). Es un ajuste de las herramientas existentes, no una función nueva:
   - el manifiesto termina en `20261113140000` y faltan las 10 migraciones posteriores (presupuestos, códigos, stock, reventa, Paquete A, política comercial, caja individual, motor de precios, catálogo, recetas y trazabilidad);
   - hoy exige «datos maestros» exportados con productos; con la estrategia nueva tiene que crear **solo el esquema** y dejar el catálogo a la carga maestra;
   - hay que repetir el ensayo local completo: construir, cargar la planilla y hacer una venta de prueba revertida.
3. **Primer administrador.** En un proyecto nuevo los usuarios nacen inactivos. Hay que activar a Julián como administrador con un paso controlado. Los demás (Lulú, Vani, producción) se activan desde Equipo con su rol y su habilitación de caja.
4. **Conectar la pantalla a FORMA PRODUCCIÓN.**
   - `config.js` apunta hoy a FORMA PRUEBAS. Hace falta otra configuración para producción, solo con la clave pública.
   - Hay que decidir **en qué dirección y en qué rama** se publica la versión operativa. El sitio principal hoy no se toca.
5. **Respaldo diario y prueba de restauración** de FORMA PRODUCCIÓN desde el primer día, con los mismos scripts adaptados al proyecto nuevo.

### P1: después del lanzamiento, en las primeras semanas
1. **Reserva de códigos discontinuados.** Como los discontinuados no se migran, su código queda libre y alguien podría reutilizarlo por pantalla. Mientras tanto: usar un prefijo nuevo para los códigos nuevos y conservar la hoja H como registro.
2. **Costo desconocido en pantalla.** «Costo estimado del stock» (Inventario) y la ficha del catálogo muestran como $0 los ítems sin costo, lo que da una suma incompleta como si fuera completa. Mientras tanto, no usar ese número como valuación. **No hay ningún cálculo de rentabilidad** que pueda engañar.
3. **Aumento masivo de precios.** Hoy se cambia variante por variante, o con la planilla y la carga controlada.
4. **Recetas.** Activarlas solo con el insumo contado. Si a una receta le falta stock, producción no puede terminar el trabajo: la falla es segura (no descuenta de más), pero frena el trabajo.

### P2: funciones futuras
Proveedores y compras con comprobante · rentabilidad · ubicaciones · conversión de unidades · consulta pública para la web y WhatsApp · pantalla de historial de precios.

## 3. Carga inicial mínima

- **Fuente:** `C:\FORMA\carga_maestra\PLANILLA_MAESTRA_SISTEMA_FORMA.xlsx` (se conserva como fuente de revisión).
- **Se carga solo:**
  - productos y servicios **CARGAR** con clasificación, precio aprobado o modalidad «a cotizar», y sus variantes;
  - artículos de reventa **solo si tienen conteo verificado**; sin conteo quedan en PENDIENTE (no se venden);
  - insumos **solo los que se van a controlar**, con su conteo.
- **No se carga:** pendientes, discontinuados, históricos ni recetas. Las recetas se activan después, por pantalla, insumo por insumo contado.
- **Costos:** solo los conocidos. El resto queda vacío.
- **Después:** todo se administra desde el sistema (catálogo, inventario, precios y costos, con historial), o con la misma planilla y la simulación previa. No hace falta rehacer la carga.

## 4. Qué tienen que aprobar antes de crear FORMA PRODUCCIÓN

- [ ] **Planilla revisada** por Julián y Lulú: acción y clasificación de cada fila, códigos faltantes y precios aprobados. La simulación tiene que decir «LISTA PARA CARGAR».
- [ ] **Qué artículos de reventa e insumos entran con conteo el primer día**, y la fecha y responsables del conteo.
- [ ] **Publicar en FORMA PRUEBAS** las migraciones `20261120120000` (encuadernados) y `20261121120000` (trazabilidad), con el procedimiento habitual (respaldo, controles, push solo del piloto), y la prueba de Vani sobre esa versión.
- [ ] **Autorizar el ajuste del script de construcción** (P0-2) y su ensayo local.
- [ ] **Crear el proyecto Supabase FORMA PRODUCCIÓN** (nombre, región, plan) y quién guarda la contraseña de la base.
- [ ] **Usuarios definitivos y roles:** quién es administrador, quién vende, quién tiene caja y quién produce.
- [ ] **Dirección y rama de publicación** de la versión operativa, y fecha de corte (desde cuándo se deja de usar el sistema anterior).
- [ ] **Medios de pago** del primer día (los actuales: efectivo, transferencia, QR, débito y crédito), y la política vigente: seña del 50 % por encima de $50.000 y recargo por cuotas, que ya está en el sistema.
- [ ] **Responsable y horario del respaldo diario.**
