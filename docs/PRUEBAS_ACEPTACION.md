# SISTEMA FORMA — Pruebas de aceptación del sistema interno (13/11/2026)

Automatizado: `supabase/tests/acceptance_circuit.sql` (base local, datos ficticios, transacción revertida) y
`C:\FORMA\operacion\13_pruebas_finales.ps1` (todas las suites + construcción de producción desde cero + circuito sobre esa base).
**Una prueba local o simulada no equivale a la prueba real contra Supabase:** la última columna indica qué falta validar en la vista previa.

| Caso | Qué se comprueba automáticamente | Validación manual real necesaria |
|---|---|---|
| F1 Admin administra usuarios | Cambio de nombre (Julián), una vendedora no administra, el admin no se quita su rol, Lulú habilita caja a Vani | Crear cuentas reales desde Admin → Usuarios (función Edge desplegada) |
| F2 Presupuesto y pedido | Precio oficial del servidor, presupuesto, precio alterado rechazado | Configuradores reales del catálogo en pantalla |
| F3 Anticipo | Efectivo y transferencia, saldo correcto | Cobro desde la pantalla |
| F4 Saldo | Saldo exacto, sobrepago rechazado | — |
| F5 Caja recibe el efectivo | El cobro entra al turno abierto; egreso con motivo | Abrir caja con la cuenta de Vani |
| F6 Bloqueos de producción | Confirmar sin anticipo y saltar a producción: rechazados | — |
| F7 Producción completa | Tablero sin importes; pedido pasa a listo | Tablero en pantalla (admin) |
| F8 Delivery | Asignación, otro repartidor no la ve, no reasigna, en camino, entregado con receptor | **Sí**: cuenta real de Delivery en celular |
| F9 Saldo y cierre | Entrega bloqueada con saldo; cierre esperado 57.500, diferencia 0 | Arqueo real en pantalla |
| F10 Resultados admin | Informe: cobrado, ventas brutas y saldo exactos | Informe en pantalla |
| F11 Sin permiso | Delivery no cobra ni ve caja; producción no lee pedidos; Vani sin informes ni costos; preventista solo lo suyo | Opcional con cuentas reales |
| F12 Sin duplicados | Reintento de cobro: un pago y un movimiento; ningún movimiento duplicado | Doble clic real |
| F13 Conexión y sincronización | Reenvío del mismo pedido no duplica; misma clave con otro contenido rechazada | **Sí**: cortar internet en un dispositivo real y reconectar |
| F14 Cuentas desactivadas | Desactivada: no crea, no cobra, no abre caja, no lee | Desactivar una cuenta temporal real |
| D Preventistas | Su efectivo no entra a la caja del local; la caja lo informa aparte | Fase 2 |
| G Registro público | Cuenta nueva de Auth nace desactivada; con alta administrativa funciona | — |

Interfaz V2 (simulada en el navegador con datos ficticios): escritorio por rol, menú lateral en computadora, barra inferior en
celular, producción y reparto sin importes, nombres escapados, detalle de pedido desde el escritorio. **Requiere revisión visual.**
