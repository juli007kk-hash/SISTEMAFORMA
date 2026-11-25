# Informe de cierre: SISTEMA FORMA V1.0

**Fecha:** 25/11/2026.

**Alcance:** respuesta a la orden ejecutiva de cierre, estabilización, instalación y habilitación.

**Convención:** «ejecutado» = hecho y verificado hoy. «Preparado» = listo, pero no ejecutado.

## 1. Versión y commit final

| | |
|---|---|
| Rama | `piloto-20261106` |
| Commit publicado | `bf76df3`: correcciones de ticket y caja, y suites |
| Commit local sin publicar | `f7170e0`: solo documentos; no cambia la pantalla |
| URL | https://piloto-20261106.sistemaforma.pages.dev |
| Base | FORMA PRUEBAS |
| Service Worker | `forma-staging-v21-20261125-tk` |
| Verificación del despliegue | Siete archivos publicados (`index.html`, `sw.js`, `operacion.js`, `app.js`, `pos.js`, `production.js`, `cash.js`), idénticos byte a byte al commit. Carga sin errores de consola |
| Punto de recuperación | `C:\FORMA\respaldos\punto_20261125`: copia de trabajo, scripts, `repo.bundle` y etiqueta local `respaldo-20261125` |

## 2. Correcciones realizadas

