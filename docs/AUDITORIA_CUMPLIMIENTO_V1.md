# SISTEMA FORMA INTERNO — Auditoría de cumplimiento V1.0 (16/11/2026)

Auditoría de solo lectura. No se modificó código, Supabase, datos, usuarios ni precios; no hubo push ni publicación.

## 0. Estado verificado hoy

| Control | Resultado |
|---|---|
| Rama `piloto-20261106` (clon local) | `cac9c62`; sobre `85b79e7` solo hay 3 commits de documentación sin publicar |
| Vista previa del piloto | `app.js`, `operacion.js`, `quotes.js`, `production.js`, `sw.js` idénticos byte a byte a `85b79e7` |
| Sitio principal | Sin cambios (`app.js` 42.482 bytes, versión anterior) |
| FORMA PRUEBAS | Migraciones hasta `20261116130000` aplicadas (verificado el 16/11); respaldo `forma_pruebas_20261116_1358.dump` restaurado sin errores |
| Migración de rendiciones V1.1 (`20261106120000`) | Existe en la copia de trabajo, **excluida** del piloto (correcto) |
| Pruebas locales existentes | 14 archivos en `supabase/tests`; no se repitieron (no hubo cambios de código) |

Estados: **IP** implementado y probado · **PA** implementado parcialmente · **PP** pendiente de prueba (operativa o física) · **AU** ausente.

## 1. Matriz de requisitos

