# SISTEMA FORMA — Alta de cuentas de prueba E2E (06/11/2026)

> **Reemplazado el 13/11:** solo se usa la cuenta PRUEBA E2E Ventas (ya creada). No crear las demás.
> Cuentas definitivas del personal: [ALTA_PERSONAL_DEFINITIVO.md](ALTA_PERSONAL_DEFINITIVO.md).

Dónde: vista previa https://piloto-20261106.sistemaforma.pages.dev, con la sesión del **admin actual**. Base: FORMA PRUEBAS.
Las contraseñas las elige e ingresa el responsable: no se escriben en este documento, en el chat ni en el repositorio.

## Paso 1. Crear las cinco cuentas (Admin → Usuarios → Crear usuario)

| Nombre | Rol (lista) | Email |
|---|---|---|
| PRUEBA E2E Ventas | Vendedor interno | `<tu correo>+e2e-ventas@gmail.com` |
| PRUEBA E2E Caja | Caja | `<tu correo>+e2e-caja@gmail.com` |
| PRUEBA E2E Producción | Producción | `<tu correo>+e2e-produccion@gmail.com` |
| PRUEBA E2E Reparto | Repartidor | `<tu correo>+e2e-reparto@gmail.com` |
| PRUEBA E2E Preventista | Preventista | `<tu correo>+e2e-preventista@gmail.com` |

- Las direcciones con "+" son de tu propia casilla de Gmail: no pertenecen a terceros y cualquier correo llega a tu bandeja.
- **Cuentas ya creadas:** el email válido es **exclusivamente el registrado en Supabase → Authentication → Users** (o en
  Admin → Usuarios). Puede no coincidir con esta tabla: por ejemplo, PRUEBA E2E Ventas se creó con otro correo. Para ingresar o
  recuperar la contraseña usá ese correo registrado. No se cambia el correo ni se crea otra cuenta.
- "Contraseña temporal": una distinta para cada cuenta, de 12 caracteres o más. Guardalas fuera del sistema.
- Después de cada alta debe aparecer "Usuario creado." y la cuenta en la lista.

## Paso 2. Habilitar a la preventista (Preventistas, con el admin)

1. "Habilitar o actualizar preventista": Usuario = PRUEBA E2E Preventista; Código = `PRUEBA-E2E`; "Habilitado" marcado; **Guardar preventista**.
2. "Configurar tasa comercial": Preventista = PRUEBA E2E Preventista · PRUEBA-E2E; Porcentaje = `10`; **Guardar nueva tasa**.
3. En "Historial de tasas" debe figurar "PRUEBA E2E Preventista · 10% · vigente".

La tasa del 10 % es **provisional de prueba** y debe quedar guardada **antes** de que la preventista registre cualquier pedido: la comisión no es retroactiva.

## Al terminar la prueba

Admin → Usuarios → **Desactivar** cada cuenta PRUEBA E2E (no se borra historial). Preventistas → editar PRUEBA-E2E → desmarcar "Habilitado".
