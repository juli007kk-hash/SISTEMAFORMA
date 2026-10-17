FORMA PEDIDOS V2.2

NOVEDADES
- Roles ADMIN / VENDEDOR
- Panel ADMIN con edición de precios
- Creación, cambio de rol y eliminación de usuarios mediante función segura de Netlify
- Detalle de pedido
- Cambio de estados
- Registro de pagos / anticipos
- WhatsApp desde el pedido
- Comprobante imprimible / guardar como PDF
- Filtros de pedidos
- Cola offline de pedidos y sincronización
- PWA y caché estática

INSTALACIÓN
1. Ejecutar FORMA_PEDIDOS_ROLES_ADMIN_V2_2.sql en Supabase.
2. En Supabase Settings > API Keys, copiar una SECRET KEY sb_secret_... (no compartirla).
3. En Netlify > Variables ambientales, crear SUPABASE_SECRET_KEY con esa clave y marcarla como secreta.
4. Desplegar este ZIP en el mismo proyecto Netlify.
5. Iniciar sesión con juli007kk@gmail.com. Ese usuario queda como ADMIN por el SQL.


V2.2.1 CORREGIDA:
- Corrige el uso de sb_secret_ de Supabase en la función Admin Users.
- La secret key se envía por el header apikey, no como Bearer JWT.
- El panel Usuarios ahora muestra el error real si falla, en vez de asumir que falta la variable.

V2.2.2 FIX USUARIOS
- Corrige la creación/eliminación de usuarios con las nuevas Supabase Secret Keys.
- Mantiene la Secret Key únicamente en la Netlify Function.
- Agrega diagnóstico específico si falla Auth Admin.
