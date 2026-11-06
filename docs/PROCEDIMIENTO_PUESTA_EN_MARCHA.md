# SISTEMA FORMA — Procedimiento de puesta en marcha del piloto

Preparado: 04/11/2026. **Ningún paso de este documento se ejecutó todavía.** Cada bloque requiere autorización.

Entornos: Supabase **FORMA PRUEBAS** (`exlrbhwrsqncxjrknpnn`) · Cloudflare Pages `sistemaforma.pages.dev`
(rama `desarrollo/sprint-02-consolidacion`). Producción anterior (FORMA PEDIDOS `hhxjnkecdcyczloyhbdu` y Netlify
`preeminent-tartufo-ca31ac`) **no se toca**.

---

## 0. Antes de empezar (obligatorio)

1. **Respaldo nuevo de FORMA PRUEBAS** con el mismo procedimiento del 04/11/2026:
   ```
   & "C:\Program Files\PostgreSQL\17\bin\pg_dump.exe" "host=<HOST_POOLER> port=5432 dbname=postgres user=postgres.exlrbhwrsqncxjrknpnn sslmode=require" -n public -n auth -Fc -W -f "C:\Respaldos\FORMA\<FECHA>\forma_pruebas_<FECHA>.dump"
   ```
   - El código de salida tiene que ser 0.
   - Guardar la huella: `Get-FileHash <archivo> -Algorithm SHA256`.
   - Copiar el archivo a un pendrive.
2. Confirmar en Supabase → Authentication → Sign In / Providers que **"Allow new users to sign up" sigue desactivado**.
3. Anotar los conteos actuales desde Table Editor (orders, payments, profiles) para compararlos al final.

---

## 1. Supabase: cambios mínimos para el piloto

### 1.1 Qué cambia

| Migración | Efecto en FORMA PRUEBAS | Riesgo |
|---|---|---|
| `20261104120000_forma_payment_requests_consolidation.sql` | Ninguno: la tabla y la función ya existen idénticas | Nulo |
| `20261104130000_forma_create_order_extensions_digest.sql` | Ninguno: la función ya usa `extensions.digest` | Nulo |
| `20261104140000_forma_inventory_admin_edit_history_grants.sql` | **Agrega permisos** para editar insumos y leer su historial; RLS los limita a admin | Bajo |

Solo la tercera cambia algo. Las dos primeras dejan registrado en el repositorio lo que ya existe.

### 1.2 Cómo aplicarla, sin CLI y sin `db push`

1. Supabase → **SQL Editor** → nueva consulta.
2. Pegar el contenido de `supabase/migrations/20261104140000_forma_inventory_admin_edit_history_grants.sql` entre `begin;` y `commit;`.
3. Ejecutar.

### 1.3 Verificación (solo lectura)

```sql
select has_column_privilege('authenticated','public.forma_inventory_items','name','UPDATE')      as editar_insumo,   -- true
       has_column_privilege('authenticated','public.forma_inventory_items','cost','SELECT')      as leer_costo,      -- false
       has_column_privilege('authenticated','public.forma_stock_movements','reason','SELECT')    as ver_historial,   -- true
       has_column_privilege('authenticated','public.forma_stock_movements','created_by','SELECT') as ver_autor;      -- false
```

### 1.4 Reversión (si algo falla)

```sql
begin;
revoke update (code, name, unit, min_stock, cost, active) on public.forma_inventory_items from authenticated;
revoke select (item_id, quantity_delta, reason, created_at) on public.forma_stock_movements from authenticated;
commit;
```

### 1.5 Historial de migraciones: se posterga

- El historial remoto no registra las versiones de 12 dígitos, aunque sus objetos existen.
- **No ejecutar `supabase db push`** hasta alinearlo. Si se ejecuta, el CLI intentaría volver a correr migraciones ya aplicadas.
- La alineación (`supabase migration repair --status applied …`) toca solo el registro, pero necesita el CLI, que no está instalado. Además no es necesaria para el piloto. Queda como tarea posterior con su propia autorización.

### 1.6 Cuentas de empleados

1. Entrar con la cuenta admin existente → **Admin → Usuarios**.
2. Crear una cuenta por persona con el rol que corresponda: vendedor, caja, producción, reparto.
3. Las contraseñas temporales las define el responsable. **No se guardan en el repositorio ni en el chat.**
4. Si la lista de usuarios no carga, la función de servidor `forma-admin-users` no está desplegada o le falta configuración en Supabase. Revisarlo antes del piloto.

### 1.7 Datos existentes

- Las tres migraciones no modifican datos.
- FORMA PRUEBAS contiene **pedidos y pagos de prueba anteriores** (6 pedidos y 7 pagos al 21/10/2026). Antes de operar con clientes reales, decidir si se cancelan desde la aplicación o se dejan identificados.
- No se borran sin autorización.

---

## 2. Cloudflare Pages: publicación

### 2.1 Qué se publica

