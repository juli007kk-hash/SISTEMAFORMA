# SISTEMA FORMA — Personal real y alta de las cuentas definitivas (13/11/2026)

No contiene emails ni contraseñas. Las cuentas se crean solo con autorización y las crea un admin desde **Admin → Usuarios**.

## Personal para el lanzamiento

| Persona | Acceso | Rol en el sistema | Estado del permiso |
|---|---|---|---|
| Julián | Administrador general | `admin` (cuenta existente) | Listo. **Se conserva**; es la cuenta protegida (no puede quitarse su propio rol) |
| Lulú | Administradora | `admin` | Listo en el sistema: falta crear la cuenta |
| Vani | Vendedora + cajera, sin funciones de admin | `seller` + permiso **«Operar caja»** | Vender y cobrar: listo con el rol Vendedor. Abrir, operar y cerrar caja: requiere aplicar `20261113120000` y publicar `app.js` (preparado y probado localmente, 38/38) |
| Delivery | Solo sus entregas | `delivery` (Repartidor) | Listo: ve solo entregas asignadas, sin pagos ni clientes. No cobra (decisión comercial pendiente si cobra al entregar) |

Preventistas: función futura (fase 2). Probada localmente (26/26); no se crean cuentas ahora.
Producción y caja como roles separados: hoy no hay personas con esos puestos. El tablero de producción lo usan los admins.

## Cuentas existentes en FORMA PRUEBAS (control de solo lectura, 13/11/2026)

| Cuenta (nombre visible) | Rol | Activa | Historial | Qué hacer |
|---|---|---|---|---|
| Julián (hoy figura con su email como nombre) | admin | Sí | 3 pedidos, 2 cobros, 4 turnos de caja | Conservar. Opcional: nombre visible "Julián" |
| empleado prueba | seller | No | Ninguno | Dejar desactivada |
| Empleado Prueba 2 | seller | No | 3 pedidos, 5 cobros | Dejar desactivada (tiene historial: no borrar) |
| PRUEBA E2E Ventas | seller | **No** (desactivada) | Ninguno | Reactivar solo si se autoriza para la prueba E2E; desactivar al terminar |

- **Lulú, Vani y Delivery no existen todavía.** Julián es hoy el **único usuario activo y el único admin**.
- Los 6 pedidos y 7 cobros existentes son de pruebas anteriores (Julián y Empleado Prueba 2): si el negocio arranca en FORMA PRUEBAS,
  conviven con los pedidos reales (decisión pendiente: proyecto definitivo, bloqueo 4).

## Qué pruebas necesitan cuentas reales y cuáles no

| Prueba | Cómo | ¿Cuenta temporal? |
|---|---|---|
| Permisos de todos los roles (135), datos propios (49), producción sin importes (20), entregas, preventistas (26), vendedor + caja (38) | Automáticas en la base local, usuarios ficticios dentro de transacciones revertidas | **No** |
| Inicio de sesión, recuperación de contraseña, pantalla por rol | Real, en la vista previa | No: con las cuentas definitivas |
| Pedido, cobro, caja, producción y entrega de punta a punta | Real, con datos "PRUEBA E2E" | **Solo PRUEBA E2E Ventas** (ya existe), para no dejar pedidos de prueba a nombre de Vani |
| Vendedor + caja | Real: «Habilitar caja» sobre PRUEBA E2E Ventas, probar y «Quitar caja»; luego habilitarlo a Vani | No (usa la de Ventas) |
| Entregas | Real con la cuenta definitiva de Delivery sobre un pedido "PRUEBA E2E" | No |
| Privacidad de producción y preventista con cuenta real | Opcional: ya probada localmente y aplicada en FORMA PRUEBAS | No (si se quiere, una cuenta temporal y desactivarla) |

**No hace falta crear** PRUEBA E2E Caja, Producción, Reparto ni Preventista.

## Cuentas de prueba a desactivar después de la validación

- **PRUEBA E2E Ventas**: desactivar al terminar (Admin → Usuarios → Desactivar). Conserva su historial; no se borra.
- Cualquier otra cuenta no reconocida que aparezca en el control (sección 9): revisar antes; si tiene historial, solo desactivar.

## Procedimiento de alta (cuando se autorice)

**Antes de empezar**
1. Autorizar y aplicar `docs/sql/sql_editor_caja_combinada_20261113120000.sql` en FORMA PRUEBAS y publicar `app.js` en la vista previa
   (sin esto Vani vende y cobra, pero un admin debe abrir y cerrar la caja).
2. Decidir con qué dirección trabaja el negocio (vista previa o sitio principal actualizado).
3. Tener el email real de cada persona (uno que use y reciba correos).

**Alta de cada cuenta (la hace Julián)**
1. Admin → Usuarios → Crear usuario: nombre visible, rol y email real.
   - Lulú → **Admin** · Vani → **Vendedor interno** · Delivery → **Repartidor**.
2. Contraseña temporal larga y aleatoria, **que no se comunica**: cada persona entra a la app, toca **«Olvidé mi contraseña»** con su email
   y crea la suya. Así ni el admin ni Claude la conocen.
3. Vani: en su fila, **«Habilitar caja»** (después del paso 1 de «Antes de empezar»). Nunca cambiar su rol a Admin.
4. Cada persona inicia sesión y confirma lo que ve:
   - Lulú: ADMIN, todas las pestañas.
   - Vani: «VENDEDOR + CAJA»; Inicio, Pedidos, Caja, Producción, Entregas; sin Admin.
   - Delivery: REPARTO; Inicio, Pedidos y Entregas con solo lo asignado.
5. Ejecutar el control `9_control_e2e.ps1 -Etiqueta personal`: sección 9 con los roles correctos y el permiso de caja de Vani.

**Recomendaciones**
- Dos administradores (Julián y Lulú) evitan quedar sin acceso; el sistema impide quitar el último admin.
- Si la misma persona vende, cobra y cierra la caja, un admin revisa cada cierre (diferencia y egresos).
- Verificación en dos pasos para admins (decisión del V4): pendiente; no está implementada.
