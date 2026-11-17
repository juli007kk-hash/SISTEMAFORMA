# SISTEMA FORMA — Validación estructural (17/11/2026)

Solo lectura. Fuentes: código del commit `d00d3fa` (piloto), migraciones locales y catálogo vivo de FORMA PRUEBAS leído por la API pública de solo lectura (17 categorías, 49 productos, 122 variantes). No se modificó nada.

Clasificación: **A** existe y opera · **B** existe incompleto · **C** ausente · **D** faltan datos comerciales · **E** problema de arquitectura. Prioridad: **P0** impide usar bien el sistema · **P1** después del lanzamiento · **P2** expansión.

## 1. Estructura comprobada

| Pieza | Dónde | Observación |
|---|---|---|
| Catálogo | `categories`, `products` (`pricing_type` fixed/tiered/configured/quote, `base_price`, `metadata` jsonb, `image_url`), `product_variants` (`attributes` jsonb, `price`, `min_qty`/`max_qty`) | Modelo genérico y suficiente. `image_url` existe pero **no se usa**: las imágenes salen de un mapa fijo por `slug` en `app.js:8` y `cliente.js:5` |
| Tipo operativo | `products.metadata.kind` (`forma_admin_set_product_kind`) | **Ningún producto tiene tipo cargado** (49 «sin definir») |
| Stock | `forma_inventory_items`, `forma_stock_movements`, `forma_stock_links`, `forma_stock_sale_movements` | Correcto; **0 vínculos cargados** |
| Precio en servidor | `forma_create_order`, `forma_quote_action` (recotizar), `forma_policy_*` | Valida precio por variante y política (anticipo, 12 %) |
| Precio en pantalla | `priceLine` (`app.js:123`), `repricePendingPayload` (`app.js:254`), `cliente.js` | **Misma regla escrita tres veces en JS y dos en SQL** |
| Flujo | `orders.status` + `forma_quote_*` + guardias (`forma_guard_*`) + `forma_production_board` + `forma_delivery_*` | Consistente y probado (suites locales + piloto) |
| Dinero | `payments` (+`shift_id`), `forma_payment_requests`, `forma_idempotency`, `forma_cash_*` (inmutables), `forma_order_cancellations` | Trazable de punta a punta |

## 2. Catálogo por tipo de producto

| Tipo | Representación real | Alta/edición en Admin | Vendedora lo encuentra | Precio del servidor | Stock / materiales | Nuevo artículo sin código | Reutilizable web/WhatsApp | Clase |
|---|---|---|---|---|---|---|---|---|
| Librería y reventa | **No existe**: solo Folio A4 y oficio, cargados como «Servicios de taller» | No (sin alta de productos) | — | Sí (precio fijo) | Mecanismo listo (vínculos), sin datos | **No** (requiere SQL) | Sí, cuando existan | **C + D** |
| Impresiones | 3 productos, variantes `color`/`faz`, tramos por cantidad, cobro por cara | Solo el precio de cada variante | Sí | **Parcial**: ver P0-1 | Recetas por hoja física | Variantes nuevas: no | Regla de caras solo en la pantalla | **A/B** |
| Fotocopias | 1 producto, 12 variantes `formato`/`color`/`faz`/`tramo` | Solo precio | Sí | **Parcial** (tramos) | Recetas | No | — | **B + D** (falta tramo 2–9) |
| Fotos | 8 variantes `tamano`/`tipo`/`tramo` + imán (fijo, `min_qty` 6 solo informativo) | Solo precio | Sí | **Parcial** (tramos, mínimo no controlado) | Recetas | No | — | **B** |
| Stickers | 6 variantes `tamano`/`tipo`; «adicional agua» suma la base | Solo precio | Sí | Sí, pero con **regla fija por nombre** en SQL y JS | Recetas | **No** (otro adicional = código) | Regla duplicada | **E** |
| Ploteos | 4 tamaños fijos + «medida personalizada» a cotizar | Solo precio | Sí | Sí (fijos); medida: cotización especial | Recetas | No | — | **B** (no hay precio por m²) |
| Encuadernado / terminaciones | Espiral y wire-o por tramos de hojas (regla «no multiplica» fija por nombre); terminaciones como precio fijo | Precio de variante y precio base | Sí | **Parcial**: tramo de hojas no verificado | Recetas | No | Regla duplicada | **B + E** |
| Sublimación | **No existe** ningún producto | No | — | — | — | No | — | **C + D** |
| Personalizados a cotizar | 10 productos `quote` + 4 con variantes; cotización especial (Paquete A) | Precio base de fijos sí; altas no | Sí | Sí (importe manual con responsable) | No aplica | No | Sí | **A** |
| Envíos | Producto `envios` con variantes `distancia`, validado por nombre de producto | Solo precio | En el pedido | Sí | — | No | Regla fija | **E** (leve) |

