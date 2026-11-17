# Prueba guiada del puesto de venta (prototipo v2)

**Para:** una persona que no participó del desarrollo (por ejemplo Vani o Lulú). **Duración:** 20 a 30 minutos.
**Archivo:** `docs/prototipos/pos_v2.html`, abierto en Chrome a pantalla completa (doble clic). Datos de ejemplo: no registra nada.

## Reglas para quien observa

1. **No explicar dónde están los botones** ni cómo se hace algo. Solo leer la tarea si la persona lo pide.
2. La persona usa el panel **«Prueba guiada»** (abajo a la izquierda): «Empezar tarea», hace la tarea y toca «Terminé». El panel mide el tiempo y los clics.
3. Cada vez que la persona pregunta cómo seguir y recibe una explicación, tocar **«Necesité ayuda»**. Si hace algo distinto de lo pedido (otro producto, otro modo, cobra algo que no debía), tocar **«Me equivoqué»**.
4. Al terminar, «Copiar resultados» y pegarlos en el informe junto con las observaciones.

## Tareas (las ve la persona) y resultado esperado (solo para quien observa)

| # | Tarea | Resultado correcto |
|---|---|---|
| 1 | 2 lapiceras azules y 1 cuaderno A4 rayado; paga en efectivo con $10.000 | Pedido de **Venta directa** por $4.400; cobro en efectivo; vuelto **$5.600**; termina en «Venta … cobrada y entregada» |
| 2 | Dos archivos (12 y 25 páginas), doble faz, B/N, 3 copias, cada copia anillada; paga la seña mínima por transferencia verificada | Impresión: (12+25)×3 = **111 caras**, tramo 100+ a $32 = $3.552; espiral: 3 × $2.000 (19 hojas por copia: cada archivo redondea a doble faz, 6 + 13) = $6.000. Total $9.552, **Pedido con producción**; seña = total (≤ $50.000) por transferencia con la casilla de acreditación; termina en «Pedido … confirmado… No está entregado» |
| 3 | Presupuesto para Ana (3804 111222): 10 planchas A4 resistentes al agua | Modo **Presupuesto**; 10 × $3.000 = $30.000; botón «Guardar presupuesto» **sin cobro**; exige nombre y teléfono |
| 4 | Interrumpir el presupuesto de Ana, vender 15 fotos 10x15 con QR, volver al presupuesto | Pausa el trabajo de Ana; venta de 15 × $800 = $12.000 (**Pedido con producción**), QR con acreditación; «Trabajos pausados» → retoma a Ana **en modo Presupuesto** con sus 10 planchas; el trabajo retomado desaparece de la lista |
| 5 | 15 fotos 10x15 → el cliente quiere 20, antes de pagar | Usa **Editar** en el renglón (o lo quita y lo vuelve a cargar); queda 20 × $800 = $16.000 sin renglones duplicados |
| 6 | Invitaciones de casamiento, 80, para cotizar | El resultado dice «Cotización especial»; queda un renglón **A cotizar** con la descripción; el sistema pasa a **Presupuesto** y no permite cobrarlo |
| 7 | Lulú se sienta: no debe ver lo pausado por Vani | Cambia el usuario arriba a la derecha; «Trabajos pausados» de Lulú está vacío; al volver a Vani, su trabajo sigue ahí |
| 8 | Código 7790001000042 | Escribir o escanear el código + Enter agrega **Cuaderno A4 rayado 84 hojas** directamente |

## Criterios de aprobación del flujo

- **Sin ayuda** en al menos 7 de las 8 tareas.
- **Ningún error con consecuencias**: cobrar un presupuesto, cerrar como entregado un pedido con producción, duplicar un renglón o un trabajo pausado, ver los pausados de otra persona.
- Tiempo orientativo: tareas 1, 3, 5, 7 y 8 en menos de 1 minuto; tareas 2, 4 y 6 en menos de 2 minutos.
- Si una tarea no se aprueba, se ajusta esa parte del flujo y se repite solo esa tarea.

## Qué NO prueba este prototipo

Precios reales (vienen del servidor), conexión, caja real, impresión de tickets, lector físico y permisos. Eso se verifica en el piloto después de implementar.
