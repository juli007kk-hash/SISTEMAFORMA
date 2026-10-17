# SISTEMA FORMA — Plan de integración y consolidación
Fecha de revisión: 17/10/2026. Rama de trabajo: `desarrollo/sprint-02-consolidacion`.

## Entornos y fuentes de verdad
- **Código**: repositorio privado GitHub `juli007kk-hash/SISTEMAFORMA`.
- **Producción actual**: Netlify `preeminent-tartufo-ca31ac.netlify.app` y Supabase `FORMA PEDIDOS` (`hhxjnkecdcyczloyhbdu`). No tocar hasta pasar las pruebas.
- **Pruebas**: crear proyecto Supabase separado y sitio Netlify separado. No reutilizar claves privadas de producción en el navegador ni en GitHub.
- **Respaldo**: copia externa verificable de esquema y datos de producción, con procedimiento de restauración ensayado. Los 5 pedidos actuales fueron identificados por el responsable como **pruebas**, pero NO eliminarlos sin autorización.
- **Migraciones**: versionadas en GitHub, aplicadas en staging primero, con plan de reversión y registro de ejecución.

## Hallazgos confirmados por revisión del código y esquema
1. Alta de cliente, pedido, renglones y anticipo usa solicitudes REST independientes; una falla puede dejar operaciones parciales o duplicadas.
2. Cobro del detalle usa `forma_register_payment`, cuya SQL está preparada pero NO aplicada ni probada; la creación de pedido todavía escribe directamente en `payments`.
3. La SQL de pagos por sí sola NO cierra las escrituras directas ni protege `orders.paid_amount` y `orders.balance_due`.
4. Las políticas actuales de pedidos, clientes, renglones y pagos permiten operaciones demasiado amplias a usuarios autenticados.
5. Catálogo de producción: 49 productos, 122 variantes y 17 categorías (conteos auditados); 24 productos sin `master_code`, 49 sin `image_url`. Las imágenes de la web se resuelven por `slug` y no desde la columna `image_url`.
6. Perfiles actuales: roles `admin` y `seller`. Preventista, producción, reparto y caja aún no son roles operativos implementados.
7. Portal cliente: interfaz de vista previa; no afirmar pedidos online completos sin prueba de extremo a extremo.
8. El recargo de cuotas se calcula en el navegador; la regla y el medio de cobro deben validarse del lado del servidor.

## Fase A — Seguridad y transacciones (bloqueante)
- Crear staging y copiar SOLO datos sintéticos o anonimizados; usuarios de prueba admin y seller.
- Ejecutar respaldo y verificar restauración.
- Migración A1: registro atómico de pagos con bloqueo de fila, idempotencia y límites; revocar escrituras directas en `payments` y campos monetarios de `orders` mediante RLS/privilegios y funciones.
- Migración A2: alta atómica e idempotente de cliente/pedido/renglones/anticipo; importes recalculados/validados por servidor según catálogo y cotización; sin confiar en totales del navegador.
- Migración A3: guardas de estados de producción y auditoría. Política: hasta $50.000, 100% antes de producir; por encima, al menos 50%. Validar regla comercial vigente antes de activar.
- Corregir sesión caducada, reintentos offline, permisos y renderizado seguro de contenido de usuarios.

## Fase B — Operación comercial
- Administrador: usuarios, precios, productos, stock, descuentos autorizados, reportes, caja y auditoría.
- Vendedor interno: cotizar, crear pedidos, cobrar por función segura, consultar estados; no modificar permisos ni importes financieros arbitrariamente.
- Preventista: catálogo offline, cotizaciones/borradores, sincronización sin duplicados, clientes propios, comisión sobre cobro neto conciliado y remisión de dinero. Tasas de comisión pendientes de decisión.
- Producción: cola, prioridades, archivos privados, avances y bloqueos por pago; sin ver información financiera innecesaria.
- Delivery: asignación, recorridos, prueba de entrega, cobro contra entrega solo si se habilita y se concilia.
- Cliente: catálogo público, presupuesto, pedido, archivos, seguimiento y confirmación de pagos; comprobante de transferencia NO equivale a pago acreditado.
- Caja: turnos, ingresos por método, cierres y conciliación; no usar el saldo de pedido como única fuente contable.
- Stock: insumos y productos, movimientos y alertas; códigos oficiales sin inventar.

## Fase C — Interfaz profesional
- Identidad: logo circular oficial; rosa #FF006E, amarillo #FFD60A, negro #111111, blanco.
- Sistema responsive para móvil, tablet y PC. Navegación diferenciada por rol; paneles con estados y acciones prioritarias.
- Microanimaciones breves de entrada/confirmación, indicadores de carga, estados vacíos, accesibilidad y respeto por `prefers-reduced-motion`.
- Evitar animaciones que oculten errores, impidan trabajar offline o ralenticen equipos.

## Fase D — Calidad y publicación
- Tests automatizados: validación de repositorio, lógica de cotización, pagos, idempotencia, permisos y flujos de estado.
- Pruebas integradas: admin/seller, dos cobros concurrentes, reintentos, pérdida de red, sobrepago, pedido cancelado, entrega y conciliación.
- Prueba de restauración; validación en celular y PC; revisión de seguridad de Netlify Functions.
- Deploy a Netlify staging. Solo luego de aceptación manual: PR revisada, respaldo reciente y publicación controlada en producción.

## Restricciones
No ejecutar `01_PAGOS_ATOMICOS_PREPARACION.sql` directamente sobre producción. No subir secretos, archivos reales de clientes ni credenciales a GitHub. No fusionar con `main` ni conectar deploy automático sin pruebas.

## Decisiones pendientes
- Organización/costo para Supabase staging.
- Comisión del preventista y modelo de liquidación.
- Tarifas y radio de delivery; validación de precios, recargos y promociones.
- Autorización de cobros por repartidor y límites.
- Política de clientes invitados, archivos, plazos y comunicaciones.