## 3. Problemas reales

| # | Problema | Evidencia | Clase | Prioridad |
|---|---|---|---|---|
| P0-1 | **El servidor no verifica el tramo ni el paquete.** Acepta cualquier variante activa del producto sin comprobar que la cantidad esté entre `min_qty` y `max_qty`, ni que la cantidad coincida con `cantidad`/`hojas` del paquete. Una pantalla con error (o un canal externo) puede cobrar el precio de 10+ por 1 unidad, o 100 tarjetas al precio de 100 cuando se piden 1.000 | `forma_create_order` (20261117130000, líneas 93–103): sin chequeo de `min_qty`/`max_qty`; el único control de tramos es el de superposición al cargar variantes (`forma_guard_variant_tiers`) | **E** | **P0** (y requisito para web/WhatsApp) |
| P0-2 | **El catálogo no se administra sin SQL**: no se pueden crear categorías, productos, variantes ni tramos, ni activar/desactivar artículos o cargar su imagen | No hay políticas `insert`/`update` en `categories`/`products` ni funciones de alta; Admin → Precios solo edita precio de variante y precio base | **C** | **P0** |
| P0-3 | **No hay librería ni sublimación cargadas**, y ningún producto tiene tipo operativo; por eso el descuento de stock y la reventa sin producción no actúan sobre productos reales | Catálogo vivo: 0 con `metadata.kind`, 0 `forma_stock_links` | **D** (depende de P0-2) | **P0** |
| P0-4 | **Búsqueda limitada**: busca solo en nombre y descripción; no encuentra por código interno, código de variante, categoría ni sinónimos («anillado», «polaroid», «vinilo») | `listProducts` (`app.js:113`) | **B** | **P0** (sin migración) |
| P1-1 | **Reglas de precio fijas por nombre** (`stickers-etiquetas`, `encuadernado-espiral`, `wire-o`, `envios`, tamaños A4/A5) en SQL y en tres archivos JS: un producto nuevo de ese tipo exige programar | `forma_create_order`, `forma_quote_action`, `app.js:129-130,138,146-147,165,168,276,284,317`, `cliente.js` | **E** | P1 (se resuelve junto con P0-1) |
| P1-2 | **Cálculo de precio duplicado en pantalla** (`priceLine`, `repricePendingPayload`, `cliente.js`). Hoy es seguro porque el servidor rechaza diferencias (`PRICE_CHANGED`), pero cada regla nueva se programa 4 veces | Ver fila anterior | **E** | P1 |
| P1-3 | Imágenes por mapa fijo en el código en lugar de `products.image_url` | `app.js:8,17`, `cliente.js:5` | **E** leve | P1 (sin migración) |
| P1-4 | El configurador no explica el precio: no dice «tramo 10–49 · $X c/u» ni muestra el mínimo | `renderProductBody` (`app.js:141`) | **B** | P1 (sin migración) |
| P1-5 | Ploteo por metro cuadrado, mínimos por producto (imán ×6) y adicionales genéricos no tienen regla | Catálogo y `forma_create_order` | **C** | P1 |
| P1-6 | Precios faltantes (fotocopias 2–9, encuadernado de más de 400 hojas y oficio, ploteo por medida) | Catálogo | **D** | P1 (carga de datos) |
| P1-7 | Manifiesto de FORMA PRODUCCIÓN desactualizado: le faltan las 7 migraciones del 14 al 18/11. `schema_migrations` de FORMA PRUEBAS sigue en 29 registros (las aplicaciones controladas no registran) | `supabase/produccion/manifiesto_migraciones.txt`; verificación del 17/11 | Proceso | **P0 para instalar**, no para usar el piloto |
| P2-1 | Canal externo (web/WhatsApp): el catálogo ya se lee con la clave pública (RLS de solo lectura), pero no existe una función de **cotización sin crear pedido** ni un rol de canal con límites | — | **C** | P2 (requiere P0-1) |

**Verificado correcto (se conserva):** presupuesto y pedido no se confunden (`forma_admin_reports`: un presupuesto sin cobro no es venta); los borradores son locales y no crean nada en el servidor; los cobros son idempotentes (`forma_payment_requests`, `forma_idempotency`, índice único por cobro); la producción solo toma pedidos confirmados con anticipo (`forma_production_board`); el stock no se descuenta dos veces (índice único de `forma_stock_sale_movements`); la entrega con saldo está bloqueada (`forma_guard_order_status_payments`); los datos por usuario están separados (carrito, borradores, favoritos y pedidos sin conexión por usuario; clientes compartidos a propósito). Estados: un solo `orders.status` y el estado financiero derivado (`paid_amount`/`balance_due`), con guardias en la base; es simple y coherente, **no conviene separarlo**.

