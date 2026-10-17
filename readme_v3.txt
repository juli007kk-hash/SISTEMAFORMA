SOMOS FORMA V3.0.1 - BASE

Primer sprint sobre el prototipo funcional V2.2.2.

Cambios incluidos:
- Marca SOMOS FORMA.
- Rediseño visual: fucsia/blanco/amarillo, menos bloques negros.
- 29 imágenes reales del catálogo integradas como base visual.
- Regla de pago para producción: hasta $50.000 requiere 100%; más de $50.000 habilita con 50%.
- Indicador HABILITADO/BLOQUEADO POR PAGO.
- Bloqueo visual y SQL contra auto-degradación del Admin.
- Rechazo de sobrepagos.
- Pedido URGENTE con aviso de disponibilidad; por ahora se registra en observaciones.
- WhatsApp normaliza números argentinos locales al formato 549...
- Corrección crítica offline: errores de servidor ya no se guardan falsamente como pedidos offline.

Aún NO incluido en este build:
- Portal cliente público sin login.
- Subida de archivos.
- Rol Representante FORMA y comisiones.
- Producción/Delivery separados.
- Caja/stock.
- Mercado Pago real.

Antes de publicar: ejecutar SOMOS_FORMA_V3_0_1_BLINDAJE.sql en Supabase.
