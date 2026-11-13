# SISTEMA FORMA — Arquitectura del ecosistema (decisión del 13/11/2026)

Propuesta breve. No reescribe el sistema interno, no crea una segunda base de datos y no inicia todavía la web comercial.
**Prioridad absoluta: terminar la integración real de SISTEMA FORMA INTERNO y ponerlo en funcionamiento.**

## 1. Decisión

Un **núcleo de datos central** (Supabase: Postgres + Auth + Storage + funciones Edge) y dos productos con interfaces separadas:

| Producto | Usuarios | Experiencias |
|---|---|---|
| **SISTEMA FORMA INTERNO** | Personal y preventistas | Mostrador/administración (escritorio) · Producción · Reparto · Caja · **Preventistas** (celular y tablet, permisos limitados) |
| **WEB COMERCIAL FORMA** | Público y clientes | Inicio comercial, catálogo, configuradores, cotizador, carrito, archivos, pago, retiro/delivery, cuenta y seguimiento |

Los dos comparten catálogo, precios, clientes y pedidos **del mismo núcleo**, a través de funciones del servidor. No hay precios duplicados.

## 2. Contraste con el Documento Maestro V4 y la implementación actual

| Tema | V4 | Implementación actual | Decisión |
|---|---|---|---|
| Base única | Sí | Sí (FORMA PRUEBAS) | Se mantiene |
| Precio oficial en el servidor | Sí | `forma_create_order` recalcula (PRICE_CHANGED) — solo personal | Extender a una función pública de cotización y pedido |
| Perfiles: admin, vendedor, representante, producción, delivery | Sí | Sí, con RLS y funciones seguras; + caja; + permiso combinado vendedor+caja (local) | Se mantiene |
| Cliente (invitado, archivos, pago, seguimiento privado) | Sí | No existe; `cliente.html` es vista previa sin pedidos | Web comercial (fase 3) |
| Aliado (código / QR / beneficio) | Sí | Solo tabla `forma_partners` | Fase 4 |
| Preventista en tablet/teléfono, offline | Sí | Misma app interna, responsive; cola offline simulada | Experiencia especializada dentro del interno (fase 2) |
| React + TypeScript | Propuesto | No adoptado (JS sin dependencias) | Se decide al iniciar la web comercial; el interno no se reescribe |
| Netlify | Propuesto | Cloudflare Pages | Cloudflare Pages para ambos productos |

## 3. Qué se reutiliza de `cliente.html` y del catálogo actual

| Pieza | Reutilizar | Cambiar antes de usarla en producción |
|---|---|---|
| Lectura del catálogo (`categories`, `products`, `product_variants`, solo activos) | Sí: ya es lectura pública por RLS y no tiene costos | Pasar a una función/vista pública con columnas explícitas (hoy `select=*`; `metadata` podría contener datos internos) |
| Accesos por necesidad, chips, buscador, destacados | Sí (UX ya validada) | `classify()` e `isFeatured()` adivinan por texto: reemplazar por categorías y marcas reales del catálogo |
| Ficha y configurador (`attrKeys`, `selectVariant`, `calcProduct`) | Sí, como interfaz | El cálculo final debe venir del servidor (hoy hay reglas en el navegador, p. ej. encuadernado mínimo $2.000) |
| Carrito, resumen, venta cruzada, pasos del checkout | Sí | Datos de cliente con validación del servidor |
| Delivery por zonas | Interfaz sí | Tarifas hoy fijas en `cliente.js` (`deliveryPrice`): pasar a configuración del núcleo (decisión comercial pendiente) |
| Imágenes de productos (`PRODUCT_IMAGE` duplicado en `app.js` y `cliente.js`) | Sí | Unificar en el catálogo (`image_url`) o un módulo compartido |
| `forma_order_files`, `forma_public_order_access`, `forma_partners`, `forma_notifications`, `forma_idempotency` | Sí: ya existen | Falta Storage privado, flujo y permisos |

## 4. Estructura propuesta

### Aplicaciones (mismo repositorio, despliegues separados en Cloudflare Pages)

```
/                     núcleo y aplicación interna actual (sin mover archivos durante el piloto)
/web/                 WEB COMERCIAL (fase 3), proyecto Cloudflare propio
/shared/              utilidades comunes: escape de HTML, formato de dinero, cliente del núcleo, imágenes
/supabase/            único lugar de migraciones, pruebas y funciones Edge (un solo núcleo)
```
El traslado del interno a `/interno/` se hace **después** del piloto, sin cambiar su funcionamiento.

