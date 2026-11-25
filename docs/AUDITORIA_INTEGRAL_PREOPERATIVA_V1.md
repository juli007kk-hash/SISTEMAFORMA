# Auditoría integral preoperativa V1.0

**Fecha:** 22/11/2026.

**Alcance:**
- **Código:** `8a0f4a6`, publicado en `piloto-20261106`.
- **Base:** FORMA PRUEBAS con las migraciones hasta `20261121120000`.
- **Pruebas locales:** en `forma_test_b`, siempre con la transacción revertida.

**Evidencia usada:**
- **Corrida completa local del 22/11 (02:16).** 15 suites con resultados cuantificados: 559 aprobadas y 1 fallida, que fue una expectativa mía mal escrita (ver M24). Además:
  - permisos por módulo: 135;
  - datos propios: 49;
  - entregas: 10 escenarios.
- **Suite nueva `supabase/tests/auditoria_preoperativa.sql`:** 34 controles. 33 aprobados y 1 con la expectativa mal escrita por mí (ver M24).
- **E2E en FORMA PRUEBAS del 22/11:** 95 de 95, todo revertido.
- **Doble clic:** probado en el navegador con el código publicado (21–22/11).
- **Lectura sin sesión de FORMA PRUEBAS:** 21/11.
- **Revisión de código** donde no hay prueba posible.

**Lo que esta auditoría no hace:**
- **No afirma que el sistema esté libre de errores.** En «Sin cobertura» figura lo que no se pudo comprobar.
- No corrige código, no publica y no escribe en FORMA PRUEBAS.

**Resultados:** ✅ comprobado · ⚠️ funciona con restricción u observación · ❌ falta · ⬜ sin cobertura.

**Gravedad:** P0 bloqueante · P1 corrección operativa · P2 mejora posterior · — sin hallazgo.

## 1. Inicio de sesión, usuarios y permisos

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Ingreso con correo y contraseña; usuarios nuevos inactivos hasta que administración los habilita | ✅ | Migración `20261113140000` aplicada; permisos por módulo (135) | — | — | — |
| Roles: administración, ventas, caja (habilitación aparte), producción, reparto, preventista | ✅ | 135 controles (114 denegados y 21 permitidos). Datos propios: 49 | — | — | — |
| Vani (ventas con caja) frente a funciones administrativas | ✅ | No anula lo cobrado, no reintegra, no revisa cierres, no ve cajas ajenas ni costos, no cambia precios (M20/23) | — | — | — |
| Costos protegidos | ✅ | La columna de costo no se puede leer con sesión de usuario; sin sesión, inventario y costos se rechazan (prueba del 21/11) | — | — | — |
| Recuperación de contraseña | ⬜ | Existe en la pantalla (Supabase Auth). No se probó el correo real | — | P1 | Probarla con una cuenta de Vani antes de la sesión |
| Equipo: habilitar caja y roles | ✅ | Función de habilitación por persona (caja: 69 pruebas) | Hay que hacerlo antes de que cada persona opere | — | Incluido en el instructivo de Vani |

## 2. Panel principal (Inicio)

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Resumen por rol: caja propia, producción, entregas | ✅ | `dashboard.js` usa los tableros de caja, producción y entregas, todos con permisos en el servidor | Sin prueba visual reciente del panel con cada rol | P2 | Revisarlo en la sesión con Vani |

## 3. Catálogo y precios

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Alta, edición, activación y desactivación sin borrar | ✅ | Catálogo: 35 pruebas | — | — | — |
| Precio oficial calculado por el servidor (tramos, paquetes, medida, adicionales) | ✅ | Motor: 30 pruebas. Puesto de venta: 40. Base limpia: 11/11 | — | — | — |
| Cambio de precio sin alterar operaciones históricas | ✅ | M20: el pedido conserva 90/cara; la cotización nueva usa 95; queda en el historial con quién lo cambió | — | — | — |
| Producto o variante desactivados no se venden | ✅ | M22: cotización y alta de pedido rechazadas; el pedido anterior se conserva | — | — | — |
| Producto sin precio | ✅ | Precio «a cotizar» o variante sin precio → solo presupuesto (POS caso 6; «no se confirma con renglones a cotizar») | — | — | — |
| Producto con clasificación pendiente | ⚠️ | M21: un producto activo sin tipo **se puede vender** | La clasificación solo la exige la carga maestra; cargado a mano por pantalla, puede quedar sin tipo | P2 | Mientras tanto, cargar productos solo con la planilla o completando el tipo en la ficha |
| Historial de precios visible | ❌ | Se registra (M20), pero no hay pantalla para consultarlo | — | P2 | Roadmap |
| Aumento masivo de precios | ❌ | No existe | — | P1 | Por ahora, con la planilla y la simulación de la carga maestra |
| Códigos de barras | ✅ | Vínculo único; el lector agrega el artículo (POS caso 8) | — | — | — |

