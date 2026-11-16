# SISTEMA FORMA INTERNO V1.0 — Lista de verificación del lanzamiento (16/11/2026)

Estado del piloto: https://piloto-20261106.sistemaforma.pages.dev · rama `piloto-20261106` = `85b79e7` · base FORMA PRUEBAS
con todas las migraciones hasta `20261116130000`. Sitio principal sin cambios. Respaldo restaurado: `forma_pruebas_20261116_1358.dump`.

Clasificación: **APROBADO** · **BLOQUEANTE** (impide instalar) · **MEJORA POSTERIOR** · **PENDIENTE DE PRUEBA FÍSICA** ·
**PENDIENTE DE PRUEBA OPERATIVA** (falta el circuito real sin hardware) · **PENDIENTE DE DATOS** (información del negocio).

## 1. Funcionalidad del sistema

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Escritorio, Nueva venta, Presupuestos, Pedidos, Producción, Entregas cargan con datos reales | APROBADO | Revisión 16/11 con PRUEBA E2E Ventas, sin fallas de red |
| Bandeja de presupuestos (archivo, vencimiento, recotización, cobro verificado) | APROBADO | Pruebas locales 48/48 |
| Venta rápida por código escrito, cotizador por cara, clientes frecuentes, borradores | APROBADO | Pruebas locales 51/51 + simulador con catálogo real |
| Circuito completo sobre FORMA PRUEBAS (presupuesto → cobro → producción → retiro → caja → informes) | PENDIENTE DE PRUEBA OPERATIVA | Requiere autorización para crear registros ficticios (ver circuito sin hardware) |
| Vista de reparto con cuenta de repartidor | PENDIENTE DE PRUEBA OPERATIVA | No existe cuenta de reparto |

## 2. Seguridad y permisos

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| RLS y funciones seguras por rol (admin, ventas, caja, producción, reparto, preventista) | APROBADO | 135 controles por módulo, 49 de datos propios |
| Acceso anónimo a funciones y tablas nuevas | APROBADO | 401 en todo lo nuevo (verificado 14/11 y 16/11) |
| Registro público deshabilitado; cuentas nuevas nacen inactivas | APROBADO | Verificado; migración 20261113140000 |
| Producción sin importes; ventas sin costos ni informes | APROBADO | Pruebas F11 y revisión 16/11 |
| Recuperación de contraseña | APROBADO | Publicado y probado el 06/11 |
| Correo de recuperación con el SMTP incluido de Supabase (límite bajo de envíos) | MEJORA POSTERIOR | Alcanza para 4 usuarios; configurar SMTP propio luego |
| Función de usuarios responde 500 ante sesión inválida (debería 401) | MEJORA POSTERIOR | No expone datos |

## 3. Catálogo y precios

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Una sola fuente de precios validada en el servidor | APROBADO | PRICE_CHANGED probado |
| Modificar precio de **variantes** desde Admin → Precios | APROBADO | Con historial de cambios |
| Modificar precio de **productos de precio fijo** (folios, promociones, servicios sueltos: 15 productos) | **BLOQUEANTE** | Admin → Precios solo lista variantes; el precio base no se edita sin SQL. Corrección chica |
| Crear productos desde la interfaz | MEJORA POSTERIOR* | *Bloqueante solo si la librería entra al lanzamiento: alternativa, importación inicial controlada desde la planilla del negocio |
| Crear categorías | MEJORA POSTERIOR | Las 17 actuales cubren los rubros |
| Configurar variantes y tramos | MEJORA POSTERIOR | La base impide tramos superpuestos; altas por importación controlada |
| Unidad por cara en impresiones | APROBADO | Aplicada en A4, A5 y oficio |
| Precios faltantes: fotocopias A4 2–9, encuadernado +400 hojas y oficio, ploteo por metro; unidad de fotocopias y papeles | PENDIENTE DE DATOS | Hoy se venden «a cotizar» |

## 4. Inventario y costos

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Alta de ítems con stock inicial, compras, mermas, correcciones e historial | APROBADO | Inventario y stock (admin) |
| Descuento automático al confirmar venta, sin duplicados; anulación y devolución | APROBADO | Pruebas 41/41; publicado 16/11 |
| Reventa sin Producción; pedidos mixtos solo envían servicios | APROBADO | Pruebas 13/13; publicado 16/11 |
| Recetas de insumos (por unidad o por hoja física) | APROBADO | Admin → Recetas |
| Costo de insumos | APROBADO | Solo administración |
| Costo y margen por producto | MEJORA POSTERIOR | Requiere recetas con costo |
| Conteo real de librería, códigos de barras, costos y recetas de papel | PENDIENTE DE DATOS | No se inventan |

