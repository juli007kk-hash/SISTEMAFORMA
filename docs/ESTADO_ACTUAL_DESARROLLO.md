# SISTEMA FORMA — Estado actual del desarrollo (punto de reanudación)

**Último avance:** 04/11/2026. **Rama de referencia:** `desarrollo/sprint-02-consolidacion`.
No contiene contraseñas ni credenciales.

## Stock de artículos físicos (publicado en la vista previa el 16/11/2026)

- Migración `20261116120000_forma_physical_stock.sql`: descuento al confirmar, compensación por anulación y devolución,
  vínculos por administración. Pruebas locales: stock 41/41 y regresión completa aprobada.
- **16/11, autorizado:** respaldo `forma_pruebas_20261116.dump` (405.762 bytes, huella OK) restaurado sin errores;
  `18_aplicar_stock_fisico.ps1` CONFIRMADO (stock real intacto: 1 ítem, 1 movimiento; 0 vínculos; 24 políticas; 6 pedidos,
  7 pagos); push sin forzar `piloto-20261106` = `54bf347`; vista previa caché v10, archivos idénticos al commit; anon 401 en
  todo lo nuevo; sitio principal sin cambios. Reversión: `C:\FORMA\operacion\revertir_stock_fisico.sql` (conserva historial).
- **Reventa sin Producción (aprobada y publicada el 16/11):** `20261116130000_forma_resale_without_production.sql`. Respaldo
  previo `forma_pruebas_20261116_1358.dump` (435.756 bytes, huella OK, restaurado sin errores); `19_aplicar_reventa_sin_produccion.ps1`
  CONFIRMADO (6 pedidos, 7 pagos, 1 trabajo, 1 movimiento, 0 vínculos: sin cambios); push sin forzar `piloto-20261106` = `85b79e7`.
  Vista previa: archivos idénticos al commit (caché v10); sitio principal sin cambios.
- Los fallos de respaldo/pruebas del 16/11 fueron de credenciales (contraseña rechazada), no de conexión ni configuración.
  Scripts endurecidos: un respaldo fallido se elimina; la migración exige respaldo con huella y restauración correcta.

## Flujo operativo V1.0 de mostrador (publicado en la vista previa el 14/11/2026)

- **14/11, autorizado:** respaldo `forma_pruebas_20261114.dump` (360.198 bytes, huella OK) restaurado en
  `forma_restore_20261114` sin errores; `20261114120000` y `20261114130000` aplicadas en FORMA PRUEBAS con
  `17_aplicar_mostrador_v1.ps1` (controles previos y posteriores OK, sin cambios en datos: 6 pedidos, 7 pagos, 6 clientes);
  push sin forzar: `piloto-20261106` = `2755cc5`; vista previa con caché v9 y archivos idénticos. Sitio principal sin cambios
  y compatible; anon recibe 401 en todo lo nuevo. Revisión con PRUEBA E2E Ventas sin crear datos: sin fallas de red.
- Presupuestos de WhatsApp (`20261114120000`, `quotes.js`) y operación de mostrador (`20261114130000`, `operacion.js`):
  venta rápida por código/escáner, cotizador de imprenta, clientes recurrentes, tickets 58/80 mm, borradores, códigos
  existentes, unidad de cobro y tipo operativo. Detalle: [PRESUPUESTOS_WHATSAPP.md](PRESUPUESTOS_WHATSAPP.md) y
  [OPERACION_MOSTRADOR_V1.md](OPERACION_MOSTRADOR_V1.md).
- **FORMA PRUEBAS (verificado en solo lectura el 14/11):** `20261113120000`, `20261113130000` y `20261113140000`
  **aplicadas** (17 controles OK: tabla de permisos con RLS, 3 funciones nuevas, 4 funciones de caja con el control nuevo,
  anon sin acceso, cobros de preventistas fuera de caja, cuentas nuevas inactivas). 0 permisos de caja vigentes; 4 perfiles,
  6 pedidos. El registro `supabase_migrations.schema_migrations` sigue en 29 (última `20261021041602`): las aplicadas por
  script controlado no figuran ahí. `20261114120000` y `20261114130000` **no están aplicadas**; el código nuevo las necesita
  antes de publicarse.