## 4. Administración: qué todavía requiere SQL o programador

| Operación | Hoy |
|---|---|
| Crear y editar categorías | **SQL** |
| Crear y editar productos, servicios y variantes, con tramos y adicionales | **SQL** |
| Activar o desactivar artículos; cargar imagen | **SQL** o código (imagen) |
| Cambiar precios (variante y precio fijo) | Interfaz, con historial |
| Códigos de barras, tipo operativo, unidad de cobro | Interfaz |
| Costos de insumos, stock, compras, recetas | Interfaz |
| Usuarios, roles y permiso de caja | Interfaz (`forma-admin-users`) |
| Cajas, revisiones, retiros y reintegros | Interfaz (Paquete B) |
| Reglas de precio nuevas (otro «adicional», m², mínimos) | **Programador** |

## 5. Facilidad de uso (recorridos reales)

UX1 resolvió el qué hacer: inicio por tarea, presupuesto y venta separados, siguiente paso y mensajes de caja y saldo. Lo que todavía impide «encontrar cualquier artículo y entender el precio» el primer día:
- la búsqueda no encuentra por código, categoría ni sinónimo (P0-4);
- el configurador no explica el tramo ni el mínimo (P1-4);
- con P0-2 y P0-3 sin resolver, hay artículos que directamente no existen en el sistema (librería, sublimación).

## 6. Recomendación firme

**Conservar el núcleo.** El modelo de datos, el flujo, la caja, el stock, la seguridad y UX1 son adecuados para años y para más canales. No hay motivo para reescribir.

**Cambios mínimos indispensables (en este orden):**

| Orden | Cambio | Qué resuelve | ¿Migración? | Riesgo y mitigación |
|---|---|---|---|---|
| 1 | **Motor de precio único en el servidor**: una función `forma_price_line(producto, variante, cantidad, configuración)` que verifica tramo, paquete y mínimo, y aplica las reglas que hoy están fijas por nombre leyéndolas de `metadata` del producto (con los valores actuales cargados como datos). La usan `forma_create_order` y la recotización, y una consulta `forma_price_preview` para las pantallas y, más adelante, web y WhatsApp | P0-1, P1-1; prepara P2-1 | **Sí**, solo funciones (las tablas ya alcanzan) | Toca el alta de pedidos. Mitigación: prueba de equivalencia sobre las 122 variantes (precio viejo = precio nuevo en todos los casos válidos) y regresión completa |
| 2 | **Administración del catálogo**: funciones de alta y edición de categoría, producto y variante (con tramos), activar/desactivar e imagen (`image_url`), más pantalla en Admin e **importación controlada desde planilla** con vista previa y validación | P0-2; habilita P0-3 | **Sí**, solo funciones y permisos | Un error de carga cambia precios. Mitigación: sin borrados (solo desactivar), historial de precios ya existente, control de tramos superpuestos ya existente, vista previa obligatoria en la importación |
| 3 | **Búsqueda completa**: nombre, descripción, categoría, código interno, código de variante y sinónimos (`metadata.tags`) | P0-4 | **No** | Bajo |
| 4 | **Carga de datos por Julián y Lulú** con 2 y 3: librería con códigos y conteo real, sublimación, tipo operativo de los 49 productos, vínculos de stock, precios faltantes, sinónimos, imágenes | P0-3, P1-6 | No (es carga de datos) | Requiere planilla validada por el negocio |
| 5 | Pantallas que usan `forma_price_preview` en lugar de recalcular (configurador con tramo explicado, pedidos sin conexión) e imágenes desde `image_url` | P1-2, P1-3, P1-4 | No (después de 1) | Bajo |
| 6 | Manifiesto completo y ensayo de base limpia antes de FORMA PRODUCCIÓN | P1-7 | No (proceso) | — |

**Sin migración:** 3, 5, 6 y la carga de datos (4).
**Con cambios de base:** 1 y 2, solo funciones y permisos; no hacen falta tablas nuevas ni modificar datos existentes.
**Carga de datos, no programación:** librería, sublimación, tipos operativos, vínculos de stock, conteos, precios faltantes, sinónimos e imágenes.

Con 1 a 4 terminados, SISTEMA FORMA queda seguro (un solo precio, validado en el servidor para cualquier canal), administrable sin programador y con un catálogo que la vendedora encuentra. Lo demás puede evolucionar con actualizaciones.