| Cód. | Módulo | Estado | Evidencia concreta | Riesgo comercial | Prio. | Corrección mínima | Depende de |
|---|---|---|---|---|---|---|---|
| R01 WhatsApp canal principal | Presupuestos | IP | `forma_quotes_inbox`, `forma_quote_action` (20261114120000); copiar mensaje y `wa.me` en `quotes.js`/`app.js`; `quotes_inbox.sql` 48/48 | Bajo | P2 (automatización) | Ninguna para V1.0. La tabla `forma_notifications` (canal `whatsapp`) ya existe para la integración futura | — |
| R02 Interrumpir y recuperar presupuestos | Nueva venta | IP + PP | Borradores `forma_drafts` y pedido en curso `forma_checkout_form` (`operacion.js`); presupuesto guardado en el servidor (estado `presupuesto`) | Medio: los **borradores viven solo en ese navegador**; si se cambia de computadora o se borra el historial, se pierden | P1 | Procedimiento: si la interrupción es larga, guardar como **Presupuesto** (queda en el servidor). Borradores en servidor: V1.1 | Circuito sin hardware |
| R03 Caja por empleado y turno; traspasos | Caja | **PA** | Índice `forma_one_open_shift` = **una sola caja abierta por sucursal**; `forma_cash_payment_trigger` asigna todo cobro a la única caja abierta, sin importar quién cobra; si no hay caja abierta el cobro queda «sin vincular»; no existe tipo de movimiento «traspaso» (`forma_cash_movements.kind`: opening, payment, expense, refund, adjustment) | Alto si dos personas cobran efectivo a la vez: no se puede atribuir el faltante | P1 (pasa a P0 si hay dos cajas simultáneas desde el día 1) | Temporal segura: **un turno por vez** (abre quien atiende, cierra contando; el siguiente abre con lo recibido) y la caja siempre abierta mientras se cobra. Definitiva: caja por usuario + traspaso registrado | Decisión del negocio: ¿cobran dos personas a la vez? |
| R04 Pagos combinados | Pagos | IP | Varios `payments` por pedido con distinto medio; `forma_register_payment` idempotente y con tope de saldo; prueba F3 (efectivo + transferencia) en `acceptance_circuit.sql` | Bajo | P2 | Hoy se hace en dos pasos (Cobrar una parte al crear + Registrar pago en el detalle). Pantalla de cobro dividido: mejora | — |
| R05 Transferencias solo tras acreditación | Pagos | **PA** | Confirmación «¿Verificaste que está acreditado?» **solo** en `quotes.js:94`; el cobro del detalle (`app.js:352 registerPayment`) y el de Nueva venta no la piden; el pago no guarda «verificado por» | Alto: comprobantes falsos | P1 | Mínima (solo interfaz): la misma confirmación en los otros dos puntos de cobro cuando el medio es Transferencia o QR. Temporal: regla escrita para Vani | — |
| R06 Anticipo y excepciones para habituales | Pedidos | IP (política) / **AU** (excepciones) | 100 % hasta $50.000 y 50 % arriba en `forma_guard_order_status_payments`, `forma_guard_direct_order_transition`, `forma_create_order`, `forma_quote_action`, `forma_production_update`; pruebas F1–F14 54/54. **No hay excepción autorizada** | Medio-comercial: un cliente habitual no puede producir sin anticipo. Seguro (más estricto) | P1 | Función única «anticipo requerido» con excepción autorizada por Julián/Lulú y registrada; hoy la regla está repetida en 5 definiciones SQL y en la interfaz | Desacople (sección 3) |
| R07 Entrega bloqueada con saldo | Pedidos/Entregas | **IP** | `forma_guard_order_status_payments` (`ENTREGA_BLOQUEADA`, trigger en insert/update de `orders`, aplica a todos los roles); `forma_delivery_update` («saldo pendiente»); pruebas F9 y `delivery_integrity.sql` | Cubierto | — | Ninguna | — |
| R08 Descuentos con límites | Ventas | **AU** | No existe campo de descuento; `forma_create_order` rechaza cualquier precio distinto del oficial (`PRICE_CHANGED`) | Comercial (no se pueden hacer descuentos). Seguro: Vani no puede bajar precios | P1 | Temporal segura: no hay descuentos en V1.0. Definitiva: descuento por línea/pedido con tope configurable y autorización | Edición de precios (R18) |
| R09 Anulaciones y devoluciones con autorización | Pedidos/Stock/Caja | **PA** | Devolución de artículos: solo admin (`forma_stock_return`). **Anulación: la vendedora puede cancelar pedidos confirmados, en producción o listos, aunque tengan cobros** (`forma_guard_direct_order_transition` líneas 21–22; botón «Cancelar pedido» en `app.js:331`). No hay registro de reintegro de dinero (el tipo `refund` de caja no lo usa ninguna función) | **Alto**: se anula una venta cobrada sin autorización y el dinero queda sin explicar | **P0** | Solo administración anula pedidos con cobros o en producción (cambio en la función de transición + ocultar el botón); reintegro registrado como movimiento de caja vinculado al pedido | — |
| R10 Modificar pedidos antes de producir | Pedidos | **AU** | Solo `requote` de presupuestos **sin cobro** (`forma_quote_action` línea 102). No hay función para cambiar renglones de un pedido; el único `update public.order_items` es la recotización | Medio: cambios frecuentes por WhatsApp | P1 | Temporal: sin cobro → archivar y presupuesto nuevo; con cobro → agregados como pedido adicional; reducciones → anulación por admin (R09) y pedido nuevo. Definitiva: edición con recálculo e historial | R09 |
| R11 Cambios post-producción = trabajo nuevo | Pedidos | PA | Se logra creando un pedido nuevo; no queda vinculado al original | Bajo | P2 | Campo «pedido de origen» | R10 |
| R12 Entrega completa | Entregas | IP | La entrega es del pedido entero (estado por pedido); los mixtos esperan todos los trabajos (`reventa_sin_produccion.sql` 13/13) | Cubierto | — | Ninguna | — |
| R13 Producción por sector, prioridad, fecha, hora, responsable | Producción | **PA** | Fecha y hora límite (`due_at`) y responsable (`assigned_to`) en `production.js:23,38`; columna `priority` existe en `forma_production_jobs` pero **no se usa** en `forma_production_update` ni en la pantalla; **sector: ausente**; marca URGENTE en notas | Medio | P1 | Temporal: fecha/hora + responsable + URGENTE. Definitiva: sector y prioridad visibles y ordenables | — |
| R14 Errores de producción → merma y consumo adicional | Producción/Inventario | **PA** | Consumo adicional por trabajo: `forma_production_consume_material` (admin/producción, motivo `consumo`, sin causa); merma: motivo `merma` en Inventario (solo admin). No se distingue «error» ni hay informe de mermas | Medio (costos ocultos) | P1 | Temporal: admin registra la merma en Inventario con motivo «Merma» y el n.º de pedido en la nota. Definitiva: causa «error» en el consumo del trabajo | — |
| R15 Recepción por Vani, validación por administración | Inventario | **AU** | `forma_inventory_adjust_stock` y alta de insumos **solo admin** (20261104140000 / 202610180003:21); no hay estado «pendiente de validar»; **no existe tabla de proveedores** | Medio | P1 | Temporal: Vani avisa y admin registra la compra. Definitiva: recepción pendiente + validación + proveedores | — |
| R16 Insumos vendibles sin duplicar stock | Stock | IP + PP | `forma_stock_links` (un ítem, un vínculo por producto), `forma_guard_recipe_vs_stock`, descuento único al confirmar; `stock_fisico.sql` 41/41 | Bajo | — | Ninguna; falta la prueba operativa (circuito) y el conteo real | Circuito, datos de librería |
| R17 Personalizados: base, adicionales, presupuesto especial | Catálogo/Pedidos | **PA** | Precios base y variantes con adicionales (p. ej. «adicional agua» de stickers); líneas «a cotizar» (`is_quote`). **No existe forma de asignar precio a una línea «a cotizar»**: confirmar o enviar queda bloqueado con `COTIZACION_PENDIENTE` (`forma_quote_action` líneas 81 y 91, `forma_guard_direct_order_transition` línea 27) y la recotización solo usa precios oficiales | **Alto**: hoy los trabajos especiales y los productos sin precio cargado (fotocopias 2–9, encuadernado +400 hojas, ploteo por metro) **no se pueden vender** | **P0** | Función para que admin (y Vani con tope) ponga el precio de la línea «a cotizar», con registro de quién y cuándo | — |
| R18 Catálogo, precios, costos y productos desde la interfaz | Administración | **PA** | Precio de variantes (`202610180005`, historial `forma_price_history`), costo de insumos, códigos, tipo operativo, unidad de cobro. **Ausente**: precio base de 15 productos de precio fijo, alta de productos, categorías, variantes y tramos, costo por producto | Alto (precios fijos sin SQL) | **P0** (precio base) / P1 (altas) | P0: editar precio base con historial. P1: alta de productos; temporal: importación inicial controlada desde la planilla | — |
| R19 Finanzas diferenciadas | Informes/Caja | **PA** | Ventas, cobros por medio, saldos y presupuestos: `forma_admin_reports`; efectivo por turno: `forma_cash_snapshot`. **Ausente**: cuentas bancarias, categorías de gasto, retiros personales, proveedores, obligaciones (los egresos son un único tipo `expense` con texto libre) | Medio | P1 (gastos/retiros) / P2 (resto) | Temporal: egresos de caja con prefijo de motivo obligatorio («GASTO:», «RETIRO PERSONAL:», «PROVEEDOR:»); el resto en planilla. Definitiva: módulo Finanzas V1.1 | — |
| R20 Deudas y vencimientos con avisos | Finanzas | **AU** | Sin tablas ni funciones | Medio | P2 (V1.1) | Temporal: planilla/calendario | R19 |
| R21 Presupuestos mensuales, reservas, proyecciones | Finanzas | **AU** | — | Bajo para operar | P2 (V2) | — | R19, R20 |
| R22 Costeo por materiales, tiempo, indirectos con historia | Costos | PA | Recetas con base de consumo, costo de insumos con historial de edición (20261104140000), historial de precios. Tiempo e indirectos: ausentes | Bajo para operar | P2 | — | Datos de costos |
| R23 Segunda sucursal | Núcleo | PA (estructura) / AU (función) | `forma_branches` y `branch_id` en pedidos, insumos, cajas y preventistas. Pero `forma_cash_open` toma «la primera sucursal activa», `forma_create_order` no asigna sucursal, el stock y los informes no filtran por sucursal, los usuarios no tienen sucursal | Ninguno hoy | P2 (V2) | — | Desacople |
| R24 Integraciones y adaptación | Núcleo | PA | Base buena: todo pasa por funciones del servidor, idempotencia, RLS, tipos operativos genéricos, medios de pago en tabla, `app_settings`. Acoplamientos: sección 3 | Ninguno hoy | P2 | — | — |

