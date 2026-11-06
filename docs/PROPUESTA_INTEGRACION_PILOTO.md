# SISTEMA FORMA — Propuesta única de integración del piloto (06/11/2026)

Nada de esto está ejecutado. Cada paso requiere autorización y se hace en este orden. No contiene credenciales.
Entornos: Supabase **FORMA PRUEBAS** (`exlrbhwrsqncxjrknpnn`) · GitHub (rama `desarrollo/sprint-02-consolidacion`) · Cloudflare Pages `sistemaforma.pages.dev`.
No se toca FORMA PEDIDOS, `main` ni Netlify.

## Protección de los cambios locales (ya hecho, solo local)

- Copia completa de esta carpeta: `C:\Respaldos\FORMA\copia_local_20261106\` (107 archivos), verificada contra el original.
- Huellas SHA256 de cada archivo: `C:\Respaldos\FORMA\copia_local_20261106.sha256.txt`.
- Originales previos a los cambios: `C:\Respaldos\FORMA\codigo_original_20261104\`, `...\migraciones_duplicadas_original_20261104\`, `...\interfaz_original_20261104\`.
- La carpeta de trabajo **no se usa para Git**: el clon va en otra carpeta y la carpeta actual no se sobrescribe.

## Resumen de operaciones

| # | Operación | Sistema | Quién | Riesgo | Respaldo | Reversión |
|---|---|---|---|---|---|---|
| 1 | Respaldo actualizado | FORMA PRUEBAS (lectura) | Responsable | Nulo | — | — |
| 2 | Restauración de prueba del respaldo | PostgreSQL local, base nueva | Claude | Nulo | El propio respaldo | Se conserva la base |
| 3 | Migración de inventario `20261104140000` | FORMA PRUEBAS | Responsable (SQL Editor) | Bajo: solo permisos | Paso 1 | `revoke` (§3) |
| 4 | Cuentas de usuarios | Auth de FORMA PRUEBAS | Responsable | Bajo | — | Desactivar el usuario |
| 5 | Llevar los cambios a GitHub en una rama de vista previa | GitHub | Claude, con autorización para instalar Git | Medio | Copia local 06/11 | Borrar la rama |
| 6 | Vista previa en Cloudflare y prueba integral | Cloudflare (vista previa) + FORMA PRUEBAS | Responsable + Claude | Bajo: pedidos "PRUEBA E2E" | Paso 1 | Cancelar esos pedidos |
| 7 | Publicación e instalación PWA | Cloudflare (sitio principal) + equipos | Claude + responsable | Medio | Despliegue anterior de Cloudflare | Rollback en Cloudflare / `git revert` |

## 1. Respaldo actualizado

Igual que el del 04/11 ([PROCEDIMIENTO_PUESTA_EN_MARCHA.md](PROCEDIMIENTO_PUESTA_EN_MARCHA.md) §0). Lo ejecuta el responsable, con la conexión
escrita por él en la ventana, que nunca se guarda. Destino: `C:\Respaldos\FORMA\2026-11-DD\` + archivo `.sha256.txt`. No se sube a GitHub.

## 2. Restauración de prueba

- Se restaura en una base local **nueva** `forma_restore_2026MMDD`: nunca se sobrescribe `forma_test_a`, `forma_test_b` ni `forma_restore_20261104`.
- Solo `localhost`. Verificación con `06_verificar_restauracion.sql`: tablas, funciones, políticas, disparadores y conteos.
- Los datos restaurados son confidenciales: no se leen registros de clientes.

## 3. Migración de inventario

- SQL Editor de FORMA PRUEBAS → pegar `supabase/migrations/20261104140000_forma_inventory_admin_edit_history_grants.sql` → Run.
- Es idempotente: si se ejecuta dos veces, la segunda no cambia nada.
- Verificación y `revoke` de reversión: [PROCEDIMIENTO_PUESTA_EN_MARCHA.md](PROCEDIMIENTO_PUESTA_EN_MARCHA.md) §1.3–1.4.
- **No** usar `supabase db push` ni `migration repair`: el historial remoto está desalineado.
- Se aplica **antes** de la vista previa, porque la vista previa usa la misma base.

## 4. Cuentas de usuarios

- Las crea el responsable desde Administración → Usuarios (función `forma-admin-users`). Claude no crea cuentas ni maneja contraseñas.
- Mínimo para el piloto: 1 admin, 1 ventas, 1 caja, 1 producción, 1 reparto, 1 preventista.
- **Preventista:** después de crear la cuenta, el admin la habilita en Preventistas, con su código y su tasa. La tasa real es una decisión comercial pendiente:
  sin tasa la preventista vende igual, pero no ve comisión estimada. **Fijar la tasa antes de que cargue ventas:** la comisión no es
  retroactiva, y los pedidos cargados antes de la tasa no generan comisión estimada.
- Para la prueba integral: cuentas con nombre "PRUEBA E2E …", que se desactivan al terminar.

## 5. Llevar los cambios a GitHub (procedimiento seguro)

**Requiere autorizar:** instalar Git, clonar y hacer push **solo** a una rama nueva `piloto-20261106`.
No se toca `desarrollo/sprint-02-consolidacion` hasta el paso 7.

1. **Instalar Git** desde la fuente oficial: `winget install --id Git.Git -e` o el instalador de https://git-scm.com.
2. **Clonar en una carpeta nueva** (no en la carpeta actual). La URL la da el responsable (GitHub → Code → HTTPS):
   ```powershell
   git clone --branch desarrollo/sprint-02-consolidacion <URL-del-repositorio> C:\FORMA\repo
   ```
3. **Comprobar la base.** La rama de GitHub tiene que ser la misma de la que se descargó esta copia:
   - cada archivo **no modificado** debe ser idéntico entre el clon y `C:\Respaldos\FORMA\copia_local_20261106\`;
   - los archivos modificados del clon deben coincidir con los originales en `C:\Respaldos\FORMA\codigo_original_20261104\` (y carpetas hermanas).
   - Si hay **cualquier** otra diferencia, alguien cambió la rama después de la descarga: **se frena** y se concilia a mano. No se pisa nada.
4. **Crear la rama de vista previa:** `git switch -c piloto-20261106`.
5. **Renombrar las migraciones con `git mv`**, para conservar el historial:
   ```powershell
   git mv supabase/migrations/202610180001_forma_inventory_operations.sql     supabase/migrations/202610180003_forma_inventory_operations.sql
   git mv supabase/migrations/202610180001_guard_order_delivery_payment.sql   supabase/migrations/202610180004_guard_order_delivery_payment.sql
   git mv supabase/migrations/202610180005_forma_cash_module.sql              supabase/migrations/202610180006_forma_cash_module.sql
   ```
6. **Copiar solo los archivos de esta lista** desde la carpeta de trabajo al clon:
   - código: `app.js`, `inventory.js`, `index.html`, `sw.js`, `manifest.json`, `icon-192.png`, `icon-512.png`;
   - migraciones nuevas: `20261104120000_…`, `20261104130000_…`, `20261104140000_…`;
   - documentación: `README.md`, `docs/ROADMAP_SISTEMA_FORMA.md`, `docs/CONCILIACION_V4.md`, `docs/PROCEDIMIENTO_PUESTA_EN_MARCHA.md`,
     `docs/PRUEBA_INTEGRAL_PILOTO.md`, `docs/GUIA_OPERACION_PILOTO.md`, `docs/ESTADO_ACTUAL_DESARROLLO.md`, `docs/PROPUESTA_INTEGRACION_PILOTO.md`;
   - prueba nueva: `supabase/tests/representative_commission_circuit.sql`.
7. **Revisar antes del commit:** `git status` debe mostrar exactamente esa lista y los 3 renombres. Nada más: ni `.env`, ni respaldos, ni claves.
   `git diff --stat` para ver el tamaño de cada cambio.
8. **Commit y push solo de la rama nueva:**
   ```powershell
   git commit -m "Piloto 06/11: seguridad XSS, roles en detalle, PWA, migraciones consolidadas, inventario y documentación"
   git push -u origin piloto-20261106
   ```
   El inicio de sesión en GitHub lo hace el responsable en la ventana que abre Git. Claude no escribe credenciales.
9. **Reversión:** borrar la rama `piloto-20261106` en GitHub. El sitio principal no cambia.

Alternativa sin instalar Git: subir los archivos por la web de GitHub. **No se recomienda:** los renombres de migraciones quedan como
archivos borrados y nuevos, y es fácil equivocarse con la carpeta.

## 6. Vista previa en Cloudflare y prueba integral

- Antes de empezar, confirmar en Cloudflare → proyecto → Settings → Builds → **Preview deployments** que las ramas que no son de producción estén habilitadas.
- Con el push, Cloudflare publica `https://piloto-20261106.sistemaforma.pages.dev`, sin cambiar `sistemaforma.pages.dev`.
- Comprobar el despliegue en los check-runs de GitHub y que la vista previa cargue `app.js?v=20261104-piloto-1`.
- Ejecutar [PRUEBA_INTEGRAL_PILOTO.md](PRUEBA_INTEGRAL_PILOTO.md) (A, B y C) sobre la vista previa, con las cuentas "PRUEBA E2E".
  Incluye el circuito de la preventista: crear pedido, quedar sin conexión, sincronizar una vez y que ventas cobre.
- Al terminar: cancelar los pedidos "PRUEBA E2E" y desactivar esas cuentas.

## 7. Publicación e instalación PWA

- Solo si el paso 6 aprueba: unir `piloto-20261106` en `desarrollo/sprint-02-consolidacion`. Cloudflare publica `sistemaforma.pages.dev`.
- Reversión: Cloudflare → Deployments → despliegue anterior → **Rollback to this deployment**, o `git revert` del commit.
- En cada equipo, recargar forzado (Ctrl+F5), porque la caché `forma-staging-v5-20261104-piloto` reemplaza la anterior. Instalar:
  - **Android / Chrome:** menú ⋮ → *Instalar aplicación* (o *Agregar a pantalla principal*).
  - **iPhone / iPad / Safari:** Compartir → *Agregar a inicio*.
  - **Computadora / Chrome o Edge:** ícono de instalar en la barra de direcciones.
- Verificar en la tablet o el celular de la preventista: inicio de sesión, catálogo, pedido sin conexión y sincronización
  ([GUIA_OPERACION_PILOTO.md](GUIA_OPERACION_PILOTO.md) §10–11).