### Rutas y dominios (propuesta, a confirmar)

| Dominio | Contenido |
|---|---|
| `sistemaforma.pages.dev` → dominio interno (ej. `sistema.somosforma…`) | App interna; `/` inicio de sesión del personal; preventistas entran a su experiencia según rol |
| Dominio comercial principal (ej. `somosforma…`) | `/` inicio · `/catalogo` · `/producto/<slug>` · `/carrito` · `/checkout` · `/cuenta` · `/pedido/<token>` seguimiento |

### Roles y accesos

| Tipo | Cómo entra | Qué ve |
|---|---|---|
| Personal (admin, vendedor, caja, producción, reparto) + permisos adicionales | Cuenta creada por un admin | Solo los módulos de su rol (RLS + funciones seguras) |
| Preventista | Cuenta creada por un admin y habilitada | Sus clientes, pedidos y comisiones; precio oficial; sin costos |
| Cliente | Registro propio en la web (o invitado con enlace privado) | Solo sus pedidos, archivos y datos |
| Público (anónimo) | Sin sesión | Catálogo activo, precios de venta, cotización |
| Aliado (futuro) | Código / QR | Beneficio aplicado por el servidor |

### Servicios compartidos del núcleo (funciones del servidor)

| Servicio | Estado |
|---|---|
| Catálogo público (columnas explícitas, sin costos) | Nuevo, sobre las tablas actuales |
| Cotización: precio, recargos, delivery y anticipo calculados en el servidor | Nuevo; reutiliza la lógica de `forma_create_order` |
| Crear pedido web (idempotente, cliente propio o invitado, límite de abuso) | Nuevo; mismo modelo de `orders`/`order_items`: compatible con los pedidos existentes |
| Pagos online (Mercado Pago, confirmación por webhook en función Edge) | Nuevo; un comprobante no equivale a pago acreditado |
| Archivos de clientes (Storage privado, URL firmadas) | Nuevo, sobre `forma_order_files` |
| Seguimiento privado por enlace | Nuevo, sobre `forma_public_order_access` |
| Notificaciones / WhatsApp / automatizaciones / agentes de IA | Futuro, sobre `forma_notifications` y eventos de pedido |

## 5. Componentes que necesitan separarse antes de abrir la web pública

1. **Alta automática de usuarios (bloqueante):** hoy cada usuario nuevo de Auth queda como **vendedor activo**
   (`forma_new_auth_user`). Con registro de clientes, cualquiera sería personal. Cambiar a: cuenta nueva sin perfil de personal;
   el personal solo se crea desde `forma-admin-users`; clientes en una tabla propia vinculada a `customers`.
2. **Permisos de `anon`:** hoy tiene todos los privilegios de tabla (los bloquea RLS). Reducir a lectura del catálogo público.
3. **Configuración comercial fuera del navegador:** tarifas de delivery, mínimos y recargos en el núcleo, no en `cliente.js`.
4. **Catálogo público por función o vista** con columnas explícitas; `metadata` sin datos internos.
5. **Separar `app.js`** en módulos (sesión, catálogo, pedidos, admin) para compartir lo común con la web. Después del piloto.
6. **Clientes:** búsqueda y reutilización de clientes existentes (hoy se crean con cada pedido) para unir pedidos de mostrador, preventista y web.

## 6. Roadmap actualizado

| Fase | Objetivo | Condición para avanzar |
|---|---|---|
| **1. Interno en funcionamiento** (en curso) | Prueba E2E con cuentas reales; vendedor+caja; bloqueos del piloto; uso en el negocio | E2E aprobada, decisiones comerciales mínimas, respaldo y SMTP propio |
| **2. Experiencia de preventistas** | Interfaz celular/tablet dentro del interno; offline probado en dispositivo; rendiciones (V1.1, ya preparado localmente) | Decisiones de rendición y tasas reales |
| **3. Web comercial** | Núcleo público (puntos 1–4 de §5) → catálogo y cotizador → carrito y pedido → archivos → pagos → cuentas y seguimiento | Fase 1 estable; decisiones de delivery, pagos y archivos |
| **4. Ampliaciones** | Aliados, recompra y promociones, WhatsApp, automatizaciones, agentes de IA | Fase 3 en producción |

**Pendiente inmediato (no cambia):** completar las cuentas de prueba (Caja, Producción, Reparto, Preventista) y ejecutar la prueba E2E
con los controles de [CONTROLES_INTEGRACION_E2E.md](CONTROLES_INTEGRACION_E2E.md).
