# SISTEMA FORMA — Rendiciones y liquidaciones de preventistas (06/11/2026)

Estado: **implementado localmente (V1.1); no forma parte de la rama del piloto ni está aplicado en Supabase.**
Archivos: `supabase/migrations/20261106120000_forma_representative_remittances_settlements.sql`,
`supabase/tests/representative_remittances_settlements.sql`, sección "Rendiciones y liquidaciones" de `representatives.js`.

## 1. Búsqueda de desarrollo anterior

Se revisaron: el historial completo de Git (119 commits, ramas `main`, `desarrollo/sprint-01` y `desarrollo/sprint-02-consolidacion`),
todas las migraciones y funciones SQL, el índice del respaldo de FORMA PRUEBAS del 04/11 (solo nombres de objetos), 20 versiones
comprimidas anteriores en Descargas y Escritorio (FORMA PEDIDOS V2.2, versión publicada en Netlify, código fuente original,
SOMOS FORMA V3.x, FORMA HUB, kits; también archivos comprimidos dentro de otros) y los documentos maestros y de dirección.

| Hallazgo | Dónde | Estado |
|---|---|---|
| Tablas `forma_commissions` (por pago, estados pending/approved/settled/reversed) y `forma_commission_settlements` (período, total, pagada) | `202610170001_forma_operacion_integral.sql` (17/10) | **Solo esquema.** Ninguna función las escribe. `forma_admin_reports` lee `forma_commissions` (siempre vacía) |
| Tabla `forma_commission_rules` (tasa por producto o categoría) | misma migración | Solo esquema, sin uso |
| Tasas versionadas por preventista, comisión estimada por pedido | `202610190010`, `20261020174348` | **Implementado y probado** |
| Texto "Liquidación informativa por pedido" | `representatives.js` | Es la lista de comisiones estimadas, no una liquidación |
| Reglas de rendición: "efectivo cobrado por representante: se registra pendiente de rendir; FORMA recibe rendición y luego habilita liquidación" | Documento Maestro V4 §5 | **Solo planificado** |
| Panel "Pendiente de rendir / Pendiente de liquidar" | V4 §5, roadmap | Solo planificado |
| Versiones anteriores (V2.2, V3, Netlify, HUB) | Descargas | Mencionan "Rol Representante FORMA y comisiones"; **ningún cálculo de rendiciones** |

**Conclusión:** no se encontró ninguna implementación anterior de rendiciones en las fuentes disponibles. La única fuente no revisada
es la base de producción anterior **FORMA PEDIDOS** (`hhxjnkecdcyczloyhbdu`), que no se consulta sin autorización. Si la
funcionalidad que se recuerda existió, solo podría estar ahí o en una planilla externa.

## 2. Qué se implementó (sin reglas comerciales nuevas)

| Función | Detalle | Quién |
|---|---|---|
| Ventas atribuidas | Pedidos no cancelados de la preventista y su total | Ya existía (atribución automática) |
| Dinero recibido de clientes | Pagos registrados **por la preventista** en sus pedidos: efectivo por un lado, otros medios aparte | Cálculo nuevo, sin cambiar pagos |
| Pendiente de rendir | Efectivo cobrado − efectivo recibido por FORMA (regla V4: solo efectivo) | Cálculo nuevo |
| Rendiciones parciales o completas | La preventista **declara**; admin o caja **confirma lo recibido** (puede ser distinto) o rechaza con motivo. También se puede registrar una entrega en mano | `forma_remittance_declare`, `forma_remittance_resolve`, `forma_remittance_register` |
| Fecha y responsable de recepción | `resolved_at` y `resolved_by` en cada rendición | Nuevo |
| Diferencias | Declarado − recibido, por rendición y acumulado | Nuevo |
| Comisión estimada | Misma regla vigente: subtotal × tasa vigente al crear el pedido, solo entregado y totalmente cobrado | Sin cambios en el cálculo |
| Comisión liquidable | Estimada que todavía no está en una liquidación vigente | Nuevo |
| Historial de tasas | Ya existía (`forma_representative_commission_terms`) | Sin cambios |
| Liquidaciones e historial | Admin emite por período (fecha de entrega), marca pagada o anula con motivo. Un pedido no se liquida dos veces; anular lo libera | `forma_settlement_create`, `forma_settlement_mark_paid`, `forma_settlement_annul` |
| Cuenta corriente | Admin y caja ven todas (caja sin comisiones); la preventista, solo la suya | `forma_representative_account` |

