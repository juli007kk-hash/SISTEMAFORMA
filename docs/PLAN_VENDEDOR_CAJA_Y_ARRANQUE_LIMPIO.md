# SISTEMA FORMA — Vendedor + caja (Vani) y arranque con datos limpios (13/11/2026)

Informe para decidir. **No se aplicó ni publicó nada.** No contiene credenciales.

## 1. Estado exacto

| Pieza | Archivo | Estado |
|---|---|---|
| Migración | `supabase/migrations/20261113120000_forma_staff_cash_capability.sql` | Lista; en el commit local `303eaa7` (sin push) |
| SQL para el SQL Editor | `docs/sql/sql_editor_caja_combinada_20261113120000.sql` | Estado previo (huellas de las 4 funciones de caja), cambio en una transacción, verificación y reversión exacta |
| Prueba | `supabase/tests/staff_cash_capability.sql` | 38/38 en la base local |
| Interfaz | `app.js` | Versión del commit `303eaa7` + dos ajustes locales sin commit: mensajes de error legibles y botón **«Cambiar nombre»** en Admin → Usuarios (usa la función `forma-admin-users` ya desplegada; sirve para poner "Julián") |

## 2. Qué cambia en la base

| Objeto | Cambio |
|---|---|
| `forma_staff_capabilities` (tabla nueva) | Quién tiene el permiso «cash», quién lo otorgó o quitó y cuándo. RLS activo, **sin políticas** y sin permisos para `anon`/`authenticated`: el navegador no la lee ni la escribe |
| `forma_can_operate_cash()` (nueva) | Verdadero para admin y caja activos, y para un **vendedor activo con permiso vigente** |
| `forma_admin_set_staff_capability()` / `forma_admin_staff_capabilities()` (nuevas) | Solo admin. El permiso solo se otorga a un vendedor activo |
| `forma_cash_open`, `forma_cash_manual`, `forma_cash_close`, `forma_cash_snapshot` | **Solo cambia la línea de control de acceso** (comparado línea por línea con la versión vigente) |
| Políticas RLS existentes | **Ninguna cambia** (pedidos, pagos, clientes, perfiles, inventario, producción y entregas quedan igual) |
| Cobros y pedidos (`forma_register_payment`, `forma_create_order`) | Sin cambios: Vani ya cobra y vende como vendedora |

## 3. Pruebas locales

- **Vendedor + caja: 38/38.** Incluye: nadie se otorga el permiso a sí mismo; caja no lo otorga; sin acceso directo a la tabla;
  solo a vendedores activos; Vani abre caja, vende con cobro en efectivo (entra a su turno), registra un egreso, consulta y cierra
  (esperado 2.700, diferencia 0, cierre a su nombre); al cambiar de rol o desactivarse pierde el permiso; al quitarlo se conserva el
  historial; caja y admin siguen operando; producción, reparto y preventista sin acceso.
- **Sin regresiones** con la migración aplicada: permisos por módulo 135/135, datos propios 49/49, circuito de preventista 26/26.
- **Interfaz (datos simulados):** sin permiso no hay Caja; con permiso «VENDEDOR + CAJA» y Caja visible; otro vendedor sin caja;
  quitar el permiso oculta Caja; «Cambiar nombre» guarda el nombre y rechaza nombres inválidos; sin errores de JavaScript.

## 4. Vani no recibe permisos administrativos

- Su rol sigue siendo `seller`. El permiso «cash» solo habilita las 4 funciones de caja.
- Probado: con el permiso, las funciones de admin la rechazan; no ve la pestaña Admin; no puede cambiar su rol ni otorgarse permisos.
- No ve costos de insumos (el costo sigue cerrado para todos salvo funciones de admin).

## 5. Plan de aplicación (cuando se autorice)

1. **Base (FORMA PRUEBAS):** script con el mismo patrón ya usado el 06/11: confirma destino y huellas, aplica en una transacción,
   verifica antes de confirmar. Alternativa: los bloques A → B → C del SQL Editor.
2. **Interfaz:** commit de `app.js` y documentación en `piloto-20261106`, push sin forzar, verificación de los archivos publicados.
3. **Prueba real:** Julián habilita caja a PRUEBA E2E Ventas (reactivada temporalmente) o a Vani cuando exista; abre, cobra, egreso,
   cierra; quita el permiso; control `9_control_e2e.ps1`.
4. Orden indiferente: si la base se aplica antes, la vista previa actual sigue igual (no muestra Caja al vendedor); si se publica
   antes la interfaz, el vendedor no ve Caja hasta aplicar la base.

**Reversión:** bloque R del SQL (restaura las 4 funciones exactas anteriores y elimina las nuevas; la tabla se borra solo si está
vacía, para conservar el historial) y revertir el commit en la rama del piloto. Ninguna reversión toca pedidos ni cobros.