## 4. Punto de venta (POS V2)

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Búsqueda y pedido a la vez (1366×768) | ✅ | Vista previa 20/11 y prueba guiada 18/11 | — | — | — |
| Configuradores (impresión, terminaciones, fotos, stickers) | ✅ | POS: 40 pruebas; vista previa 20/11 | — | — | — |
| Precio verificado por el servidor antes de cobrar | ✅ | «✓ precio oficial»; sin servidor no deja cobrar | — | — | — |
| Edición de un renglón sin duplicar | ✅ | 15 → 20 fotos en la vista previa (20/11) | — | — | — |
| Trabajos pausados por usuario | ✅ | Vista previa 20/11; aislamiento entre usuarios (POS caso 7) | Quedan en el equipo donde se pausaron | P2 | Informar al personal |
| Doble clic en «Confirmar cobro» | ✅ | 5 clics → 1 pedido con el código publicado (`fa837fc`) | — | — | — |
| Refresco o cierre de la pantalla | ✅ | El pedido en armado se conserva por usuario (prueba guiada 18/11) | — | — | — |
| Corte de internet | ⚠️ | Guarda el pedido en el equipo y lo reenvía sin duplicar; si la caja se cerró antes, el servidor lo rechaza | No es operación sin conexión real | — (restricción aceptada) | Talonario numerado |
| Ticket y orden de producción | ⬜ | Se imprimen con el diálogo de impresión del navegador (ancho configurable) | **No se probó con la ticketera física** | P1 | Probarla en la computadora del mostrador antes de operar |
| Lector de códigos | ⚠️ | El puesto toma lo que escribe el lector y lo manda a la búsqueda (simulado tecla por tecla) | **No se probó el lector físico** | P1 | Probarlo en el mostrador |

## 5. Carrito anterior (Venta rápida clásica)

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| «Crear pedido» con cobro | ✅ | Corrección del doble clic aplicada (`fa837fc`) | Verificado por revisión de código, sin prueba en el navegador | P2 | El POS V2 es el flujo recomendado |

## 6. Presupuestos

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Bandeja, envío, validez, recotización y archivo | ✅ | 48 pruebas | — | — | — |
| Presupuesto convertido en pedido sin perder información | ✅ | M5: renglones, configuración, nota y precio idénticos; producción recibe la configuración | — | — | — |
| Precio especial por renglón | ✅ | Paquete A: 63 pruebas | — | — | — |
| Presupuesto cobrado que sigue como presupuesto | ⚠️ | M7: un cobro sobre un presupuesto no lo confirma solo; hace falta «Confirmar» | En la bandeja el flujo hace ambas cosas; desde otros caminos depende del usuario | P2 | Instructivo |

## 7. Clientes

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Búsqueda e historial; reutiliza el cliente por teléfono | ✅ | Mostrador: «mismo teléfono con otro formato: reutiliza el cliente» | — | — | — |
| Edición de los datos del cliente | ⬜ | Se actualizan al crear el pedido; no hay pantalla de ficha propia | — | P2 | Roadmap |

## 8. Pagos

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Efectivo, transferencia, QR, débito y crédito | ✅ | Caja: 69. Tarjetas: 13 | — | — | — |
| Parciales y combinados | ✅ | Seña del 50 %; combinado de 3 medios; cobro por encima del saldo rechazado | — | — | — |
| Transferencia o QR sin acreditación | ⚠️ | M7: el servidor acepta el cobro sin dato de acreditación; la pantalla exige la casilla | Control procedimental | — (restricción aceptada) | Conciliación diaria |
| Reintentos y doble clic | ✅ | Misma clave → sin duplicar. Pantalla corregida | — | — | — |
| Anulación y reintegro | ✅ | Solo administración; reintegro no automático; stock repuesto una vez | — | — | — |