- Pruebas locales: `C:\FORMA\operacion\16_pruebas_presupuestos.ps1`.

## Git (06/11/2026)

- **Esta carpeta NO es un repositorio Git:** es la copia de trabajo descargada. No se usa para Git.
- Git 2.56.0.4 portátil oficial en `C:\FORMA\herramientas\`. Clon de `juli007kk-hash/SISTEMAFORMA` en `C:\FORMA\repo`.
- Rama remota `desarrollo/sprint-02-consolidacion` en `d66b63d`: verificada como base exacta de esta copia.
- Rama `piloto-20261106` **publicada en GitHub el 06/11** (commits `05caf5a` y `c20943c`). Producción sigue en `d66b63d`. El módulo de rendiciones queda fuera.
- **Vista previa:** https://piloto-20261106.sistemaforma.pages.dev. Sus 17 archivos públicos son idénticos al commit; caché
  `forma-staging-v5-20261104-piloto`; service worker registrado; sin errores de consola; apunta a FORMA PRUEBAS. El sitio principal
  `sistemaforma.pages.dev` no cambió (sigue en caché v4, con el `app.js` anterior).
- Respaldo actualizado 06/11: `C:\Respaldos\FORMA\2026-11-06\forma_pruebas_20261106.dump`, verificado y restaurado sin errores en la base local
  `forma_restore_20261106` (6 pedidos, 7 pagos, 3 usuarios, 49 productos, 122 variantes; 0 inconsistencias). Solo base de datos
  (`public` y `auth`): no incluye Storage, funciones Edge ni configuración del proyecto.
- Propuesta ejecutiva única: [PUESTA_EN_MARCHA_SISTEMA_FORMA_INTERNO.md](PUESTA_EN_MARCHA_SISTEMA_FORMA_INTERNO.md). Scripts en `C:\FORMA\operacion\`.

## Integración controlada (06/11/2026, autorizada)

- **Validación previa (solo lectura):** FORMA PRUEBAS coincide con la base local de pruebas en políticas (21), funciones, columnas y
  disparadores. Única diferencia ajena: `forma_representative_order_attribution` solo difiere en un salto de línea (misma lógica).
  0 turnos de caja abiertos. Resultados en `C:\FORMA\operacion\resultado_validacion\`.
- **Migraciones aplicadas en FORMA PRUEBAS** (una transacción con controles previos y posteriores, `8_aplicar_migraciones_forma_pruebas.ps1`):
  `20261104140000` (inventario) y `20261106130000` (producción sin importes). Verificado: editar insumo sí, costo y autor ocultos;
  política de pedidos sin producción; huella del tablero `db199d76…` idéntica al archivo probado. Datos sin cambios (6 pedidos, 7 pagos, 3 usuarios).
- **Registro de migraciones:** no se usó db push ni migration repair, por lo que estas dos versiones **no figuran** en
  `supabase_migrations.schema_migrations` (última registrada: `20261021041602`). Antes de usar la CLI de Supabase hay que conciliarlo con autorización.
- **Commit `5d846d0`** subido solo a `piloto-20261106` (sin forzar). La vista previa sirve `app.js`, `production.js`, `sw.js` e `index.html`
  idénticos al commit. El sitio principal sigue sin cambios.
- **Efecto en el sitio principal (misma base):** una cuenta de producción vería "Pago: $0" y Pedidos vacío hasta publicar el código nuevo.
- Alta de cuentas de prueba: [ALTA_CUENTAS_PRUEBA_E2E.md](ALTA_CUENTAS_PRUEBA_E2E.md).
- **13/11:** recuperación de contraseña («Olvidé mi contraseña» + pantalla de contraseña nueva) implementada en `app.js` e `index.html`,
  probada con Supabase Auth simulado. Detalle: [RECUPERACION_CONTRASENA.md](RECUPERACION_CONTRASENA.md).
- **13/11: recuperación publicada** en `piloto-20261106` (commits `f498481` y `7c1a34d`, sin forzar). Vista previa verificada
  (archivos idénticos, «Olvidé mi contraseña» visible, enlaces vencidos e inválidos correctos). Sitio principal y producción sin cambios.
- **13/11: PRUEBA E2E Ventas inició sesión** en la vista previa (rol VENDEDOR, catálogo y módulos permitidos). Su email válido es
  el registrado en Authentication → Users, no el alias de la guía.
- **13/11 (local, sin publicar):** permiso combinado vendedor + caja (caso Vani), migración `20261113120000` y controles de
  integración E2E (`C:\FORMA\operacion\9_control_e2e.ps1`). Detalle: [CONTROLES_INTEGRACION_E2E.md](CONTROLES_INTEGRACION_E2E.md).
- **13/11: control «antes» en FORMA PRUEBAS** (solo lectura): 6 pedidos, 7 pagos, 6 clientes, 4 usuarios; 0 cajas abiertas;
  0 datos E2E. Solo existe la cuenta PRUEBA E2E Ventas: faltan Caja, Producción, Reparto y Preventista.
- **13/11: decisión de arquitectura** (núcleo único + interno + web comercial): [ARQUITECTURA_ECOSISTEMA_FORMA.md](ARQUITECTURA_ECOSISTEMA_FORMA.md).
  No cambia la prioridad: terminar el interno.

## Plan maestro de finalización (13/11/2026, local, sin publicar)

- **Interfaz V2:** escritorio operativo (`dashboard.js`) como Inicio; catálogo como «Nueva venta» (solo admin, vendedor, preventista);
  menú lateral en computadora (≥1100 px), barra inferior desplazable en celular; Montserrat y negro #111111; indicadores reales por rol;
  producción y reparto sin importes. Probada con datos simulados: **requiere revisión visual**.
- **Migraciones nuevas:** `20261113130000` (cobros de preventistas fuera de la caja del local; la caja los informa aparte) y
  `20261113140000` (cuentas nuevas de Auth nacen desactivadas; obligatorio para la web comercial).
- **Pruebas locales (13/11, `13_pruebas_finales.ps1`):** privacidad de producción 20/20 · vendedor + caja 38/38 · **circuito de aceptación
  54/54** · permisos por módulo 135 · datos propios 49 · entregas e integridad de preventistas aprobadas · preventista 26/26 ·
  **ensayo de FORMA PRODUCCIÓN desde cero**: 33 migraciones, 21 políticas, 0 pedidos/clientes/pagos, y circuito 54/54 sobre esa base.
  Queda una base local de ensayo `forma_prod_ensayo_<fecha>` (no se borra).
- **Producción:** [FORMA_PRODUCCION_PROCEDIMIENTO.md](FORMA_PRODUCCION_PROCEDIMIENTO.md), scripts `11_exportar_datos_maestros.ps1` y
  `12_construir_forma_produccion.ps1`, `config.js` por entorno en el build de Cloudflare.
- Aceptación: [PRUEBAS_ACEPTACION.md](PRUEBAS_ACEPTACION.md). Web comercial: [CONTRATOS_WEB_COMERCIAL.md](CONTRATOS_WEB_COMERCIAL.md).

## Publicación controlada del piloto V2 (13/11/2026, autorizada)

- Respaldo nuevo `C:\Respaldos\FORMA\2026-11-13\forma_pruebas_20261113.dump` (huella verificada, 657 entradas) restaurado sin errores
  en `forma_restore_20261113` (0 inconsistencias).
- **Aplicadas en FORMA PRUEBAS** con `10_aplicar_caja_combinada.ps1`: `20261113120000`, `20261113130000`, `20261113140000`. Controles
  previos y posteriores aprobados; funciones de caja idénticas a los archivos probados; 6 pedidos y 7 pagos sin cambios; 0 permisos
  de caja otorgados. Sin registrar en `schema_migrations` (sin db push ni migration repair).
- Sitio principal compatible: archivos sin cambios y funciones de caja con la misma firma. Sin sesión, las funciones nuevas se rechazan.
- **`piloto-20261106` = `afd771c`** (push sin forzar). Vista previa con archivos idénticos al commit, caché v6, Montserrat, «Olvidé mi
  contraseña», Inicio y Nueva venta. Navegación por rol con cuentas reales: pendiente de la revisión visual.

## Bloqueos para usar SISTEMA FORMA en el negocio (13/11/2026)

Verificado el 13/11 (solo lectura): registro público de Supabase **deshabilitado** (`disable_signup=true`, sin usuarios anónimos);
sin sesión, 0 pedidos, renglones, pagos, clientes y perfiles; caja y costos rechazados. Privacidad de producción y preventistas:
aplicada en FORMA PRUEBAS (política sin producción, tablero sin importes) y probada localmente (20/20, 26/26, 49 controles);
falta confirmarla con las cuentas reales ([PRUEBA_E2E_ROLES.md](PRUEBA_E2E_ROLES.md)).

| # | Bloqueo | Tipo | Qué lo destraba |
|---|---|---|---|
| 1 | Prueba E2E sin completar y cuentas definitivas sin crear (Lulú admin, Vani vendedor + caja, Delivery repartidor; Julián se conserva). Preventistas: función futura | Operativo / autorización | [ALTA_PERSONAL_DEFINITIVO.md](ALTA_PERSONAL_DEFINITIVO.md): solo PRUEBA E2E Ventas como cuenta temporal |
| 2 | Vani (vendedor + caja) no puede operar caja: migración `20261113120000` y `app.js` sin aplicar/publicar | Autorización | Aplicar el SQL preparado y publicar en la vista previa |
| 3 | El código nuevo solo está en la vista previa; el sitio principal tiene la versión anterior (producción vería "Pago: $0", sin recuperación de contraseña) | Autorización | Decidir con qué dirección opera el negocio y publicar en la rama de producción |
| 4 | El backend es FORMA PRUEBAS (plan Free, sin respaldos automáticos) | Decisión | Elegir proyecto definitivo y política de respaldo antes de cargar datos reales |
| 5 | Correo integrado de Supabase con límite muy bajo por hora (recuperación de contraseñas) | Configuración | SMTP propio |
| 6 | Decisiones comerciales mínimas: cobro por Delivery al entregar, tasas reales de preventistas, rendiciones, tarifas de delivery. (El efectivo de preventistas ya no entra a la caja del local: `20261113130000`, local) | Comercial | Aprobación del responsable |
| 7 | Inventario y recetas reales sin cargar (1 insumo, 0 recetas) | Operativo | Cargar datos reales (no se inventan) |
| 8 | Registro de migraciones remoto desalineado (`20261104140000` y `20261106130000` aplicadas sin registrar) | Técnico | Conciliar con autorización antes de usar la CLI |
| 9 | Sin prueba en celular y tablet reales (preventista sin conexión) | Operativo | Probar en los dispositivos del negocio |

No bloqueantes, ya registrados: permisos amplios de `anon` mitigados por RLS; `forma-admin-users` responde 500 ante token inválido;
protección de contraseñas filtradas; alta automática de Auth como vendedor (mantener registro público deshabilitado).

## Funcionalidades terminadas (localmente)

| Área | Qué quedó |
|---|---|
| Migraciones | 29 en orden, versiones únicas (renombradas `202610180003`, `202610180004`, `202610180006`). Nuevas: `20261104120000` (pagos), `20261104130000` (`extensions.digest`), `20261104140000` (permisos de inventario) |
| Seguridad de la interfaz | XSS corregido en `app.js`; `msg()` muestra texto |
| Roles en la interfaz | El cajero ve Caja. El detalle del pedido oculta cobro y cambio de estado a los roles que el servidor rechaza (preventista, caja, producción, reparto) |
| Sesión | Cerrar sesión borra la sesión y los perfiles guardados; conserva los pedidos pendientes |
| Inventario | `inventory.js` edita pidiendo solo `id`; migración de permisos mínimos |
| PWA | Íconos de 192 y 512, `manifest` completo, versiones `?v=20261104-piloto-1`, caché `forma-staging-v5-20261104-piloto` |
| Respaldo | Restauración ensayada en la base local `forma_restore_20261104`: 0 errores, datos consistentes |
| Documentación | Roadmap, conciliación V4, puesta en marcha, prueba integral, guía para empleados, este archivo |

## Pruebas ejecutadas

**A. Locales en PostgreSQL 17 (aprobadas)**
- Reconstrucción desde cero: 29/29 migraciones; las 3 nuevas, idempotentes. Codificación UTF-8 sin texto dañado.
- Pruebas funcionales: 59/59 (pedidos, reintentos, pagos, sobrepago, cancelados, caja, estados, roles, acceso directo).
- Permisos de inventario: 14/14.
- Existentes en `supabase/tests/`: entregas, permisos por módulo (135), preventistas, datos propios (49).
- Circuito de preventista (`supabase/tests/representative_commission_circuit.sql`, 06/11/2026): **26/26** (ver la sección final).
- Producción sin importes (`supabase/tests/production_financial_privacy.sql`, migración `20261106130000`, 06/11/2026): **20/20**.
  Con la corrección aplicada siguen aprobadas: permisos por módulo (135), datos propios (49), entregas, integridad de preventistas
  y circuito de preventista (26). **Pendiente de autorización:** aplicarla en FORMA PRUEBAS y publicar `app.js` y `production.js`.
  Ver [SOLICITUD_AUTORIZACION_INTEGRACION.md](SOLICITUD_AUTORIZACION_INTEGRACION.md).
- Rendiciones y liquidaciones (`supabase/tests/representative_remittances_settlements.sql`, 06/11/2026): **36/36**, con la migración
  `20261106120000` aplicada dos veces (idempotente) dentro de la transacción revertida. Módulo V1.1, fuera del piloto:
  [MODULO_RENDICIONES_LIQUIDACIONES.md](MODULO_RENDICIONES_LIQUIDACIONES.md).
- Restauración del respaldo: aprobada.

**B. Simuladas (navegador con red falsa)**
- XSS: 21 ejecuciones → 0.
- Circuito del vendedor: doble clic, sin conexión con sincronización usando la misma clave, rechazo del servidor, pago con corte y reintento, validación de importes y del pago mínimo.
- Caja del cajero, los 6 roles sin errores de JavaScript, cierre de sesión, pendientes aislados por usuario.
- Preventista: crea pedido; los controles quedan ocultos para los roles que el servidor rechaza.

**C. Contra Supabase real**
- Hechas, solo de lectura: Auth operativo, registro desactivado, función `forma-admin-users` desplegada, funciones clave existentes y cerradas para `anon`.
- **Pendiente:** todo el circuito con escritura ([PRUEBA_INTEGRAL_PILOTO.md](PRUEBA_INTEGRAL_PILOTO.md), partes A6–A9, B y C).

## Archivos modificados o creados

- **Código:** `app.js`, `inventory.js`, `index.html`, `sw.js`, `manifest.json`, `icon-192.png` (nuevo), `icon-512.png` (nuevo).
- **Migraciones:**
  - nuevas: `20261104120000_…`, `20261104130000_…`, `20261104140000_…`;
  - renombradas: `202610180003_forma_inventory_operations.sql`, `202610180004_guard_order_delivery_payment.sql`, `202610180006_forma_cash_module.sql`.
- **Documentación:** `README.md`, `docs/ROADMAP_SISTEMA_FORMA.md`, `docs/CONCILIACION_V4.md`, `docs/PROCEDIMIENTO_PUESTA_EN_MARCHA.md`, `docs/PRUEBA_INTEGRAL_PILOTO.md`, `docs/GUIA_OPERACION_PILOTO.md`, `docs/ESTADO_ACTUAL_DESARROLLO.md`, `docs/PROPUESTA_INTEGRACION_PILOTO.md`.
- **Pruebas:** `supabase/tests/representative_commission_circuit.sql` (nueva; no se publica en Cloudflare).
- **Módulo V1.1 (fuera del piloto):** `supabase/migrations/20261106120000_forma_representative_remittances_settlements.sql`,
  `supabase/tests/representative_remittances_settlements.sql`, sección de rendiciones en `representatives.js`, `docs/MODULO_RENDICIONES_LIQUIDACIONES.md`.
- **Propuesta ejecutiva:** `docs/PUESTA_EN_MARCHA_SISTEMA_FORMA_INTERNO.md`.
- **Respaldos de los originales**, fuera del repositorio: `C:\Respaldos\FORMA\codigo_original_20261104\`, `C:\Respaldos\FORMA\migraciones_duplicadas_original_20261104\`, `C:\Respaldos\FORMA\interfaz_original_20261104\`.

## Problemas pendientes (técnicos)

1. Prueba integral con Supabase real.
2. Aplicar `20261104140000` en FORMA PRUEBAS.
3. Alinear el historial de migraciones remoto antes de cualquier `db push`.
4. ~~Producción ve importes~~: corregido en local (`20261106130000`), pendiente de aplicar. Reparto sigue viendo el importe de sus entregas asignadas (lo necesita para cobrar el saldo).
5. No se pueden buscar ni reutilizar clientes existentes.
6. No hay CSP; `cliente.js` sin escapar (portal V2).
7. Paginación de tableros (100, 150, 200 registros).
8. Restauración en un proyecto Supabase con dueños y permisos.
9. Pruebas en tablet y celular.

## Decisiones comerciales pendientes

1. ¿El cajero cobra pedidos?
2. ¿Se cobra sobre presupuestos?
3. ¿Cada vendedor cobra cualquier pedido o solo los suyos?
4. ¿El efectivo exige caja abierta?
5. Confirmar el anticipo 100 % / 50 % y si la seña excluye el delivery.
6. Recargo por cuotas del 12 %.
7. **Preventista:** tasa provisional de pruebas 10 % (confirmada; la real queda pendiente), base de cálculo (subtotal hoy; el V4 dice cobro neto sin delivery), si puede cargar anticipos (hoy sí, al crear) y cobros posteriores (hoy no). Rendiciones y liquidaciones: 10 decisiones en [MODULO_RENDICIONES_LIQUIDACIONES.md](MODULO_RENDICIONES_LIQUIDACIONES.md) §5.
8. Tarifas de delivery.
9. Descuentos y topes.
10. Usar FORMA PRUEBAS como base del piloto.

## Bloqueos que requieren autorización

El orden completo y el procedimiento de Git están en [PROPUESTA_INTEGRACION_PILOTO.md](PROPUESTA_INTEGRACION_PILOTO.md).
Copia protegida de esta carpeta: `C:\Respaldos\FORMA\copia_local_20261106\`, con sus huellas SHA256.

| Acción | Sistema | Riesgo | Respaldo | Reversión |
|---|---|---|---|---|
| Respaldo nuevo (lo ejecuta el responsable) | FORMA PRUEBAS (lectura) | Nulo | — | — |
| Aplicar `20261104140000` en el SQL Editor | FORMA PRUEBAS | Bajo (solo permisos) | Respaldo del día | `revoke` en el procedimiento |
| Crear cuentas de empleados y de prueba (las crea el responsable) | Auth de FORMA PRUEBAS | Bajo | — | Desactivar el usuario |
| Prueba integral con datos "PRUEBA E2E" | FORMA PRUEBAS | Bajo (quedan pedidos de prueba) | Respaldo del día | Cancelar los pedidos |
| Llevar los cambios a Git: commit y push a una rama de vista previa y después a la rama de trabajo | GitHub y Cloudflare | Medio | Respaldos locales | Rollback de Cloudflare / `git revert` |

## Próxima tarea exacta

1. El responsable autoriza el paquete de arriba.
2. Hace el respaldo y aplica `20261104140000`.
3. Crea las cuentas de prueba.
4. Abre `http://localhost:8771`. Es la vista previa local: se levanta con `servidor.ps1` sobre la carpeta generada por `construir_dist.ps1`, los dos en la carpeta temporal de la sesión, o reconstruyendo desde el repositorio.
5. Ejecuta [PRUEBA_INTEGRAL_PILOTO.md](PRUEBA_INTEGRAL_PILOTO.md).

