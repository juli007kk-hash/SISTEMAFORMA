# SISTEMA FORMA — Criterios de aceptación
Estado: pendientes de ejecutar. Este documento no certifica pruebas aprobadas.

1. Pedido y anticipo: alta atómica de cliente, pedido, renglones y pago.
2. Reconexión: reintento con identificador único no duplica ventas.
3. Concurrencia: dos cobros no pueden superar el saldo.
4. Reintento de cobro: misma clave y datos devuelven el mismo resultado.
5. Reutilización incorrecta de clave: rechazo.
6. Pedido cancelado: no admite cobro.
7. Vendedor: no puede modificar directamente importes financieros.
8. Vendedor: puede cobrar mediante función autorizada.
9. Usuario inactivo: acceso denegado.
10. Producción: bloqueo por pago mínimo según política comercial.
11. Cotización: importes validados en servidor.
12. Preventista: borradores offline y sincronización sin duplicados.
13. Delivery: registro de asignación y entrega.
14. Caja: cierre de turno y conciliación.
15. Archivos de clientes: permisos privados.
16. Respaldo: restauración probada.
17. Interfaz: móvil y escritorio accesibles.
18. Sesión vencida: reautenticación segura.
19. Código: ninguna credencial privada en frontend.
20. Despliegue: staging validado antes de producción.

Salida de fase: aprobar y documentar pruebas críticas de cobros, pedidos, permisos y respaldo antes de habilitar ventas reales.