## 2. Verificaciones especiales

| Tema | Resultado | Evidencia |
|---|---|---|
| Entrega bloqueada ante deuda | **Cumple** sin excepciones, también para admin y para Entregas | R07 |
| Caja individual por usuario y turno | **No cumple**: una caja compartida por sucursal | R03 |
| Pagos mixtos | Cumple (en dos pasos) | R04 |
| Transferencias verificadas | Parcial: solo advierte la bandeja de presupuestos | R05 |
| Modificación de pedidos pagados | **No existe** | R10 |
| Catálogo autoadministrable | Parcial; falta precio base (P0) y altas | R18 |
| Descuentos y autorizaciones | Descuentos ausentes (seguro); **anulación de pedidos cobrados sin autorización** (P0) | R08, R09 |
| Recepción, compras y proveedores | Compras solo admin; sin recepción por Vani ni proveedores | R15 |
| Inventario sin duplicaciones | Cumple (un vínculo por producto, receta y stock excluyentes, descuento único) | R16 |
| Estados de producción | Cumple: en cola, en producción, prueba, aprobado, terminado, bloqueado; pedido pasa a Listo al terminar todo; reventa no entra a Producción. Falta sector/prioridad | R13 |
| Gastos, cuentas por pagar y saldos | Saldos de clientes sí; gastos sin categorías; cuentas por pagar ausentes | R19, R20 |
| Protección de datos | Cumple: RLS por rol, anónimo 401, registro público deshabilitado, cuentas nuevas inactivas, Producción sin importes, Ventas sin costos ni informes | AUDITORIA_LANZAMIENTO_V1 §2 |
| Respaldos | Cumple para FORMA PRUEBAS (respaldo + restauración verificada antes de cada migración). **No existe respaldo de FORMA PRODUCCIÓN**: `1_respaldo_forma_pruebas.ps1` apunta solo a pruebas y no hay rutina periódica | P0 de instalación |

