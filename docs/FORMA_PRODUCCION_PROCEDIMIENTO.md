# SISTEMA FORMA — Procedimiento para crear FORMA PRODUCCIÓN (13/11/2026)

**Preparado, no ejecutado.** Cada paso remoto requiere autorización. No contiene credenciales.
Entornos — no confundir: **FORMA PRUEBAS** (`exlrbhwrsqncxjrknpnn`, validación) · **FORMA PEDIDOS** (`hhxjnkecdcyczloyhbdu`, anterior, no se toca)
· **FORMA PRODUCCIÓN** (nuevo, solo datos reales).

## 0. Qué contiene y qué no

| Contiene | No contiene |
|---|---|
| Esquema completo: 33 migraciones del manifiesto (`supabase/produccion/manifiesto_migraciones.txt`), con políticas RLS y funciones seguras | Pedidos, clientes, cobros, caja, inventario de prueba, comisiones |
| Datos maestros aprobados: categorías, productos, variantes (precios), medios de pago, ajustes | Usuarios de FORMA PRUEBAS |
| Registro de migraciones alineado desde el inicio | Rendiciones V1.1 (`20261106120000`, no publicada) |

## 1. Crear el proyecto (lo hace el titular)

1. Supabase → New project: nombre **FORMA PRODUCCIÓN**, región cercana (la misma de FORMA PRUEBAS: us-east-2), contraseña de base fuerte
   guardada por el titular (nunca en el repositorio ni en el chat).
2. Plan: para respaldos diarios automáticos hace falta un plan pago (servicio pago: requiere decisión del titular). Con plan Free,
   el respaldo depende del script local (paso 7) y se debe ejecutar a diario.
3. Anotar: identificador del proyecto (20 caracteres), host del **Session pooler**, URL `https://<ref>.supabase.co` y la clave **publishable**.

## 2. Datos maestros (revisión obligatoria)

1. `C:\FORMA\operacion\11_exportar_datos_maestros.ps1` (lectura de FORMA PRUEBAS) → `C:\FORMA\produccion\datos_maestros_<fecha>.sql` + SHA256.
2. El responsable **revisa y aprueba precios y productos** (el script no inventa ni cambia precios). Retirar productos de prueba si los hubiera.

## 3. Construir la base

1. Ensayo local (ya automatizado): `13_pruebas_finales.ps1` construye una base nueva desde cero y corre el circuito de aceptación.
2. Real: `C:\FORMA\operacion\12_construir_forma_produccion.ps1 -Ref <ref> -HostPooler <host> -DatosMaestros <archivo>`.
   - Rechaza FORMA PRUEBAS, FORMA PEDIDOS y cualquier proyecto con tablas. Una sola transacción: si falla, el proyecto queda vacío.
   - Registra cada versión en `supabase_migrations.schema_migrations` (historial limpio para la CLI).
   - Verifica: 0 pedidos/clientes/pagos, productos cargados, producción sin lectura de pedidos, alta de Auth desactivada.

## 4. Auth (panel de Supabase → Authentication)

| Ajuste | Valor |
|---|---|
| Registro público (Allow new users to sign up) | **Desactivado** |
| Usuarios anónimos | Desactivado |
| Site URL | Dirección definitiva del sistema interno (ej. dominio propio o `sistemaforma.pages.dev`) |
| Redirect URLs | La misma dirección (sin barra final) |
| Plantilla «Reset Password» | Con `{{ .ConfirmationURL }}` |
| Protección de contraseñas filtradas | Activada (si el plan lo permite) |
| Longitud mínima de contraseña | 12 |
| SMTP propio | Authentication → Emails → SMTP: host, puerto, usuario y remitente del proveedor elegido (lo carga el titular) |

## 5. Función `forma-admin-users`

- Desplegar `supabase/functions/forma-admin-users/index.ts` en el proyecto nuevo (CLI: `supabase functions deploy forma-admin-users
  --project-ref <ref>`, o editor de funciones del panel). Usa las variables que Supabase inyecta (URL y clave de servicio): no se
  cargan claves a mano. Verificar: sin sesión responde 401.

## 6. Cloudflare Pages

- Mismo proyecto `sistemaforma`, rama de producción. En **Settings → Environment variables → Production** (no en Preview):
  - `FORMA_SUPABASE_URL = https://<ref>.supabase.co`
  - `FORMA_SUPABASE_PUBLISHABLE_KEY = sb_publishable_…` (pública; el build rechaza claves secretas)
- El build (`scripts/build-cloudflare.mjs`) genera `config.js` con esas variables. Las vistas previas, sin variables, siguen usando
  FORMA PRUEBAS. Así las pruebas nunca escriben en producción.
- Publicar: merge de la rama del piloto aprobada en la rama de producción (requiere autorización) → Cloudflare despliega.
- **Reversión:** Cloudflare → Deployments → «Rollback» al despliegue anterior (inmediato). Base: el esquema solo agrega; si hiciera
  falta, restaurar el respaldo del paso 7.

## 7. Respaldos y restauración

- Diario: `1_respaldo_forma_pruebas.ps1` adaptado al proyecto nuevo (mismo comando `pg_dump -Fc -n public -n auth` con
  `user=postgres.<ref>`), copia en pendrive. Retención sugerida: 7 diarios + 4 semanales.
- Mensual: restaurar en una base local nueva (`2_restauracion_prueba.ps1`) y verificar conteos.
- Advertencia: el respaldo de base no incluye Storage, funciones Edge ni la configuración del proyecto: este documento es la guía para recrearlos.

## 8. Usuarios

Crear solo las 4 cuentas reales según [ALTA_PERSONAL_DEFINITIVO.md](ALTA_PERSONAL_DEFINITIVO.md): el primer admin (Julián) se crea en
Authentication → Users y se promueve con una sentencia única en el SQL Editor (`update public.profiles set role='admin', active=true,
display_name='Julián' where email='<su email>'`); las demás cuentas, desde Admin → Usuarios. Contraseñas: cada persona con «Olvidé mi contraseña».

## 9. PWA

En cada computadora o celular: abrir la dirección definitiva en Chrome/Edge → menú → «Instalar SOMOS FORMA». Después de cada
publicación, cerrar y abrir la app (los scripts se piden primero a la red; la caché solo se usa sin conexión).

## 10. Primer día

1. Control `9_control_e2e.ps1` apuntando al proyecto nuevo (0 pedidos). 2. Vani abre caja con el efectivo real. 3. Primer pedido real.
4. Al cierre: arqueo, cierre de caja y respaldo.

## Mantenimiento mínimo

| Frecuencia | Tarea |
|---|---|
| Diaria | Cierre de caja; respaldo; revisar pedidos con saldo |
| Semanal | Revisar cierres (diferencias y egresos) y usuarios activos |
| Mensual | Ensayo de restauración; revisar precios |
| Ante cada cambio | Pruebas locales (`13_pruebas_finales.ps1`), vista previa, aprobación, publicación |
