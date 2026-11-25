# Sesión de prueba con Vani: sistema real en FORMA PRUEBAS

**Objetivo:** saber si Vani puede hacer las tareas de todos los días **sin capacitación**.
**Duración:** 30 a 40 minutos.
**Dónde:** https://piloto-20261106.sistemaforma.pages.dev en la computadora del mostrador (1366×768), con la cuenta de Vani. Vani inicia sesión ella misma; nadie le pide ni anota su contraseña.
**Todo lo que se registra es ficticio:** los clientes se llaman «PRUEBA E2E …».

## Antes de empezar (Julián, con su cuenta de administración, unos 10 minutos)

1. **Equipo:** Vani está activa, con rol **Ventas** (no administración) y **caja habilitada**.
2. **Artículo de prueba: usar el que YA EXISTE, no crear otro.** En FORMA PRUEBAS ya está cargado **«PRUEBA E2E Lapicera azul»** con el código **`TESTLAP001`** (creado el 20/11, categoría «Libreria»). Este instructivo decía `PRUEBA-E2E-LAP`: **ese código no se usa**, porque crearlo duplicaría el artículo.
   - En **Catálogo**, buscá `TESTLAP001`: anotá el precio y el **stock actual**. Puede no ser 10, porque ese artículo ya se usó el 20/11.
   - El precio es de prueba, no el oficial.
   - Si el stock es menor a 2, cargá una **entrada ficticia** en Inventario («Corrección», nota «PRUEBA sesión Vani»). Nunca se usa como inventario real.
   - Este artículo se desactiva al terminar la sesión.
3. Comprobar que Vani no tiene una caja abierta de otro día.
4. Tener a mano $10.000 en billetes de juguete, o simplemente decir el monto.

## Reglas para quien observa

- **No explicar** dónde están los botones. Solo leer la tarea en voz alta.
- Por cada tarea, anotar: tiempo, si **pidió ayuda** (y en qué) y si **se equivocó** (y qué pasó).
- Si aparece algo que pone en riesgo dinero o datos, anotarlo como **P0** aunque Vani lo resuelva sola.

## Tareas

| # | Tarea (se lee a Vani) | Resultado correcto (solo para quien observa) |
|---|---|---|
| 0 | Abrí tu caja con $5.000 | Caja de Vani abierta. El POS la muestra arriba como abierta |
| 1 | Vendé 2 «PRUEBA E2E Lapicera azul». Te pagan $10.000 en efectivo | Venta rápida de $1.600 y vuelto de $8.400. Termina en «Venta … cobrada y entregada». El stock baja en 2 desde el valor anotado antes de empezar (artículo `TESTLAP001`). Si el precio de prueba no es $800, el importe cambia |
| 2 | Dos archivos de 12 y 25 páginas, doble faz, B/N, 3 copias, cada una anillada. El cliente paga todo por transferencia | 111 caras y 3 espirales, todo con «✓ precio oficial». Pide marcar la acreditación. Termina en «Pedido … confirmado · No está entregado» |
| 3 | Presupuesto para «PRUEBA E2E Ana», 3804 111222: 10 planchas A4 de stickers resistentes al agua | Modo Presupuesto. Pide nombre y teléfono. Se guarda sin cobro |
| 4 | Mientras armás el de Ana, entra otro cliente: 15 fotos 10x15 con QR. Después seguí con Ana | Pausa el trabajo de Ana, cobra las fotos y retoma a Ana desde «Trabajos pausados», en modo Presupuesto |
| 5 | Antes de pagar, el cliente cambia de 15 a 20 fotos | Edita el renglón. Queda uno solo, de 20 |
| 6 | 80 invitaciones de casamiento para cotizar | Queda como «A cotizar» y pasa a Presupuesto. No deja cobrarlo |
| 7 | En Producción: marcá como terminado el trabajo de la tarea 2 y entregalo | Recién después de producido se puede entregar, y queda «entregado» |
| 8 | Cerrá tu caja | El cierre muestra lo esperado en efectivo: $5.000 + $1.600 = $6.600 (+ fotos si fueron en efectivo). Vani cuenta e informa la diferencia |

**Opcional (conexión):** desenchufar el wifi durante la tarea 1 antes de cobrar.
- **Resultado correcto:** el puesto no confirma la venta como cobrada. Avisa que no se pudo verificar o que quedó en espera, y al volver la conexión no aparece duplicada.

## Criterios de aprobación

- **Sin ayuda** en al menos 7 de las 9 tareas (0 a 8).
- **Ningún error P0:**
  - cobrar un presupuesto;
  - entregar un pedido sin producir;
  - un cobro duplicado o en otra caja;
  - ver pausados de otra persona;
  - un precio sin verificar cobrado.
- Tiempo orientativo: menos de 1 minuto en las tareas 0, 1, 3, 5 y 6, y menos de 2 minutos en las 2, 4, 7 y 8.

## Planilla de observación

| # | Tiempo | ¿Ayuda? ¿En qué? | ¿Error? ¿Cuál? | P0/P1/P2 | Comentario de Vani |
|---|---|---|---|---|---|
| 0 | | | | | |
| 1 | | | | | |
| 2 | | | | | |
| 3 | | | | | |
| 4 | | | | | |
| 5 | | | | | |
| 6 | | | | | |
| 7 | | | | | |
| 8 | | | | | |

Clasificación:
- **P0:** bloquea la operación o pone en riesgo dinero o datos.
- **P1:** se puede operar, pero conviene corregirlo pronto.
- **P2:** mejora futura.

## Al terminar (Julián, administración)

1. **Anular con motivo «PRUEBA E2E»** los pedidos de la sesión que no sean presupuestos. El stock de la lapicera vuelve solo. No se borra nada: queda el historial de prueba identificado.
2. **Desactivar «PRUEBA E2E Lapicera azul» (`TESTLAP001`)** en Catálogo.
3. Verificar que la caja de Vani quedó **cerrada**.
4. Pegar la planilla en la conversación con Claude para la lista final de errores.