## 3. Acoplamiento de reglas de FORMA al núcleo

Acoplamiento **moderado**. No impide lanzar, pero encarece las excepciones (R06) y la segunda sucursal (R23).

- **Anticipo fijo en el código**: «50.000 / 50 %» repetido en 5 definiciones SQL (`forma_create_order`, `forma_quote_action`, los dos guardias de estado y la política `202610180002`) y en `app.js`. Existe el parámetro `app_settings.production_full_payment_limit = 50000` pero **ninguna función lo lee**.
- **Recargo 12 %** fijo en `forma_create_order` y `forma_quote_action`.
- **Reglas de precio por nombre de producto**: `stickers-etiquetas` (adicional agua), `encuadernado-espiral` y `wire-o` (no multiplican), atributos `cantidad`/`hojas`, `envios` (costo de envío), en `forma_create_order` y `forma_quote_action`.
- **Sucursal única implícita**: `forma_cash_open` elige la primera sucursal activa.
- **Listas cerradas** de roles y estados en restricciones de tabla y en la interfaz.
- A favor: precio validado en un solo lugar del servidor, tipos operativos (`metadata.kind`), base de consumo de recetas, vínculos de stock genéricos y medios de pago en tabla.

Recomendación: al resolver R06 (excepciones de anticipo), centralizar el anticipo en una sola función que lea el parámetro. El resto (reglas de precio en tabla, sucursal por usuario) queda para V1.1/V2.

