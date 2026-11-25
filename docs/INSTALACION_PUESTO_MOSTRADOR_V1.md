# Instalación y comprobación del puesto de mostrador

**SISTEMA FORMA V1.0 · 25/11/2026**

**Para:** Julián, en la computadora del negocio (Windows, Chrome).

**Cómo se usa:** cada paso dice qué hacer y qué tiene que pasar. Si algo no da el resultado indicado, anotalo en el Registro de incidencias y no sigas con ese punto. **Nada de esto se da por comprobado hasta que lo hagas en esa computadora.**

## 0. Qué dirección usar

| Momento | Dirección | Base |
|---|---|---|
| Hoy y hasta que exista FORMA PRODUCCIÓN | `https://piloto-20261106.sistemaforma.pages.dev` | FORMA PRUEBAS: **solo pruebas** |
| Operación real | La dirección de producción que se defina al crear FORMA PRODUCCIÓN | FORMA PRODUCCIÓN |

**No usar `sistemaforma.pages.dev`:** sirve una versión de octubre conectada a FORMA PRUEBAS.

## 1. Chrome y la aplicación

1. Abrí Chrome y comprobá que esté actualizado: menú ⋮ → **Ayuda** → **Información de Google Chrome**. Si pide reiniciar, reiniciá.
2. Entrá a la dirección del punto 0.
3. **Instalar como aplicación** (opcional, recomendado): ícono de instalar a la derecha de la barra de direcciones, o menú ⋮ → **Transmitir, guardar y compartir** → **Instalar página como app**. Queda un ícono en el escritorio.
4. **Resultado esperado:** abre la pantalla «SOMOS FORMA · Sistema comercial».

## 2. Inicio de sesión

1. Cada persona entra con **su** correo y contraseña. No guardes la contraseña de otra persona en Chrome.
2. Comprobá arriba el nombre y el rol. Vani: «VENDEDOR + CAJA». **No** tiene que ver la sección de Administración.
3. Probá **Olvidé mi contraseña** con una cuenta: tiene que llegar el correo. Esto está sin probar hasta hoy.

## 3. Versión correcta y actualización

1. Presioná **F12** → pestaña **Application** (Aplicación) → **Service workers**. La versión activa tiene que ser `forma-staging-v21-20261125-tk` o posterior.
2. Si figura una anterior:
   - cerrá todas las ventanas del sistema;
   - abrí de nuevo y recargá con **Ctrl + Shift + R**;
   - si sigue la vieja: F12 → Application → **Storage** → **Clear site data**, y entrá de nuevo. Se cierra la sesión; los pedidos están en el servidor.
3. **Cada vez que se publique una versión nueva:** cerrar y abrir el sistema una vez al empezar el día.

## 4. Conexión y recuperación

1. Arriba a la derecha tiene que decir **Online**.
2. **Prueba:**
   1. desconectá el wifi o el cable;
   2. el indicador cambia, y el sistema no confirma ventas como cobradas;
   3. reconectá: vuelve **Online**.
3. **Ante un corte real:** talonario numerado (manual de Vani, punto 9).

## 5. Ticketera (prueba física obligatoria)

1. **Windows:**
   - **Configuración → Dispositivos → Impresoras y escáneres**: la ticketera aparece instalada;
   - imprimí una página de prueba de Windows.
2. **SISTEMA FORMA:** al pie de la pantalla de venta, abrí «Configuración de la ticketera» (está plegada):
   - elegí el ancho: **Ticket 80 mm** o **Ticket 58 mm**;
   - tocá **Probar ticketera**.
3. **En la ventana de impresión de Chrome:**
   - **Destino:** la ticketera;
   - **Márgenes:** Ninguno o Predeterminado;
   - **Escala:** Predeterminada;
   - desmarcá **Encabezados y pies de página**.
   Chrome recuerda estos ajustes para la próxima vez.
4. **Resultado esperado:** el ticket de prueba dice «Si este texto entra completo y sin cortes, el ancho es correcto». Si se corta, cambiá el ancho y repetí.
5. **Prueba de falla:**
   1. apagá la ticketera e intentá imprimir;
   2. en la ventana de Chrome, **Cancelar**;
   3. **resultado esperado:** la pantalla del sistema sigue usable;
   4. prendela y reimprimí desde **Pedidos** → pedido → **Imprimir ticket**.
6. **Si la ventana de impresión no aparece o la pantalla queda congelada más de 10 segundos:** anotá la incidencia P0 con captura y avisá. Corrección del 25/11: el ticket ya no usa ventana emergente.

## 6. Lector de códigos (prueba física obligatoria)

1. Conectá el lector USB. Abrí el **Bloc de notas** y escaneá un código: tiene que escribir los números y saltar de línea (Enter).
2. En **Venta rápida**, con el cursor en el buscador, escaneá el código de un artículo cargado. **Resultado esperado:** se agrega o se muestra ese artículo.
3. Si escribe caracteres raros, el lector está en otro idioma de teclado: configurarlo en «US» o «Español» según su manual.

## 7. Puesto de venta completo (con datos de prueba)

Solo en la dirección de **pruebas**:
- venta rápida en efectivo;
- ticket;
- consulta en Pedidos;
- reimpresión.

En producción, la primera operación real se hace después de la comprobación del punto 8.

## 8. Antes de la primera venta real

1. La dirección es la de **FORMA PRODUCCIÓN**, no la del piloto.
2. Con F12 → **Network** (Red), al entrar se ven pedidos al servidor `https://<ref de producción>.supabase.co`, **no** a `exlrbhwrsqncxjrknpnn.supabase.co` (FORMA PRUEBAS).
3. **Pedidos** no muestra ventas «PRUEBA».
4. Caja abierta con el efectivo contado.

## 9. Contingencia

| Situación | Qué hacer |
|---|---|
| Sin internet | Talonario numerado; cargar después con «Talonario N.º …» en la nota |
| La ticketera no imprime | La venta ya está guardada; reimprimir desde Pedidos; si sigue, entregar comprobante manual |
| La pantalla se congela o queda negra | Esperar 10 s; cerrar y abrir el sistema; verificar en Pedidos qué quedó registrado antes de repetir |
| Cobro dudoso | No repetir; buscar el pedido; avisar a administración |
| Se olvidó la contraseña | «Olvidé mi contraseña»; si no llega el correo, administración ayuda (sin pedir contraseñas) |
