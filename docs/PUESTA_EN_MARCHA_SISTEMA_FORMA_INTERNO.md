# SISTEMA FORMA INTERNO — Propuesta ejecutiva de puesta en marcha (06/11/2026)

Nada remoto se ejecutó: Supabase, GitHub y Cloudflare siguen sin cambios. No contiene credenciales.
El detalle operativo de cada paso está en [PROPUESTA_INTEGRACION_PILOTO.md](PROPUESTA_INTEGRACION_PILOTO.md).
Los scripts están en `C:\FORMA\operacion\` (fuera del repositorio).

## 1. Respaldo y restauración

| Elemento | Estado |
|---|---|
| Respaldo anterior | 04/11/2026, `C:\Respaldos\FORMA\2026-11-04\` (sin cambios) |
| **Respaldo actualizado** | **Hecho 06/11/2026 01:51:** `C:\Respaldos\FORMA\2026-11-06\forma_pruebas_20261106.dump` (348.086 bytes, SHA256 en `.sha256.txt`). Solo lectura, pooler `aws-0-us-east-2.pooler.supabase.com`; la contraseña no se guardó. Estructura válida: 659 entradas; 59 tablas con datos, 38 funciones, 21 políticas, 7 disparadores; misma composición que el 04/11 |
| **Restauración aislada** | **Hecha** en la base local nueva `forma_restore_20261106` (solo localhost), sin errores. Se recuperaron 32 tablas de `public` y 27 de `auth`, 34 funciones, 21 políticas RLS y 7 disparadores. Registros: 6 pedidos, 7 pagos, 6 clientes, 3 usuarios (admin 1, ventas 2), 49 productos, 122 variantes. Consistencia: 0 inconsistencias en pagos, saldos y referencias |
| **Qué NO incluye** | Archivos de Storage, funciones Edge (`forma-admin-users`), configuración de Auth y del proyecto, secretos, y dueños y permisos de los roles internos de Supabase (se restauró con `--no-owner --no-acl`). **No es una recuperación completa del proyecto Supabase:** recupera la base de datos (`public` y `auth`) |
| Copia del código local | `C:\Respaldos\FORMA\copia_local_20261106\`, con huellas SHA256 |

## 2. Estado del repositorio Git

- Git 2.56.0.4 **portátil**, desde la publicación oficial de Git for Windows (hash y firma verificados), en `C:\FORMA\herramientas\`. Sin instalación de sistema.
- Clon del repositorio privado `juli007kk-hash/SISTEMAFORMA` en `C:\FORMA\repo` (carpeta nueva). La credencial de GitHub se borró al terminar.
- Rama remota `desarrollo/sprint-02-consolidacion` en `d66b63d` (21/10/2026). **Verificado:** es exactamente la base de la copia de trabajo; solo difieren los cambios conocidos del piloto.
- El clon conserva los finales de línea del repositorio (`core.autocrlf=false`), para no generar diferencias falsas.
- La copia de trabajo de Descargas no se modificó ni se usa para Git.

## 3. Estado de la rama del piloto

- `piloto-20261106` creada **localmente** en el clon, con el **commit local `05caf5a`** sobre `d66b63d` (24 archivos, verificados idénticos a la copia de trabajo). **Sin push.**
- La documentación actualizada después del commit (resultado del respaldo y la restauración) queda en la copia de trabajo y entra en un segundo commit local antes del push.
- Excluido a propósito: el módulo de rendiciones y liquidaciones (V1.1), que queda para después del piloto.
- Controles hechos sobre la rama:
  - sin `.env`, claves ni respaldos;
  - las comprobaciones del validador del repositorio pasan a mano;
  - el build de Cloudflare publica los íconos nuevos.
- La validación automática de GitHub solo corre en ramas `desarrollo/**`, así que no corre sobre esta rama.

## 4. Migraciones que deben aplicarse

| Migración | En FORMA PRUEBAS | Acción |
|---|---|---|
| `20261104120000` pagos | Ya existe idéntica | Ninguna (documenta lo existente) |
| `20261104130000` `extensions.digest` | Ya existe | Ninguna |
| `20261104140000` permisos de inventario | **Falta** | **Aplicar** por SQL Editor (solo permisos, idempotente, con `revoke` de reversión) |
| Renombres `202610180003/4/6` | Contenido ya aplicado | Ninguna (solo nombres de archivo) |
| `20261106120000` rendiciones y liquidaciones | No | **No aplicar en el piloto.** Después, con decisiones comerciales |

Nunca `db push` ni `migration repair`: el historial remoto está desalineado.

## 5. Pruebas reales pendientes

Aprobadas en local, en la base de PostgreSQL:

| Prueba | Resultado |
|---|---|
| Migraciones | 29 |
| Funcionales | 59 |
| Inventario | 14 |
| Preventistas | 26 |
| Rendiciones | 36 |

Pendientes en la vista previa contra FORMA PRUEBAS:
1. [PRUEBA_INTEGRAL_PILOTO.md](PRUEBA_INTEGRAL_PILOTO.md) A6–A9, B y C con cuentas y datos "PRUEBA E2E": venta, cobro, caja, producción, entrega e inventario.
2. Circuito de la preventista en su dispositivo real: pedido sin conexión, que se sincronice una sola vez, y que ventas cobre.
3. Instalación PWA y actualización de versión en la computadora del negocio y en la tablet o celular.
4. Al terminar: cancelar los pedidos de prueba y desactivar las cuentas de prueba.

## 6. Procedimiento de publicación

1. Commit **local** en `piloto-20261106`, después de una última revisión de `git status`.
2. `5_push_vista_previa.ps1`: sube **solo** esa rama. El inicio de sesión lo hace el responsable y la credencial se borra al final.
3. Cloudflare genera `https://piloto-20261106.sistemaforma.pages.dev`. Antes, confirmar que *Preview deployments* esté habilitado. El sitio principal no cambia.
4. Prueba integral (punto 5) sobre la vista previa.
5. Si aprueba: unir `piloto-20261106` en `desarrollo/sprint-02-consolidacion` y subir. Cloudflare publica `sistemaforma.pages.dev`.
6. Reversión: rollback en Cloudflare al despliegue anterior, o `git revert`. Antes del paso 5, basta con borrar la rama.

## 7. Instalación en la computadora del negocio (Windows)

1. Abrir **Microsoft Edge** o **Google Chrome** en `https://sistemaforma.pages.dev`.
2. Iniciar sesión con la cuenta del empleado. Cada persona usa la suya.
3. Instalar la aplicación desde el ícono **"Instalar aplicación"** de la barra de direcciones, o desde el menú: *Aplicaciones → Instalar este sitio como aplicación*.
4. Fijarla en la barra de tareas: clic derecho en el ícono → *Anclar a la barra de tareas*.
5. Al publicar una versión nueva: cerrar y volver a abrir la aplicación; si no se actualiza, **Ctrl+F5**. La versión vigente usa la caché `forma-staging-v5-20261104-piloto`.
6. Al terminar el turno: **Cerrar sesión**. Los pedidos pendientes sin conexión se conservan por usuario.
7. No guardar contraseñas en el navegador de una computadora compartida.
8. La computadora del negocio **no necesita** PostgreSQL ni Git: solo el navegador.

## 8. Acciones que requieren tu aprobación

| # | Acción | Sistema | Quién | Riesgo | Respaldo / reversión |
|---|---|---|---|---|---|
| 1 | ~~Respaldo actualizado~~ **Hecho 06/11** | FORMA PRUEBAS, lectura | Responsable | Nulo | — |
| 2 | ~~Restauración aislada~~ **Hecha 06/11** | PostgreSQL local | Claude + contraseña local | Nulo | Base nueva `forma_restore_20261106` |
| 3 | Aplicar `20261104140000` por SQL Editor | FORMA PRUEBAS | Responsable | Bajo | Respaldo 1 / `revoke` |
| 4 | Crear las cuentas de empleados y de prueba; habilitar a la preventista con su código y la tasa provisional del 10 % | Auth de FORMA PRUEBAS | Responsable | Bajo | Desactivar usuario / suspender tasa |
| 5 | Commit local y push de `piloto-20261106` | GitHub (rama nueva) | Claude; inicio de sesión del responsable | Medio | Borrar la rama |
| 6 | Vista previa y prueba integral "PRUEBA E2E" | Cloudflare (vista previa) + FORMA PRUEBAS | Responsable + Claude | Bajo | Cancelar pedidos de prueba |
| 7 | Unir a la rama de trabajo y publicar en `sistemaforma.pages.dev` | GitHub + Cloudflare | Claude | Medio | Rollback de Cloudflare / `git revert` |
| 8 | Instalar la PWA en la computadora y en el dispositivo de la preventista | Equipos del negocio | Responsable | Nulo | Desinstalar la aplicación |

Orden recomendado: 1 → 2 → 3 → 4 → 5 → 6 → 7 → 8. El push de la vista previa (5) no depende de 1–4 y puede adelantarse,
pero la prueba integral (6) necesita la migración (3) y las cuentas (4).
