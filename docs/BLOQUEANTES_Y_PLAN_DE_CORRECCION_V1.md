# Bloqueantes y plan de corrección V1

**Fecha:** 22/11/2026.
**Fuente:** `AUDITORIA_INTEGRAL_PREOPERATIVA_V1.md`.
**Contenido:** solo P0 y P1, ordenados por impacto y dependencias. Nada de esto se corrigió todavía: espera aprobación.

## P0: bloqueantes de lanzamiento

**En las áreas comprobadas no se encontraron P0 abiertos.**

El único P0 de los últimos controles, el cobro duplicado por doble clic, ya está corregido y publicado en FORMA PRUEBAS (`fa837fc`, 21/11). La evidencia es reproducible:
- **Antes:** 3 clics generaban 3 pedidos cobrados de $800.
- **Después:** 5 clics generan 1 pedido.
- Probado con el código publicado, con la consulta de caja demorada 2 segundos.

Esto no significa que no existan errores. Las áreas sin cobertura están listadas en la auditoría.

## P1: correcciones operativas (se puede operar con el procedimiento indicado)

| # | Problema | Impacto | Procedimiento mientras tanto | Corrección propuesta | Depende de |
|---|---|---|---|---|---|
| 1 | **El sitio principal `sistemaforma.pages.dev` sirve una versión de octubre conectada a FORMA PRUEBAS** | Alguien que entre por esa dirección opera con la interfaz vieja sobre la base de pruebas (el servidor sigue validando precios y cobros) | Usar solo `piloto-20261106.sistemaforma.pages.dev`; no difundir la otra dirección | Al crear FORMA PRODUCCIÓN, definir qué rama y qué base sirve el sitio principal; mientras tanto, no usarlo | Decisión de lanzamiento |
| 2 | **Ticketera y lector de códigos físicos sin probar** | La venta en el mostrador depende de los dos | Probarlos al inicio de la sesión con Vani: un ticket de prueba y un escaneo | Si hace falta, ajustar el ancho del ticket en «Configuración de la ticketera», que ya existe | — |
| 3 | **Simultaneidad real sin prueba** (dos personas cobrando el mismo pedido) | Protegido en el código: el cobro bloquea el pedido y vuelve a controlar el saldo, con una clave por intento | En la sesión supervisada, dos personas cobran el mismo pedido a la vez y se verifica que el segundo cobro se rechaza o ajusta al saldo | Agregar una prueba con dos conexiones simultáneas | — |
| 4 | **No hay tarifa de envío manual por pedido**: solo valores del catálogo | Un envío fuera de las 4 tarifas no se puede cobrar | Administración agrega la tarifa como variante de «Envíos» (con historial de precios) antes de la venta | Tarifa manual con autorización y motivo; luego, cálculo por distancia (roadmap) | Decisión comercial sobre tarifas vigentes |
| 5 | **No se puede cancelar un envío ni pasarlo a retiro** | Si el cliente decide retirar, el pedido queda con envío cobrado | Marcar «Incidencia» con nota; si corresponde devolver el envío, administración anula y se rehace como retiro | Acción administrativa «pasar a retiro» que ajuste el total y quede en el historial | — |
| 6 | **Conciliación por medio y por empleado agrupada** | El informe por empleado junta transferencia, QR y tarjetas | Conciliar cada día con el informe diario por medio (Informes) | Detalle por medio de pago en el informe de cajas | — |
| 7 | **«Costo estimado del stock» suma como $0 los ítems sin costo** | La cifra parece completa y no lo es | Leerla como parcial | Mostrar «N ítems sin costo» y no sumarlos | — |
| 8 | **Aumento masivo de precios** inexistente | Con inflación, hay que cambiar variante por variante | Planilla maestra y simulación de la carga (cambios de precio mostrados antes de aplicar) | Ajuste masivo por categoría con vista previa e historial | Catálogo maestro aprobado |
| 9 | **14 migraciones aplicadas por script y no registradas en el historial de Supabase** | Un `db push` con la línea de comandos de Supabase intentaría reaplicarlas | Usar solo los scripts controlados | Registrar las versiones aplicadas, o documentarlo como regla | — |
| 10 | **Scripts de operación fuera del repositorio** | Dependen de un solo equipo | Respaldo de `C:\FORMA\operacion` | Versionarlos en el repositorio, sin credenciales | — |
| 11 | **Recuperación de contraseña sin probar** | Un usuario bloqueado no puede vender | Administración puede ayudar desde Supabase (sin pedir contraseñas) | Probarla una vez con una cuenta real del personal | — |

## Orden recomendado

1. **Antes de la sesión con Vani:**
   - P1-2: ticketera y lector;
   - P1-11: recuperación de contraseña;
   - usar solo la dirección del piloto (P1-1).
2. **Durante la sesión:** P1-3, la prueba de simultaneidad supervisada.
3. **Antes de FORMA PRODUCCIÓN:**
   - P1-1: decisión sobre el sitio principal;
   - P1-9: registro de migraciones;
   - P1-10: versionar los scripts;
   - P1-4: tarifas vigentes y el procedimiento de tarifa nueva.
4. **Primeras semanas de uso:** P1-5, P1-6, P1-7 y P1-8.