1. **Impresión del ticket (incidente del 23/11, venta #34):**
   - **Causa probable:** el ticket se imprimía desde una ventana emergente, con impresión y cierre automáticos. Esa ventana comparte el proceso con la pantalla principal; si el diálogo quedaba detrás, el puesto parecía congelado.
   - **Corrección:** ticket y orden de producción se imprimen desde un marco oculto de la misma pantalla. Cancelar o no tener impresora no bloquea nada, la reimpresión desde Pedidos no vuelve a cobrar y el ancho de 58 u 80 mm se respeta.
   - **Comprobado** con un servidor simulado: impresión, reimpresión, falla con aviso, pantalla usable y sin ventanas emergentes.
   - **Falta la prueba física.**
2. **Caja con esperado negativo:**
   - **Caso confirmado en FORMA PRUEBAS:** egreso en efectivo de $20.000, motivo «varios», el 23/11 a las 10:57, en la caja de Vanina abierta con fondo $0.
   - Los traspasos ya estaban limitados; los egresos y retiros no.
   - **Migración `20261125120000`:** un egreso o retiro en efectivo no puede superar el efectivo de la caja (descontando los traspasos pendientes). Los ajustes de administración siguen permitidos.
   - **Movimientos históricos:** no se borraron ni modificaron. **Esa caja sigue abierta con −$20.000:** la cierra administración con su motivo.
3. **Pantalla negra (Producción):**
   - **No reproducible. Causa no determinada.**
   - Posible relación con la misma ventana emergente: «Imprimir orden» de Producción la usaba y ya no.
   - **No se atribuye al código sin evidencia.** Si se repite, registrar la incidencia con captura y hora.
4. **Fecha del 23/11:** verificada en la prueba manual. No es un defecto.

## 3. Pruebas ejecutadas hoy

| Dónde | Qué | Resultado |
|---|---|---|
| Base local (`forma_test_b`), todo revertido | 19 suites: `cierre_v1` 21, auditoría preoperativa 34, tarjetas 13, trazabilidad 23, recetas 19, puesto de venta 40, catálogo 35, motor de precios 30, caja individual 69, paquete A 63, presupuestos 48, mostrador 51, stock 42, reventa 13, aceptación 54, permisos 135, datos propios 49, entregas 10, preventista 26 | **775 aprobadas, 0 fallidas** |
| FORMA PRUEBAS, transacción revertida | E2E del servidor: puesto 40, tarjetas 13, recetas 19, trazabilidad 23, `cierre_v1` 21 | **116 aprobadas, 0 fallidas.** Conteos antes y después idénticos (12 pedidos, 11 pagos, 9 cajas), 0 usuarios de prueba restantes |
| Navegador, servidor simulado | Impresión del ticket: reimpresión, falla de impresora, 58 y 80 mm | Correcto |
| Navegador, piloto publicado | Carga, versión del Service Worker e impresión nueva activa | Correcto |

**Cubierto por `cierre_v1` (caso pedido #33, reproducido sin tocar el real):**
- presupuesto sin trabajo;
- aceptado y pagado → un solo trabajo «En cola» aunque el tablero se abra tres veces;
- en producción → terminado → «listo»;
- sin receta, sin consumo;
- terminar dos veces no duplica;
- entrega sin deuda con un único cobro;
- con receta, consume una sola vez.

**Confirmado por las suites:**
- productos inactivos no se venden;
- precios del servidor;
- historial de precios;
- ventas sin acceso a administración;
- permisos en el servidor;
- la importación no duplica (motor de carga, suite del 21/11 y regresión).

**Resultados históricos, no repetidos hoy:** pruebas de la interfaz con doble clic (21/11) y simulación de la carga maestra (21/11).

## 4. Estado de FORMA PRUEBAS

- Migración `20261125120000` aplicada con controles. Pedidos, pagos, caja, stock y precios sin cambios. Políticas: 26.
- Respaldo `forma_pruebas_20261125.dump` (SHA-256 `78CECD93…AEF1`), restaurado en `forma_restore_20261125`.
- Sigue siendo la base del piloto. Contiene datos de prueba: **no se usa para ventas reales**.
- **Pendiente heredado:** 15 migraciones aplicadas por script no figuran en el historial de Supabase (P1-9).

## 5. Estado de FORMA PRODUCCIÓN

- **No existe todavía.** Crearla requiere la aprobación de Julián (`PREPARACION_FORMA_PRODUCCION_V1.md`, sección 5).
- **Ensayo local ejecutado completo:**
  1. construcción con el manifiesto de 45 migraciones;
  2. respaldo `pg_dump` con huella;
  3. restauración en otra base;
  4. verificación.
- **Resultado del ensayo:** original y restaurada idénticas:
  - 45 migraciones, la última `20261125120000`;
  - 26 políticas, 103 funciones y 41 tablas;
  - 0 productos, pedidos, pagos, clientes, cajas y movimientos; 5 medios de pago;
  - límite de egresos activo;
  - sin acceso anónimo a caja, inventario ni costos.

## 6. Productos cargados

**Ninguno.**
- **Planilla Maestra:** 49 servicios y 122 variantes precargados, **0 filas marcadas CARGAR** y clasificación vacía.
- **Censo del 22/11:** 0 unidades contadas, sin códigos, promociones en «REVISAR».
- **Tarifas de envío vigentes:** sin decidir.

Cargar ahora implicaba inventar datos. Qué falta por grupo: `PREPARACION_FORMA_PRODUCCION_V1.md`, sección 2.

**Dos locales:** el sistema lleva un stock único por artículo. Se documentó un procedimiento manual (stock total y hoja de traslados); no se simula la función.

## 7. Usuarios configurados

**Ninguno en producción**, porque la base no existe. Plan:
- **Julián:** administración (paso controlado).
- **Lulú:** administración (desde Equipo).
- **Vani:** ventas con caja (desde Equipo).

Cada persona usa su propia cuenta; los usuarios nuevos nacen inactivos.

## 8. Respaldos y restauración comprobada

| Respaldo | Restauración |
|---|---|
| FORMA PRUEBAS (25/11) | Comprobada en local (`paso2:0`) |
| Ensayo de producción | Comprobada, con conteos idénticos |
| Código | `repo.bundle` verificado y copia de trabajo comprimida |

**Pendiente:** el respaldo diario de FORMA PRODUCCIÓN, cuando exista.

## 9. Ticketera y lector

**Sin prueba física.** No se afirma que funcionen. El procedimiento exacto está en `INSTALACION_PUESTO_MOSTRADOR_V1.md` (puntos 5 y 6):
- ticket de prueba;
- cancelar;
- reimprimir;
- escaneo en el Bloc de notas y en Venta rápida.

## 10. Qué se puede usar desde mañana

**En el piloto (FORMA PRUEBAS), solo práctica con datos ficticios:**
- sesión supervisada con Vani (`PRUEBA_VANI_V1.md`);
- aceptación comercial en pantalla (`ACEPTACION_COMERCIAL_V1.md`);
- prueba física de la ticketera y el lector.

**Operación real:** solo después de los pasos 1 a 4 de la sección siguiente.

## 11. Restricciones y pendientes no bloqueantes

**Vigentes:**
- transferencia, QR y tarjeta, solo acreditados;
- talonario ante un corte de internet;
- ninguna entrega con saldo;
- envíos solo con tarifas del catálogo;
- cancelación de un envío por administración;
- usar solo la dirección del piloto, no `sistemaforma.pages.dev`.

**P1 sin cambios** (`BLOQUEANTES_Y_PLAN_DE_CORRECCION_V1.md`):
- simultaneidad real;
- recuperación de contraseña;
- conciliación por medio;
- costo de stock parcial;
- aumento masivo de precios;
- registro de migraciones;
- scripts fuera del repositorio.

**Nuevos P2:**
- un reintegro en efectivo no está limitado al efectivo de la caja (lo hace solo administración);
- un producto sin clasificación se puede vender si se carga a mano.

**Camino a la operación real (orden):**
1. ⚠ Aprobación: crear FORMA PRODUCCIÓN y construir el esquema.
2. Aprobación comercial del Grupo 1 en la planilla: CARGAR, clasificación, precios y tarifas de envío.
3. Carga en simulación → aplicación → respaldo.
4. Cuentas de Julián, Lulú y Vani.
5. ⚠ Cloudflare apuntando a producción.
6. Aceptación de los 12 casos, la ticketera y el lector en el puesto.

## 12. Instrucciones para Vani

`docs/MANUAL_VANI_V1.md`: abrir la caja, vender, presupuestos, verificar pagos, pedidos, producción y entregas, egresos y traspasos, cierre, corte de internet y cómo informar errores. Indica qué requiere administración.

**Incidencias:** `docs/REGISTRO_INCIDENCIAS_V1.md`.

## Decisión

**NO APTO: BLOQUEANTES IDENTIFICADOS** para operación real el 26/11.

No son defectos de software abiertos: el código no tiene P0, con 775 + 116 pruebas aprobadas y la versión publicada idéntica a la auditada. Son tres condiciones de habilitación de la propia orden que hoy no se cumplen:
1. **FORMA PRODUCCIÓN no existe:** los datos de producción no pueden ser confiables ni la primera venta puede verificarse conectada a ella.
2. **No hay catálogo aprobado para cargar** (0 filas CARGAR, sin conteos).
3. **El puesto del negocio no superó las comprobaciones físicas** (ticketera y lector).

**Lo que sí está habilitado:** la **práctica supervisada en el piloto** con datos ficticios, desde mañana.

Con la aprobación del paso 1 y el Grupo 1 aprobado en la planilla, la habilitación real requiere los pasos 3 a 6; ninguno necesita desarrollo nuevo.