## 4. Resultados agrupados

### A. Bloqueantes antes de operar

| # | Bloqueante | Tipo |
|---|---|---|
| B1 | R17: asignar precio a líneas «a cotizar» (presupuesto especial) con registro | Corrección chica de código |
| B2 | R18: editar precio base de los 15 productos de precio fijo con historial | Corrección chica de código |
| B3 | R09: anular pedidos con cobros o en producción solo con administración, y registrar el reintegro en caja | Corrección chica de código |
| B4 | Respaldo de FORMA PRODUCCIÓN: script, restauración de prueba y frecuencia acordada | Procedimiento/script, sin función nueva para el usuario |
| B5 | Manifiesto de FORMA PRODUCCIÓN con las 4 migraciones nuevas (+ las de B1–B3) y ensayo de construcción desde cero | Preparación local |
| B6 | Circuito operativo sin hardware en FORMA PRUEBAS | Prueba (autorización) |
| B7 | Pasos de instalación: crear FORMA PRODUCCIÓN, datos maestros, cuentas definitivas, publicación | Autorización |

### B. Mejoras necesarias con solución temporal segura (P1)

R03 caja por empleado (un turno por vez) · R05 aviso de acreditación en todos los cobros · R06 excepciones de anticipo · R08 descuentos (sin descuentos en V1.0) · R10 edición de pedidos (archivar/pedido adicional) · R13 sector y prioridad · R14 mermas por error · R15 recepción por Vani y proveedores · R18 alta de productos (importación inicial) · R19 gastos y retiros con prefijo de motivo · R02 borradores en servidor.

### C. Evolución posterior V1.1 / V2 (P2)

R01 automatización WhatsApp y tienda web · R04 cobro dividido en una pantalla · R11 vínculo con pedido de origen · R19 cuentas bancarias, proveedores y obligaciones · R20 deudas y avisos · R21 presupuestos y proyecciones · R22 costeo por tiempo e indirectos · R23 segunda sucursal · R24 desacople de reglas.

## 5. Plan de cierre (orden por dependencia)

| Etapa | Qué | Requiere |
|---|---|---|
| 1 | Paquete local B1 + B2 + B3 (y R05, que es solo un aviso de interfaz), con pruebas nuevas; las existentes se repiten solo donde cambian las funciones tocadas | Tu aprobación (es funcionalidad nueva) |
| 2 | Respaldo + restauración, aplicación en FORMA PRUEBAS y publicación en el piloto | Autorización |
| 3 | Circuito sin hardware **una sola vez**, ya con B1–B3 (incluye presupuesto especial y anulación por admin) | Autorización + sesión admin |
| 4 | B5 manifiesto y ensayo; B4 script de respaldo de producción | Local |
| 5 | Prueba física en el local (ticketera Ethernet, lector, pantalla) | Hardware |
| 6 | B7 instalación | Autorizaciones |
| 7 | Grupo B después del lanzamiento, en este orden: R03 (si cobran dos personas) → R06+desacople → R10 → R15 → R08 → R13/R14 → R19 | — |

Hacer la etapa 1 antes del circuito evita repetirlo: B1 y B3 cambian justamente el alta y la anulación de pedidos.

## 6. Conclusión

- **Prueba operativa completa: sí, el sistema puede ejecutarla hoy** para el circuito presupuesto → cobro → producción → retiro → librería → stock → devolución → caja → informes. Pero conviene ejecutarla **después** del paquete de la etapa 1, porque hoy no cubriría dos reglas confirmadas: presupuestos especiales (R17) y anulaciones autorizadas (R09).
- **Impiden la instalación definitiva**: B1 a B7. Del código son tres correcciones chicas (B1, B2, B3); el resto son preparación, pruebas y autorizaciones.
- **Se puede lanzar con procedimientos temporales** todo el grupo B, siempre que se acepte: un turno de caja por vez, sin descuentos, cambios de pedidos por archivo o pedido adicional, compras cargadas por administración y finanzas extendidas en planilla.