**Seguridad:**
- Las tablas nuevas no tienen acceso directo: todo pasa por funciones con control de rol.
- La preventista **no puede** confirmar sus rendiciones, registrar recepciones, liquidar ni cambiar su tasa.
- Nadie confirma su propia rendición.
- Las operaciones son idempotentes: si se reintenta con la misma clave, no se duplica nada.
- **No se descuentan comisiones del efectivo rendido** y **no se mueve la caja**.

## 3. Pruebas (datos ficticios, base local, transacción revertida)

Ver la sección final de [ESTADO_ACTUAL_DESARROLLO.md](ESTADO_ACTUAL_DESARROLLO.md). La pantalla se probó en el navegador con datos
simulados para preventista y admin: controles por rol, escape de XSS, validación de importes y reintento con la misma clave tras un corte.

## 4. Hallazgo técnico (sin cambios)

Si la caja del local está abierta, el anticipo en **efectivo** que cobra una preventista se suma automáticamente a la caja del local
(`forma_cash_payment_trigger`), aunque el dinero esté en manos de la preventista. Al cerrar la caja aparecería un faltante falso
hasta que la preventista rinda. No se corrigió porque define cómo se integran rendición y caja (decisión 3).

## 5. Decisiones comerciales pendientes

1. **Tasa real** de cada preventista (hoy provisional 10 % solo en pruebas). Se carga desde Preventistas → Configurar tasa.
2. ¿La preventista puede cobrar en efectivo? Hoy solo puede cargar un **anticipo al crear el pedido**; los cobros posteriores los hace ventas.
3. **Rendición y caja:** cuando FORMA recibe una rendición, ¿ingresa a la caja abierta? Y los anticipos en efectivo de preventistas, ¿se excluyen de la caja automática (ver hallazgo)?
4. ¿Quién confirma rendiciones: admin, caja o ambos? (hoy ambos).
5. ¿Qué se hace con las diferencias (faltantes o sobrantes): se descuentan, se reclaman, se registran solamente?
6. ¿La liquidación exige rendición completa? El V4 dice que FORMA habilita la liquidación después de la rendición. Hoy son independientes: el sistema solo muestra ambos saldos.
7. ¿Se pueden compensar comisiones contra efectivo pendiente? No se hace sin regla aprobada.
8. Frecuencia de liquidación (semanal o quincenal) y fecha que define el período (hoy: fecha de entrega del pedido).
9. Base de la comisión: subtotal (hoy) o cobro neto sin delivery (V4); tasas por familia de servicio.
10. Si un pedido con anticipo de la preventista se cancela: ¿se devuelve el dinero y cómo afecta lo pendiente de rendir?

## 6. Integración con la plataforma central

1. **No bloquea el piloto:** queda fuera de `piloto-20261106`. El panel de Preventistas funciona igual sin esta migración; si el módulo no está aplicado, muestra "no disponible".
2. Después del piloto y con las decisiones 2 a 6 tomadas: aplicar `20261106120000` en FORMA PRUEBAS por SQL Editor (aditiva; se puede repetir). Revertirla implica borrar las tablas y funciones nuevas y las columnas agregadas a `forma_commission_settlements`; no toca datos existentes.
3. Publicar `representatives.js` en una rama de vista previa, probar con cuentas "PRUEBA E2E" y recién después unir a la rama de trabajo.
4. Si se decide integrar con caja (decisión 3), se hace en una migración aparte que ajuste `forma_cash_payment_trigger` y registre la rendición recibida como ingreso del turno.