### Compatibilidad con el sitio principal (verificado el 13/11, solo lectura)

FORMA PRUEBAS es la base **compartida** por la vista previa y `sistemaforma.pages.dev`. El sitio principal (código del 18–19/10) usa
`forma_cash_open`, `forma_cash_manual`, `forma_cash_close` y `forma_cash_snapshot` con los **mismos nombres y parámetros**, que la
migración no cambia, y muestra Caja solo al admin, que sigue autorizado. No usa los objetos nuevos. **Compatible.**
Diferencia esperada: un vendedor con permiso de caja solo ve Caja en la vista previa (el sitio principal no la muestra).

### Secuencia exacta (cuando se autorice)

| # | Operación | Herramienta | Verificación | Reversión |
|---|---|---|---|---|
| 1 | Aplicar la migración en FORMA PRUEBAS | `C:\FORMA\operacion\10_aplicar_caja_combinada.ps1` (controles previos: registro 29/`20261021041602`, política de pedidos del 06/11, tabla inexistente, huellas de las 4 funciones de caja; verificación antes de confirmar) | Salida "CONFIRMADO"; 0 permisos otorgados; pedidos y pagos sin cambios | Bloque R de `docs/sql/sql_editor_caja_combinada_20261113120000.sql` |
| 2 | Push del commit local a `piloto-20261106` (sin forzar) | `7_push_actualizacion_piloto.ps1` (remoto esperado `7c1a34d`) | Archivos publicados idénticos al commit; botón «Cambiar nombre» visible | Revertir el commit en la rama del piloto |
| 3 | Nombre visible "Julián" | Admin → Usuarios → «Cambiar nombre» | Aparece "Julián" | Volver a cambiarlo |
| 4 | Prueba real del permiso | «Habilitar caja» a una cuenta vendedora (PRUEBA E2E Ventas reactivada o Vani) → abrir, cobrar, egreso, cerrar → «Quitar caja» | `9_control_e2e.ps1 -Etiqueta caja-combinada` | «Quitar caja» |

## 6. Riesgos en FORMA PRUEBAS

| Riesgo | Nivel | Mitigación |
|---|---|---|
| Un vendedor con permiso abre, cobra y cierra la caja él solo | Medio (control interno) | Cierre a su nombre; un admin revisa cada cierre; el permiso se quita en un clic |
| Sitio principal (versión anterior) | Bajo | No muestra Caja a vendedores; nada se rompe |
| Error en las funciones de caja | Bajo | Mismo código salvo el control; reversión exacta; la transacción no deja cambios si falla |
| Registro de migraciones desalineado | Bajo (ya conocido) | Se suma a la conciliación pendiente antes de usar la CLI |

## 7. Propuesta: comenzar la operación real con datos limpios

**Recomendación: un proyecto Supabase nuevo para producción ("FORMA OPERACIÓN"), construido desde el repositorio, y FORMA PRUEBAS
intacto como entorno de validación.**

| Paso | Qué se hace | Por qué |
|---|---|---|
| 1 | Crear el proyecto nuevo (idealmente plan con respaldos diarios) | Datos reales separados; respaldos automáticos |
| 2 | Aplicar las migraciones del repositorio en orden, con registro limpio | Mismo esquema probado; historial de migraciones alineado desde el inicio |
| 3 | Copiar **solo** catálogo y configuración: categorías, productos, variantes, medios de pago, ajustes | Precios oficiales sin re-cargar; sin pedidos, cobros ni clientes ficticios |
| 4 | Desplegar `forma-admin-users`, configurar Auth (registro público deshabilitado, URL del sitio, SMTP propio) | Mismas protecciones |
| 5 | Crear las 4 cuentas: Julián, Lulú (admin), Vani (vendedor + caja), Delivery | Solo personal real |
| 6 | Publicar el sistema interno apuntando al proyecto nuevo (producción), y dejar la vista previa apuntando a FORMA PRUEBAS | Pruebas futuras sin tocar datos reales |
| 7 | Primer día: abrir caja con el efectivo real y empezar | Corte limpio |

- No se borra nada: FORMA PRUEBAS conserva sus 6 pedidos, 7 cobros y usuarios de prueba. FORMA PEDIDOS (anterior) no se toca.
- Alternativa más simple pero menos segura: operar en FORMA PRUEBAS desde una fecha de corte. **No recomendada**: mezcla pedidos
  ficticios y reales, comparte la base con las pruebas y no tiene respaldos automáticos.
- Requiere autorizaciones separadas: crear el proyecto, publicar en producción y configurar Auth/SMTP.
