# SISTEMA FORMA V1.0 — Mapa de navegación y recorridos (UX0)

Diseño previo a la implementación (UX1). No cambia reglas comerciales: reutiliza el motor de precios, la bandeja de presupuestos, la caja y las funciones del servidor tal como están.
Problemas de partida: las observaciones de la primera prueba con Vani (directiva del 17/11).

## 1. Principios aplicados

- **Una acción principal por pantalla**: botón amarillo único. El resto son secundarios (blancos) o están dentro de «Más».
- **Verbos de negocio**, no de sistema: «Guardar presupuesto», «Cobrar y confirmar», «Entregar». Nunca «Crear pedido» genérico.
- **Siempre visible**: qué estado tiene el trabajo, qué falta y qué hacer después (una línea).
- **Formularios progresivos**: primero lo imprescindible (cliente, teléfono); lo demás bajo «Más datos».
- **Teclado**: Enter confirma la acción principal, Esc cierra, foco inicial en el primer campo útil, escáner siempre activo en Venta rápida.
- **Configuración técnica separada**: la ticketera, los códigos y los ajustes van a «Configuración», no a las pantallas de venta.

## 2. Mapa por rol

### Vendedora (Vani) — Inicio

```
INICIO (Hola Vani · Mi caja: abierta / cerrada)
├─ [Nuevo presupuesto]        → Presupuesto (WhatsApp)
├─ [Venta rápida]             → Mostrador (escáner / código)
├─ Trabajos pendientes (n)    → lista por estado con «siguiente acción»
├─ Entregar pedido            → buscar por cliente o n.º → Entregar
├─ Continuar trabajo (n)      → borradores de este equipo + presupuestos abiertos (servidor)
└─ Mi caja                    → abrir / cobros / movimientos / traspasos / cerrar
Menú: Inicio · Presupuestos · Pedidos · Producción · Entregas · Caja
```

### Administración (Julián, Lulú) — Escritorio

```
ESCRITORIO
├─ Resumen del día: ventas, cobrado por medio, saldos de clientes, presupuestos sin cobro
├─ Cajas: abiertas, cierres a revisar (n), traspasos pendientes, reintegros pendientes
├─ Autorizaciones: anulaciones con cobro, reintegros, excepciones de anticipo (P1)
├─ Catálogo y precios (C1) · Inventario y compras · Obligaciones (F1)
└─ Producción e informes
Configuración (aparte): usuarios y permisos, ticketera, códigos de barras, validez de presupuestos
```

### Repartidor — Mis entregas (móvil)

```
MIS ENTREGAS (hoy) → tarjeta: cliente, dirección (abre mapa), teléfono (llamar / WhatsApp)
   [Iniciar entrega] → [Confirmar entrega: quién recibió]  ·  [Reportar problema: motivo]
```
Saldo pendiente visible en rojo: «No entregar: saldo $X». La base ya lo bloquea.

### Preventista — móvil

```
Catálogo · Mis clientes · Mis presupuestos · Mis pedidos · Estado de sincronización (n pendientes / último envío)
```

## 3. Recorridos principales (objetivo de clics)