- Cloudflare construye con `node scripts/build-cloudflare.mjs`, que copia a `dist/` **solo** los archivos públicos.
- No publica migraciones ni código de servidor.
- Cambios de esta versión:

| Archivo | Cambio |
|---|---|
| `app.js` | XSS, rol cajero, cierre de sesión |
| `inventory.js` | La edición de insumos pide solo el `id` de vuelta |
| `index.html` | Versiones `?v=20261104-piloto-1` e ícono |
| `sw.js` | Caché `forma-staging-v5-20261104-piloto`, que obliga a descargar la versión nueva |
| `manifest.json`, `icon-192.png`, `icon-512.png` | Íconos para instalar la aplicación en Windows |

### 2.2 Orden obligatorio

1. Aplicar primero la migración de inventario (1.2). El nuevo `inventory.js` la necesita para editar insumos; el resto de la aplicación funciona igual sin ella.
2. Commit en la rama `desarrollo/sprint-02-consolidacion` y push. Cloudflare publica automáticamente esa rama.
3. Comprobar en GitHub que la validación automática pasó (validación de estructura y build).
4. Abrir `https://sistemaforma.pages.dev/` y forzar la recarga (Ctrl+F5). En F12 → Application → Service Workers, confirmar que la caché activa sea `forma-staging-v5-20261104-piloto`.

### 2.3 Reversión de la publicación

- **Rápida:** Cloudflare → Pages → proyecto → Deployments → despliegue anterior → **Rollback to this deployment**.
- **Por código:** `git revert` del commit y push.
- Después de revertir, los equipos deben recargar con Ctrl+F5; el service worker anterior vuelve a tomar el control al publicarse.

---

## 2.4 Vista previa antes de publicar

- **Local (sin cambios remotos):** la carpeta pública se replica con construir_dist.ps1, que imita a uild-cloudflare.mjs, y se sirve en http://localhost:8771. Se abre en Chrome o Edge de esta computadora y usa FORMA PRUEBAS.
- **Cloudflare:** subir la versión a una rama aparte (por ejemplo piloto-20261104) genera una URL de vista previa del tipo https://piloto-20261104.sistemaforma.pages.dev, sin cambiar sistemaforma.pages.dev. Hay que confirmar en Cloudflare → Settings → Builds → *Preview deployments* que las ramas no productivas estén habilitadas. Requiere autorizar un push.

## 3. Prueba integral con Supabase real (antes de usar con clientes)

Detalle completo, con la separación entre pasos de solo lectura y de escritura: [PRUEBA_INTEGRAL_PILOTO.md](PRUEBA_INTEGRAL_PILOTO.md).

Usar cuentas de prueba y datos marcados **"PRUEBA E2E"**. Cada paso debe dar el resultado indicado:

| # | Paso | Resultado esperado |
|---|---|---|
| 1 | Entrar como admin, vendedor, caja, producción y reparto | Cada uno ve solo su menú. El cajero ve **Caja** |
| 2 | Vendedor: carrito → cliente "PRUEBA E2E" → presupuesto | Pedido creado; el total coincide con el carrito |
| 3 | Pasar a confirmado sin anticipo | Rechazado |
| 4 | Registrar el anticipo; repetir el mismo cobro | Un solo pago; el saldo es correcto |
| 5 | Cobrar más que el saldo | Bloqueado |
| 6 | Admin o caja abre caja; cobro en efectivo; cierre | Esperado = apertura + efectivo; la diferencia se calcula |
| 7 | Producción: avanzar a producción → listo | Permitido solo con el pago mínimo |
| 8 | Retiro: listo → entregado · Delivery: asignar → en camino → entregado con receptor | El estado se actualiza; con saldo pendiente no se entrega |
| 9 | Admin: editar un insumo y ver su historial | Funciona (requiere 1.2) |
| 10 | Cerrar la aplicación, volver a abrir | Los pedidos y pagos siguen ahí |

---

## 4. Respaldo y recuperación durante el piloto

- **Respaldo diario** al cierre: el comando del paso 0, en una carpeta con la fecha, más una copia en pendrive.
- **Recuperación:** restaurar en un proyecto Supabase **descartable**, nunca encima del original, con `pg_restore` desde la copia `.dump`.
- **Ensayado el 04/11/2026** con el respaldo orma_pruebas_20261104.dump (SHA256  8BDF63F…D59D6A), en la base local nueva orma_restore_20261104:
  - 0 errores;
  - 32 tablas public, 27 tablas uth, 34 funciones, 21 políticas y 7 disparadores;
  - registros: 6 pedidos, 7 pagos, 6 clientes, 3 usuarios, 49 productos y 122 variantes;
  - consistencia: pagado = suma de pagos y sin registros huérfanos.
- La restauración usó --no-owner --no-acl: los dueños y permisos de Supabase se recrean al restaurar en un proyecto Supabase.
- La base restaurada contiene datos confidenciales y se conserva hasta que el responsable autorice eliminarla.
- Supabase Free pausa los proyectos inactivos y no tiene respaldos automáticos. Por eso el respaldo diario manual es obligatorio.
