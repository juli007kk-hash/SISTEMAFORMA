# SISTEMA FORMA — Presupuestos de WhatsApp (bandeja de presupuestos)

Estado: **desarrollo local, probado en base local y con servidor simulado. No aplicado en FORMA PRUEBAS ni publicado.**
Migración `supabase/migrations/20261114120000_forma_quotes_inbox.sql` · pantalla `quotes.js` (menú «Presupuestos», admin y ventas).

## Regla

Una consulta de WhatsApp no es un pedido. Vani guarda un **presupuesto** (Nueva venta → Presupuesto) solo si cotiza.
Un presupuesto **no es venta**, **no toca la caja**, **no consume insumos** y **no entra a producción**. Pasa a producción
recién cuando se registra el **cobro verificado** del anticipo exigido (regla vigente: 100 % hasta $50.000, 50 % arriba).

## Modelo (sin estados SQL nuevos)

Se reutilizan los estados existentes y se agregan cinco fechas en `orders` (solo escribibles por la función segura):

| Etiqueta | Cómo se reconoce |
|---|---|
| Consulta no registrada | No existe en el sistema (solo en WhatsApp) |
| Presupuesto en preparación | `presupuesto`, sin `quote_sent_at` |
| Presupuesto enviado | `presupuesto`, con `quote_sent_at` |
| Esperando confirmación | `esperando_confirmacion`, sin aceptación |
| Confirmado pendiente de pago | con `quote_accepted_at`, anticipo incompleto |
| Habilitado para producción | `confirmado` (exige el anticipo, como hoy) |
| En producción · Listo · Entregado · Cancelado | Estados actuales, sin cambios |
| Vencido | sin aceptación y pasada la validez (visual; no cancela nada) |
| Archivado | `quote_archived_at` (no se borra; se reactiva) |

La conversión a pedido ocurre **sobre la misma fila**: no se crean pedidos, clientes ni pagos nuevos.

## Bandeja

Pendientes y Archivados · filtros por etiqueta · búsqueda por nombre o teléfono · fecha, cliente, importe, estado y vencimiento.
Acciones: Abrir · Copiar mensaje · WhatsApp · Marcar enviado · Cliente aceptó · Registrar cobro (pide confirmar que el pago
está acreditado) · Habilitar para producción · Recotizar (precios oficiales vigentes) · Archivar · Reactivar.

**Validez:** 48 h sugeridas, configurable por administración en la bandeja (1 a 720 h). No es política definitiva.
Nunca se borra ni se cancela automáticamente nada.

## Seguridad

- La aceptación del cliente no habilita producción; tampoco el aviso de «ya transferí»: solo el cobro registrado.
- No hay acreditaciones automáticas. El cobro lo registra admin o ventas, con la misma función idempotente de siempre.
- Archivado: no recibe cobros ni cambia de estado hasta reactivarlo. Con cobros registrados no se archiva ni se recotiza.
- Vencido sin cobro: hay que recotizar antes de registrar la aceptación. Con cobro tardío verificado, se respeta el precio.
- Producción y reparto no ven la bandeja. Cada acción queda en el historial del pedido.
- Informes: «Venta total» excluye presupuestos sin cobro; se muestran aparte como «Presupuestos sin cobro».

## Pruebas (`supabase/tests/quotes_inbox.sql`)

Presupuesto nunca pagado · enviado con pago tardío · confirma y no paga · archivado · reactivado · vencido que se recotiza ·
conversión sin duplicados · pago acreditado que habilita producción · 25 consultas simultáneas con búsqueda · permisos.
Regresión con la migración nueva: aceptación F1–F14, permisos por módulo, datos propios, entregas y preventistas.
Se ejecutan con `C:\FORMA\operacion\16_pruebas_presupuestos.ps1` (base local, todo revertido).

## Para publicarlo (requiere autorización)

1. Respaldo y restauración de prueba (script 14).
2. Aplicar `20261114120000` en FORMA PRUEBAS **antes** de publicar el código: el escritorio nuevo lee `quote_archived_at`.
3. Publicar en la vista previa del piloto y revisar con PRUEBA E2E Ventas.

## Fuera de alcance

El bloque de venta rápida, códigos de barras, clientes recurrentes y ticketera no se recibió en esta sesión; este circuito
usa la Nueva venta actual. Hoy cada presupuesto crea un cliente nuevo (reutilizar clientes es parte de ese bloque).