## 5. Pedidos y producción

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Anticipo 100 % hasta $50.000 / 50 % arriba; bloqueo de producción y entrega con saldo | APROBADO | Aceptación F1–F14 54/54 |
| Producción con características, indicaciones y orden impresa sin importes | APROBADO (impresión: PENDIENTE DE PRUEBA FÍSICA) | Tablero verificado 16/11 |
| Circuito real en FORMA PRUEBAS | PENDIENTE DE PRUEBA OPERATIVA | Ver circuito sin hardware |

## 6. Caja y pagos

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Apertura, cobros por medio, egresos, cierre con diferencia; cobros idempotentes | APROBADO | Pruebas F3–F12 |
| Vendedora con permiso de caja (Vani) | APROBADO | Se habilita desde Admin → Usuarios |
| Devolución de dinero en devoluciones | MEJORA POSTERIOR | La devolución repone stock; el reintegro de dinero se registra aparte |
| Apertura y cierre reales en FORMA PRUEBAS | PENDIENTE DE PRUEBA OPERATIVA | Solo administración puede abrir caja hoy |

## 7. Clientes y entregas

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Búsqueda, reutilización sin duplicados, historial y repetir | APROBADO | Pruebas 51/51; búsqueda verificada en el piloto |
| Entregas: asignación, en camino, entregado con receptor, bloqueo por saldo | APROBADO | Pruebas de entregas |
| Retiro en el local | APROBADO | F9 |

## 8. Datos y respaldos

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Respaldo + restauración de prueba antes de cada migración | APROBADO | Scripts 14/2 endurecidos (16/11) |
| Manifiesto de FORMA PRODUCCIÓN | **BLOQUEANTE** | Tiene 33 migraciones: faltan 20261114120000, 20261114130000, 20261116120000 y 20261116130000; repetir el ensayo de construcción desde cero |
| Registro de migraciones (`schema_migrations`) en FORMA PRUEBAS desactualizado | MEJORA POSTERIOR | En FORMA PRODUCCIÓN se registran al construirla |
| Datos maestros para producción (catálogo, precios, métodos de pago) | PENDIENTE DE DATOS | `11_exportar_datos_maestros.ps1` desde FORMA PRUEBAS, revisado por el negocio |

## 9. Instalación y configuración de usuarios

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Crear FORMA PRODUCCIÓN (proyecto nuevo, base limpia) | **BLOQUEANTE** (paso de instalación) | Requiere autorización y proyecto Supabase del titular |
| Publicar el sistema apuntando a FORMA PRODUCCIÓN (Cloudflare, rama principal) | **BLOQUEANTE** (paso de instalación) | Hoy el sitio principal usa FORMA PRUEBAS con código anterior |
| Cuentas definitivas: Julián (renombrar), Lulú, Vani (ventas + caja), Delivery | **BLOQUEANTE** (paso de instalación) | Con correos propios del negocio; requiere autorización |
| Procedimientos por usuario | APROBADO | ALTA_PERSONAL_DEFINITIVO.md |

## 10. Hardware

| Ítem | Estado | Evidencia / nota |
|---|---|---|
| Ticketera térmica Ethernet instalada en Windows; ticket comercial y orden de producción | PENDIENTE DE PRUEBA FÍSICA | Impresión por el diálogo de Chrome |
| Lector de códigos en modo teclado | PENDIENTE DE PRUEBA FÍSICA | El código escrito a mano usa el mismo camino |
| Pantalla de la computadora del negocio (menú lateral) | PENDIENTE DE PRUEBA FÍSICA | |

## Bloqueantes reales (resumen)

1. Editar precios de productos de precio fijo desde Administración (corrección chica).
2. Actualizar el manifiesto de FORMA PRODUCCIÓN con las 4 migraciones nuevas y repetir el ensayo local desde cero.
3. Pasos de instalación con autorización: crear FORMA PRODUCCIÓN, cargar datos maestros, crear cuentas definitivas, publicar.
4. Circuito operativo sin hardware sobre FORMA PRUEBAS (validación final con registros ficticios).
