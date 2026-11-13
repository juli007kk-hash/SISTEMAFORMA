# SISTEMA FORMA — Recuperación de contraseña (13/11/2026)

No contiene tokens, enlaces de recuperación ni contraseñas.

## Cómo funciona

Usa el mecanismo oficial de Supabase Auth, sin librerías externas:

1. **Inicio de sesión → «Olvidé mi contraseña»**: la app pide el enlace con `POST /auth/v1/recover?redirect_to=<origen del sitio>`.
   Siempre muestra el mismo aviso, para no revelar qué emails tienen cuenta. Después de un envío, el botón espera 60 segundos.
2. **Correo de Supabase** (plantilla «Reset Password», con `{{ .ConfirmationURL }}`): Supabase valida el enlace y vuelve al sitio
   con un token temporal en el fragmento (`#…`). El fragmento nunca llega al servidor de Cloudflare.
3. **Pantalla «Crear contraseña nueva»**: la app lee el token una sola vez, lo **borra de la barra de direcciones** y lo guarda
   solo en memoria (no en el almacenamiento del navegador). Exige 12 caracteres o más y repetirla igual. Guarda con `PUT /auth/v1/user`.
4. Al guardar cierra esa sesión temporal y pide ingresar con la contraseña nueva.

**Enlaces vencidos, usados o inválidos:** se muestra «El enlace de recuperación venció o ya se usó. Pedí uno nuevo» y el formulario
para pedir otro. Si llega un token que no es de recuperación, se borra de la dirección y no se usa.

## Direcciones de retorno

| Sitio | `redirect_to` que envía la app | ¿Lo acepta Supabase? |
|---|---|---|
| Sitio principal | `https://sistemaforma.pages.dev` | Sí: coincide con la Site URL |
| Vista previa | `https://piloto-20261106.sistemaforma.pages.dev` | Sí: coincide exactamente con la Redirect URL autorizada |

- No hacen falta nuevas rutas. Una dirección que no figura en la lista hace que Supabase vuelva a la Site URL (el sitio principal).
- El sitio principal recién podrá completar la recuperación cuando se publique este código en producción. Hasta entonces,
  un enlace que llegue al sitio principal no muestra la pantalla de contraseña nueva.
- La causa del problema anterior (enlace a `localhost:3000`) era la Site URL por defecto de Supabase, ya corregida.

## Pruebas (servidor local con Supabase Auth simulado)

| Caso | Resultado |
|---|---|
| Enlace válido | Muestra «Crear contraseña nueva»; la dirección queda sin token; no se inicia otra sesión guardada |
| Contraseña corta o repetida distinta | Rechazada en el navegador, sin llamar al servidor |
| Igual a la anterior / débil (422) | Mensaje claro; se puede reintentar |
| Cambio correcto | Mensaje de éxito, vuelve al inicio de sesión, cierra la sesión temporal, campos vaciados |
| Token ya usado o inválido (401) | «Venció o ya se usó» y formulario para pedir otro |
| Enlace vencido (`expires_at` pasado) | Lo mismo, sin llamar al servidor |
| Error en el enlace (`otp_expired`, en `#` o en `?`) | Lo mismo; la dirección queda limpia |
| Token de otro tipo (alta) | Borrado de la dirección, sin uso |
| Pedir enlace: email inválido / límite (429) / servicio caído (500) | Mensajes claros; el botón vuelve a habilitarse |
| Pedir enlace correcto | Aviso neutro, `redirect_to` = origen del sitio, espera de 60 s |
| Inicio de sesión normal | Sin cambios |
| Consola y almacenamiento | Sin tokens |

## Procedimiento para un usuario

1. Buscar el email **registrado** de la cuenta en Supabase → Authentication → Users (o Admin → Usuarios). Usar solo ese correo,
   aunque difiera de otra guía. No se cambia el correo ni se crea otra cuenta.
2. Abrir el sitio, tocar **Olvidé mi contraseña**, escribir ese email y tocar **Enviar enlace**.
3. Abrir el correo más reciente (revisar Spam) y tocar el enlace. Los enlaces anteriores quedan anulados.
4. Escribir la contraseña nueva dos veces y guardar. La elige y la guarda la persona; no se anota en ningún documento.
5. Ingresar con el email y la contraseña nueva.

## Recomendaciones

- El correo integrado de Supabase tiene un límite muy bajo de envíos por hora y no está pensado para uso comercial: antes de usar el
  sistema en el negocio conviene configurar un SMTP propio (Authentication → Emails → SMTP).
- Pedir un enlace nuevo invalida el anterior. No compartir capturas del correo ni de la barra de direcciones durante la recuperación.
