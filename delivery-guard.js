// Defensa de interfaz adicional. La base de datos es la autoridad final.
(function () {
  const originalUpdate = window.updateOrderStatus;
  if (typeof originalUpdate !== 'function') return;
  window.updateOrderStatus = function (id, status, order) {
    if (status === 'entregado' && order &&
        (Number(order.balance_due || 0) > 0.001 ||
         Number(order.paid_amount || 0) + 0.001 < Number(order.total || 0))) {
      const message = document.getElementById('detailMsg');
      if (message) {
        message.textContent = '';
        const notice = document.createElement('div');
        notice.className = 'err';
        notice.textContent = 'No se puede entregar: falta cancelar el saldo pendiente. Registrá el pago completo primero.';
        message.appendChild(notice);
      }
      return Promise.resolve();
    }
    if (order?.delivery_type === 'delivery' && ['enviado', 'entregado'].includes(status)) {
      const message = document.getElementById('detailMsg');
      if (message) {
        message.textContent = '';
        const notice = document.createElement('div');
        notice.className = 'err';
        notice.textContent = 'Este pedido tiene delivery. Abrí «Entregas» para registrar la salida a reparto y confirmar quién recibió.';
        message.appendChild(notice);
      }
      return Promise.resolve();
    }
    return originalUpdate(id, status, order);
  };
})();
