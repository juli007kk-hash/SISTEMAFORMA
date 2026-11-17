# SISTEMA FORMA V1.0 — Plan de ejecución consolidado (17 al 22/11/2026)

La fecha es un objetivo. Ningún paquete se publica sin sus pruebas y sin autorización específica.
Cada paquete se entrega con: pendiente → cambios → archivos/migraciones → pruebas → riesgos → autorización → qué probar en pantalla.

## Estado verificado (17/11)

- Piloto publicado: `85b79e7` (`app.js` idéntico al commit).
- Clon local `piloto-20261106` sin cambios pendientes; commits locales sin publicar: `9728f29` (Paquete A), `f740065` (diseños), más documentación.
- Migraciones solo locales: `20261117120000` (Paquete A). FORMA PRUEBAS llega hasta `20261116130000`.

## Orden de paquetes

| # | Paquete | Depende de | Bloquea a | Estado |
|---|---|---|---|---|
| A | Seguridad comercial: cotización especial, precio base, anulaciones, acreditación | — | B, RC | Desarrollado (`9728f29`) |
| A2 | Cierre de A: política comercial centralizada (anticipo y recargo 12 %), caso límite del recargo, cobro por función única | A | B | Esta entrega |
| B | Caja individual por empleado y turno, cobro combinado, traspasos, cierres revisados, retiros, reintegros | A2 | UX-caja, RC | Esta entrega (local) |
| UX0 | Mapa de navegación y recorridos por rol | — | UX1 | Esta entrega (documento) |
| UX1 | Inicio por rol, Nuevo presupuesto / Venta rápida separados, formulario de cierre progresivo, estados con «siguiente acción», ticketera fuera del flujo comercial | UX0, B | RC | Siguiente |
| C1 | Catálogo administrable: categorías, productos y servicios, variantes y tramos, activar/desactivar, tipo (reventa/insumo/servicio/personalizado) | A | Carga de datos | Siguiente |
| C2 | Importación controlada del catálogo y del inventario contado (plantillas + validación + vista previa) | C1 | Instalación | Siguiente |
| P1 | Pedidos y producción: modificación antes de producir con historial, adicional como trabajo nuevo, excepción de anticipo autorizada, sector y prioridad, mermas/reimpresión justificadas | A2 | RC | Siguiente |
| F1 | Finanzas V1: gastos y retiros categorizados, compras, cuentas por pagar con vencimientos y avisos en el escritorio | B | RC | Siguiente |
| RC | Versión candidata: 22 pruebas obligatorias + prueba de usabilidad | todos | Instalación | — |
| I | Instalación: manifiesto, ensayo de base limpia, FORMA PRODUCCIÓN, respaldos, datos, cuentas, capacitación, inicio supervisado, contingencia | RC | — | — |

Publicaciones intermedias en el piloto (cada una con respaldo + autorización): A+A2, luego B+UX1, luego C1+P1+F1.

## Bloqueantes reales de la versión candidata

1. Caja individual (B) con pruebas de turnos simultáneos, traspasos, cobro combinado y cierres.
2. Rediseño UX esencial (UX1) validado con Vani (medición de clics, tiempo, errores y ayuda).
3. Catálogo administrable sin SQL (C1) e importación controlada (C2).
4. Modificación de pedidos antes de producir y excepción de anticipo autorizada (P1).
5. Finanzas V1 (F1): gastos/retiros/compras/obligaciones en el sistema; lo que no llegue queda declarado como transitorio.
6. Respaldo y restauración probados para FORMA PRODUCCIÓN (I).

## Reutilizable (no se rehace)

Motor de precios del servidor (`forma_create_order`, PRICE_CHANGED), bandeja de presupuestos, cotización especial, clientes frecuentes, borradores, códigos y escáner, stock físico, reventa sin producción, recetas, inventario y compras, producción sin importes, entregas con bloqueo por saldo, permisos por rol, idempotencia de pedidos y cobros, historial de precios y de eventos, scripts de respaldo/restauración/migración controlada.

## Riesgos técnicos

| Riesgo | Mitigación |
|---|---|
| B y A2 redefinen la creación de pedidos y el cobro (lo más sensible) | Cambio acotado a una función interna única de cobro; regresión completa de todas las suites |
| Turnos obligatorios para cobrar cambian la operación diaria | Pantalla «Mi caja» clara; aviso en cada cobro; prueba con Vani |
| Pedidos sin conexión con cobro | Se envía el turno capturado; si se cerró, el pedido queda pendiente y no se imputa a otro turno |
| Rediseño UX rompe flujos probados | Reutiliza el mismo motor y las mismas funciones; solo cambia la presentación |
| Semana corta | Lo que no entre en RC queda explícito como V1.1 con solución transitoria |

## Criterios de aceptación de la versión candidata

- Las 22 pruebas obligatorias de la directiva aprobadas (funcionales y de usabilidad), con evidencia.
- Vani completa sin ayuda: presupuesto de WhatsApp, venta rápida, cobro combinado, abrir/cerrar su caja, entrega con saldo bloqueado.
- Administración opera sin SQL: precios, productos, cajas, revisiones, anulaciones, reintegros, inventario.
- Ninguna regla comercial duplicada en el servidor (anticipo y recargo centralizados).
- Respaldo restaurado antes de cada cambio remoto.

## V1.1 / V2

- V1.1: presupuestos mensuales, reservas y metas, proyección de dinero disponible, cuentas bancarias, costeo por tiempo e indirectos, SMTP propio, borradores en servidor.
- V2: segunda sucursal (stock, cajas e informes por sucursal), automatización de WhatsApp, tienda web con el motor de precios compartido, seguimiento de pedidos por clientes, núcleo comercializable.