## 9. Caja

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Apertura, cobros, egresos, traspasos y cierre | ✅ | 69 pruebas | — | — | — |
| Diferencia y revisión administrativa | ✅ | Cierre con motivo, revisión con quién y cuándo, cierre forzado con motivo | — | — | — |
| Conciliación por medio | ⚠️ | Informe diario por medio ✅; el informe por empleado agrupa los medios que no son efectivo | — | P1 | Usar el informe diario por medio |
| Varios empleados al mismo tiempo | ⚠️ | Cobro intercalado ✅. Protección por bloqueo de fila y clave de reintento en el código | **Sin prueba de simultaneidad real** (dos conexiones a la vez) | P1 (cobertura) | Prueba en la sesión supervisada: dos personas cobrando a la vez |

## 10. Inventario y costos

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Ítems, movimientos con motivo y conteo inicial | ✅ | Stock: 42. Trazabilidad: 23 | — | — | — |
| Referencia, costo, nota y responsable; historial de costos | ✅ | Trazabilidad: 23 (publicada el 21/11) | — | — | — |
| Venta de reventa con stock y stock insuficiente | ✅ | POS caso 1; stock (42) | — | — | — |
| Auditoría de inventario | ✅ | Conciliación sin inconsistencias en todas las suites | — | — | — |
| Ubicaciones y conversión de unidades | ❌ | No existen | — | P2 | Roadmap |
| «Costo estimado del stock» con ítems sin costo | ⚠️ | Suma como $0 lo que no tiene costo | Cifra incompleta presentada como total | P1 | Leerla como parcial; mostrar «sin costo» más adelante |

## 11. Producción y recetas

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Tablero, estados y bloqueo por seña | ✅ | Aceptación: 54. POS | — | — | — |
| Consumo único de recetas | ✅ | Recetas: 19; reabrir o reaplicar no descuenta de nuevo | — | — | — |
| Producción con insumos insuficientes | ✅ | No deja terminar y no deja nada a medias | Frena el trabajo | — | Activar recetas solo con el insumo contado |
| **Impresiones:** precio por cara y consumo por hoja física | ✅ | M2: simple faz 37 × 90 = 3.330 y 37 hojas; doble faz 37 × 35 = 1.295 y 19 hojas | — | — | — |
| **Encuadernaciones:** una por copia | ✅ | 1 espiral por copia; 3 copias → 3 espirales; wire-o | — | — | — |
| **Fotografías** | ✅ | Tramos (15 → $12.000) y unidad «fotografía» | Mínimo del imán Polaroid: aviso sin exigencia (decisión pendiente) | P2 | Decisión comercial |
| **Stickers** | ✅ | Adicional resistente al agua (10 planchas = $30.000) | — | — | — |
| **Ploteos** | ⚠️ | Productos de precio fijo en el catálogo | Sin configurador de medidas ni cobro por metro; precio fijo o «a cotizar» | P2 | Roadmap (cotizador) |
| **Librería** | ✅ | Artículos con stock y código de barras | El catálogo real todavía no tiene artículos con stock verificado | — | Carga maestra con conteo |
| **Sublimación** | ⚠️ | No hay categoría ni productos específicos; se resuelve como «personalizado» con variantes o «a cotizar» | — | P2 | Definir en la planilla maestra |

## 12. Pedidos

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Productos y servicios combinados | ✅ | POS «M»: la reventa se descuenta y el servicio va a producción | — | — | — |
| Saldo pendiente | ✅ | M12: total con envío, seña 31.000 y saldo 31.000 | — | — | — |
| Cambios de estado | ✅ | No se entrega antes de producir, ni con saldo; un pedido entregado no se anula | — | — | — |
| Trazabilidad e incidencias | ✅ | M25: alta, producción y reparto, cada evento con su responsable. Diferencias de caja e incidencias de reparto registradas | Sin registro general de incidencias, solo por módulo | P2 | Roadmap |