## Nota operativa: PostgreSQL local

- Versión: **PostgreSQL 17.11**. Servicio: **`postgresql-x64-17`**. Arranque: **manual**. Después de reiniciar la computadora queda detenido.
- Verificar el estado (PowerShell común):
  ```powershell
  Get-Service postgresql-x64-17
  ```
- Si dice `Stopped`, iniciarlo desde **PowerShell como administrador**:
  ```powershell
  Start-Service postgresql-x64-17
  ```
- El servidor debe seguir **restringido a localhost** (`listen_addresses='localhost'`; `pg_hba.conf` solo 127.0.0.1 y ::1). No abrirlo a la red.
- Si una prueba falla con *"Connection refused"* en el puerto 5432, el servicio está detenido: **no reinstalar PostgreSQL ni cambiar
  contraseñas**. Alcanza con iniciar el servicio.

## Riesgos de publicación

- Publicar `inventory.js` sin la migración rompe solo la edición de insumos.
- Si los equipos no recargan, pueden seguir con el `app.js` viejo (vulnerable). La caché `v5` y `?v=` lo fuerzan, pero hay que hacer Ctrl+F5.
- FORMA PRUEBAS es plan Free: sin respaldos automáticos y se pausa si queda inactivo.
- El historial de migraciones remoto está desalineado: **no usar `db push`**.