| # | Recorrido | Hoy | Objetivo | Cambios |
|---|---|---|---|---|
| R1 | Presupuesto de WhatsApp | Nueva venta → categorías → producto → carrito → estado «Presupuesto» → «Crear pedido» → ir a Presupuestos (≈10) | **Nuevo presupuesto → producto(s) → cliente → Guardar presupuesto → Copiar mensaje (≤6)** | Modo «Presupuesto» fijo (sin selector de estado ni campo de pago); botón «Guardar presupuesto»; al guardar ofrece «Copiar mensaje» y «WhatsApp» |
| R2 | Venta rápida de librería | Código + Enter → carrito → nombre del cliente obligatorio → pagado → medio → Crear (≈8) | **Escanear → Cobrar (medio, importe sugerido = total) → Listo (≤4)** | Cliente opcional («Consumidor final»); «Cobrar y entregar» si todo es reventa; ticket con un clic |
| R3 | Interrumpir y retomar | Guardar borrador → buscar «Borradores» | **«Pausar» (1) → Inicio muestra «Continuar trabajo (1)» (1)** | Etiqueta clara: «Guardado en este equipo» vs «Presupuesto guardado» |
| R4 | Cobrar un presupuesto aceptado | Presupuestos → tarjeta → importe → medio → Registrar → Habilitar (≈6) | **Tarjeta → «Cobrar seña» (importe sugerido = anticipo) → confirmar (≤3)** | Si el anticipo se completa, ofrece «Enviar a producción» en el mismo mensaje |
| R5 | Entregar | Pedidos → filtro → pedido → Estado → Guardar | **Inicio → Entregar pedido → buscar → [Entregar] (≤4)** | Si hay saldo: «No se puede entregar: saldo $X · [Cobrar saldo]» |
| R6 | Abrir y cerrar caja | Caja (pantalla única) | **Inicio: «Abrí tu caja» (1 + importe) · Cerrar: contar → motivo solo si hay diferencia (≤3)** | Ya implementado en `cash.js` (Paquete B) |

## 4. Correcciones A–G (directiva) → cambios de pantalla

| | Corrección | Implementación prevista (UX1) |
|---|---|---|
| A | Nuevo presupuesto desde Inicio y Presupuestos | Botón principal en ambas pantallas; abre Nueva venta en modo presupuesto |
| B | Presupuesto separado de Venta rápida | Mismo carrito y motor; dos modos con su propio botón final y campos (`app.js` checkout, `operacion.js`) |
| C | Formularios simples | Presupuesto: cliente, teléfono, notas. Venta: medio e importe. Resto en «Más datos» (ya existe el plegado) |
| D | Trabajos interrumpidos | «Continuar trabajo» en Inicio con borradores locales y presupuestos abiertos del servidor, rotulados distinto |
| E | Categorías progresivas | Inicio de Nueva venta: buscador + «Más usados»; categorías bajo «Ver catálogo» |
| F | Estado, siguiente acción y bloqueo | Componente único «estado + siguiente paso» en Pedidos, Presupuestos, Producción y Entregas |
| G | Mensajes | Textos fijos: «Falta verificar el pago», «Presupuesto guardado», «Trabajo listo para producir», «Pedido pendiente de pago», «No se puede entregar: saldo pendiente», «Tu caja está cerrada» |
| — | Ticketera fuera del flujo | «Probar ticketera» y ancho de ticket pasan a Configuración |

## 5. Estados y siguiente acción (texto único en toda la app)

| Estado | Se muestra | Siguiente acción |
|---|---|---|
| presupuesto con línea a cotizar | Falta cotizar | Cotizar líneas |
| presupuesto | Presupuesto guardado | Enviar por WhatsApp |
| enviado / esperando | Esperando respuesta del cliente | Registrar aceptación |
| aceptado sin anticipo | Pedido pendiente de pago | Cobrar seña ($ anticipo) |
| confirmado | Trabajo listo para producir | (Producción) Empezar |
| en producción | En producción | (Producción) Terminar |
| listo con saldo | Listo · saldo pendiente $X | Cobrar saldo |
| listo sin saldo | Listo para entregar | Entregar |
| entregado / anulado | Cerrado | — |

## 6. Medición de usabilidad (criterio de aceptación de RC)

Prueba con Vani (sin ayuda) y con Lulú, en el piloto, con datos PRUEBA E2E:

- Tareas: R1 a R6, cobro combinado y anulación de un presupuesto.
- Se mide por tarea: clics, tiempo, errores y pedidos de ayuda. Ayuda = una explicación verbal.
- **Aprobado**: cada tarea sin ayuda, dentro del objetivo de clics + 2, sin errores que dejen datos mal cargados.
- Las tareas que no se aprueben se corrigen y se repite solo esa tarea.

## 7. Qué no cambia

Reglas de precios, anticipos, recargo, stock, reventa, producción sin importes, bloqueo de entrega con saldo, permisos, idempotencia y caja. UX1 solo reorganiza presentación y flujo sobre las mismas funciones.