## 13. Entregas y delivery

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Retiro en el local | ✅ | M13: terminado y pagado, Vani lo entrega desde Pedidos | — | — | — |
| Envío a domicilio con tarifa del catálogo | ✅ | M12/15: $2.000 incluido en el total | — | — | — |
| Tarifas cargadas | ✅ | En el catálogo de FORMA PRUEBAS: hasta 2 km $1.500 · +2 a 3 km $2.000 · +3 a 4 km $3.500 · +4 km $4.000 | Coinciden con las tarifas históricas informadas. **Su vigencia es decisión comercial** | — | Confirmarlas en la planilla maestra |
| Tarifa manual | ⚠️ | M15: una tarifa que no está en el catálogo se rechaza | No hay tarifa libre por pedido | P1 | Procedimiento controlado: administración agrega la tarifa como variante de «Envíos» (queda en el historial de precios) antes de la venta |
| Dirección | ✅ | Dato del cliente; el tablero la toma; obligatoria para salir | — | — | — |
| Asignación, reparto, incidencia y confirmación con receptor | ✅ | M15/13: estados y bloqueos; la entrega confirmada no se modifica | — | — | — |
| Entrega bloqueada por deuda | ✅ | M14: por el tablero y por cambio directo de estado | — | — | — |
| Cancelación del envío | ❌ | No hay estado «envío cancelado» ni forma de pasar a retiro | Hay que anular el pedido (administración) o dejarlo en incidencia | P1 | Procedimiento: incidencia con nota; si el cliente retira, administración anula y se rehace como retiro |
| Envío en los informes | ⚠️ | Se cuentan las entregas del día (M24); el importe de envío no se separa en el informe | — | P2 | Roadmap |
| Cálculo automático por distancia | ❌ | No existe (sin mapas) | — | P2 | Roadmap |

## 14. Informes

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Informe del día conciliado | ✅ | M24: cobrado = suma de pagos y por medio; ventas = pedidos sin presupuestos impagos (5 pedidos, $72.625); entregas: 1 | Mi expectativa inicial contaba también los presupuestos impagos; la regla documentada los excluye y los números coinciden | — | — |
| Informe de cajas por turno y empleado | ✅ | Caja: 69. Tarjetas: 13 | Medios que no son efectivo agrupados | P1 | Ver caja |
| Rentabilidad y valuación de stock | ❌ | No existen | — | P2 | Roadmap |

## 15. Administración

| Función | Resultado | Evidencia | Error o hallazgo | Gravedad | Acción |
|---|---|---|---|---|---|
| Catálogo, inventario, recetas, informes, códigos y equipo | ✅ | Suites correspondientes | — | — | — |
| Carga maestra | ✅ (local) | Simulación, verificación y reintento sin cambios | Sin datos reales todavía | — | Revisión comercial de la planilla |

## 16. Entornos (riesgos fuera del código)

| Hallazgo | Evidencia | Gravedad | Acción |
|---|---|---|---|
| `sistemaforma.pages.dev` (sitio principal) sirve una versión de **octubre** conectada a **FORMA PRUEBAS** | GET del 21/11: caché v4 | P1 | El personal usa **solo** la dirección del piloto. Decidir qué hacer con el sitio principal al crear FORMA PRODUCCIÓN |
| 14 migraciones aplicadas por script y no registradas en el historial de Supabase | Registros de aplicación | P1 | No usar la línea de comandos de Supabase contra FORMA PRUEBAS; registrar o documentar |
| Scripts de operación fuera del repositorio | `C:\FORMA\operacion` | P1 | Versionarlos, sin credenciales |
| Preventistas: la versión publicada es la anterior (rendiciones V1.1 excluida) | Clon vs. copia de trabajo | — | Fuera del alcance de esta etapa |

## Experiencia del personal (perfil Vani)

- **Pantallas:**
  - el puesto muestra búsqueda y pedido juntos y botones con verbos claros («Cobrar», «Guardar presupuesto», «Pausar y atender a otro cliente»);
  - avisa en palabras simples por qué no deja seguir («Falta verificar los precios», «Tu caja está cerrada», «No está entregado»).
- **Pasos:**
  - venta directa: buscar, agregar, «Cobrar», medio, «Confirmar cobro» (4 o 5 pasos);
  - impresión con anillado: un configurador con todo en una sola pantalla.