## Resultado de la prueba de preventista (06/11/2026)

Ejecutada en `forma_test_b` con datos ficticios, dentro de una transacción revertida: al terminar quedaron 0 pedidos y 0 usuarios.
Archivo: `supabase/tests/representative_commission_circuit.sql`. Resultado final: **26 aprobadas, 0 fallidas**.

| # | Control | Resultado |
|---|---|---|
| 1 | Preventista no habilitada no puede vender | Aprobada (`PREVENTISTA_NO_HABILITADO`) |
| 2–3 | Admin habilita a la preventista y fija una tasa ficticia del 10 % | Aprobadas |
| 4–5 | La preventista crea un presupuesto a precio oficial (3000), atribuido a ella | Aprobadas |
| 6 | No puede bajar el precio | Aprobada (`PRICE_CHANGED`) |
| 7–11 | Aislamiento: cada preventista ve solo sus pedidos y clientes; ventas ve el pedido | Aprobadas |
| 12–13 | No registra cobros posteriores ni cambia estados | Aprobadas |
| 14 | Informativo: **sí puede cargar un anticipo al crear el pedido** | Confirmado (requiere decisión comercial) |
| 15 | Ventas cobra el pedido de la preventista | Aprobada |
| 16 | Cobrado pero sin entregar: comisión 0 | Aprobada |
| 17–20 | Circuito real: ventas confirma → cola de producción → producción completa (listo) → ventas entrega (retiro) | Aprobadas |
| 21 | No retroactiva: una tasa posterior a la creación del pedido no se aplica (`sin_regla`, 0) | Aprobada |
| 22 | **Positiva: entregado y totalmente cobrado → comisión estimada 300 (10 % de 3000), `estimado_elegible`** | Aprobada |
| 23–26 | Otra preventista no ve sus comisiones; no modifica su tasa; no ve costos; si se la suspende, no vende | Aprobadas |

Notas:
- La comisión se estima solo con el pedido **entregado y totalmente cobrado**, sobre el subtotal, con la tasa vigente **al crear el pedido**.
- Dentro de una sola transacción, la tasa (fechada con `clock_timestamp()`) queda posterior al pedido (fechado con `now()`). Por eso
  el control 22 adelanta una hora la fecha de la tasa, como preparación de la prueba. En el uso real esto no ocurre: la tasa se fija
  antes de las ventas. **Un pedido cargado antes de fijar la tasa de la preventista no genera comisión estimada.**
- Las correcciones fueron todas de la prueba; el código del sistema no se modificó.