- **Prevención de errores:** precio oficial obligatorio, presupuesto no cobrable, entrega bloqueada, doble clic bloqueado y casilla de acreditación.
- **Lo que necesita a administración:** anular algo cobrado, reintegros, revisión de cierres, precios y catálogo, inventario y recetas, y habilitar caja.
- **Sin comprobar:** ticketera y lector físicos, la computadora real del mostrador y el uso sin capacitación. Esto lo mide la sesión supervisada (`docs/PRUEBA_VANI_V1.md`).
- **Discrepancia `TESTLAP001` / `PRUEBA-E2E-LAP`: resuelta en el documento.** El instructivo ahora indica usar el artículo existente `TESTLAP001`, anotar su stock real y no crear otro.

## Cobertura de los 25 casos indispensables

| # | Caso | Resultado | Evidencia |
|---|---|---|---|
| 1 | Venta de reventa con stock | ✅ | POS caso 1, stock (42) |
| 2 | Impresión simple y doble faz; precio por cara y consumo por hoja | ✅ | M2 |
| 3 | Copias con encuadernación por copia | ✅ | Recetas (19), POS caso 2 |
| 4 | Productos y servicios combinados | ✅ | POS «M» |
| 5 | Presupuesto convertido en pedido | ✅ | M5 |
| 6 | Pagos parciales y combinados | ✅ | Caja, tarjetas, POS |
| 7 | Transferencia o QR sin acreditación | ⚠️ | M7: control procedimental (restricción aceptada) |
| 8 | Doble clic y reintentos | ✅ | Navegador (código publicado) + reintentos en servidor |
| 9 | Dos empleados al mismo tiempo | ⚠️ | Intercalado ✅; simultaneidad real ⬜ |
| 10 | Anulación con devolución y stock | ✅ | Paquete A, stock, POS «M» |
| 11 | Producción con insumos insuficientes | ✅ | Recetas |
| 12 | Pedido con saldo pendiente | ✅ | M12 |
| 13 | Entrega de pedido terminado | ✅ | M13 (retiro y reparto) |
| 14 | Entrega bloqueada por deuda | ✅ | M14 |
| 15 | Delivery con tarifa manual aprobada | ⚠️ | Solo tarifas del catálogo (M15); procedimiento controlado |
| 16 | Apertura, traspaso y cierre de caja | ✅ | Caja (69) |
| 17 | Diferencia de caja y revisión | ✅ | Caja (69) |
| 18 | Corte de internet | ⚠️ | Cola local y rechazo por caja cerrada; contingencia manual |
| 19 | Refresco o cierre de pantalla | ✅ | Prueba guiada 18/11 |
| 20 | Cambio de precio sin alterar lo histórico | ✅ | M20 |
| 21 | Sin precio o clasificación pendiente | ✅ / ⚠️ | Sin precio → presupuesto; sin clasificación → vendible (P2) |
| 22 | Desactivado o discontinuado | ✅ | M22 |
| 23 | Permisos de Vani | ✅ | 135 + M20/23 |
| 24 | Informes conciliados | ✅ | M24 |
| 25 | Incidencias y trazabilidad | ✅ | M25 |

## Sin cobertura (no se afirma nada sobre esto)

- Simultaneidad real: dos personas cobrando el mismo pedido en el mismo instante.
- Ticketera, lector de códigos y computadora del mostrador reales.
- Recuperación de contraseña por correo.
- Uso del piloto desde celulares del personal, con su red.
- Rendimiento con volumen real de pedidos (meses de datos).
- Comportamiento de la caché de la aplicación al publicar versiones nuevas en los equipos ya instalados.
- Página pública `cliente.html` (lee el catálogo sin sesión): no se auditó para la web.
- Módulo de preventistas en la versión publicada.
- FORMA PEDIDOS (no se inspecciona).

## Decisión

### APTO PARA PRUEBA SUPERVISADA DEL PERSONAL

En las áreas comprobadas **no se encontraron bloqueantes P0** que pongan en riesgo dinero, datos o inventario sin una alternativa segura. La prueba supervisada con Vani corre sobre FORMA PRUEBAS bajo las restricciones aceptadas, más estas:
- usar solo `piloto-20261106.sistemaforma.pages.dev`;
- envíos solo con tarifas del catálogo;
- cancelar un envío solo con administración;
- probar la ticketera y el lector antes de empezar.

**No equivale a aptitud para operación real con dinero:** eso sigue el checklist de lanzamiento V1.0 (FORMA PRODUCCIÓN, catálogo aprobado, respaldos).
