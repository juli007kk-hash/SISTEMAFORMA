// SOMOS FORMA - Reparto y entregas. Datos accesibles solo mediante RPC autorizadas.
(function(){
'use strict';
const $d=id=>document.getElementById(id);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const states={pending:'Pendiente',assigned:'Asignado',in_transit:'En reparto',delivered:'Entregado',failed:'Incidencia'};
const fmtDate=s=>s?new Date(s).toLocaleString('es-AR'):'Sin programar';
const localDate=s=>s?new Date(s).toLocaleString('sv-SE').slice(0,16).replace(' ','T'):'';
const money=n=>'$'+Number(n||0).toLocaleString('es-AR');
let board=null,filter='active',busy=false;
async function rpc(name,data){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(data||{})});}
function notify(msg,error){const e=$d('deliveryMessage');if(e)e.innerHTML='<div class="'+(error?'err':'okmsg')+'">'+esc(msg)+'</div>'}
function render(){
 const root=$d('deliverySection');if(!root)return;
 const jobs=board?.jobs||[],staff=board?.staff||[],role=board?.role||'',counts=board?.counts||{},manager=['admin','seller'].includes(role);
 const visible=jobs.filter(j=>filter==='all'||(filter==='active'?j.status!=='delivered':j.status===filter));
 root.innerHTML='<div class="row"><h2>Entregas y delivery</h2><button class="btn w" id="deliveryRefresh">Actualizar</button></div><div id="deliveryMessage"></div>'+
 '<div class="notice">Para repartir: asigná un responsable, guardá la entrega y luego marcá «En reparto». Para finalizar, registrá quién recibió y verificá que el saldo esté cancelado. Los retiros en el local se gestionan desde Pedidos.</div>'+
 '<div class="kpiGrid">'+[['Pendientes',counts.pending],['Asignadas',counts.assigned],['En reparto',counts.in_transit],['Incidencias',counts.failed],['Entregadas',counts.delivered]].map(([t,n])=>'<div class="kpi"><div class="muted">'+t+'</div><b>'+Number(n||0)+'</b></div>').join('')+'</div>'+
 '<div class="tabs">'+[['active','Activas'],['pending','Pendientes'],['assigned','Asignadas'],['in_transit','En reparto'],['failed','Incidencias'],['delivered','Entregadas'],['all','Todas']].map(([k,t])=>'<button class="tab '+(filter===k?'on':'')+'" data-del-filter="'+k+'">'+t+'</button>').join('')+'</div>'+
 (visible.length?visible.map(j=>{
 const stateOptions=Object.entries(states).map(([k,t])=>{
 const allowed=k!=='delivered'||['in_transit','delivered'].includes(j.status);
 const canDispatch=k!=='in_transit'||['assigned','in_transit','failed'].includes(j.status);
 return '<option value="'+k+'" '+(j.status===k?'selected':'')+' '+(!allowed||!canDispatch?'disabled':'')+'>'+t+'</option>';
 }).join('');
 const assigneeOptions='<option value="">Sin asignar</option>'+staff.map(p=>'<option value="'+esc(p.id)+'" '+(p.id===j.assigned_to?'selected':'')+'>'+esc(p.name)+'</option>').join('');
 const locked=j.status==='delivered';
 const address=esc(j.address||'Sin dirección cargada');
 return '<div class="box" data-del-job="'+esc(j.id)+'"><div class="row" style="align-items:flex-start;flex-wrap:wrap"><div><b>Pedido #'+esc(j.order_number)+' · '+esc(j.customer_name||'Cliente')+'</b><div class="muted">'+address+' · '+esc(j.customer_phone||'Sin teléfono')+'</div><div class="muted">Entrega '+money(j.delivery_fee)+' · Pedido '+money(j.total)+' · Saldo '+money(j.balance_due)+'</div></div><span class="orderStatus">'+esc(states[j.status]||j.status)+'</span></div>'+
 (j.urgent?'<div class="notice">Pedido urgente.</div>':'')+
 (j.balance_due>0?'<div class="notice">Saldo pendiente: '+money(j.balance_due)+'. No se puede confirmar la entrega hasta registrar el pago.</div>':'')+
 '<div class="two"><div class="field"><label>Estado</label><select data-del-status '+(locked?'disabled':'')+'>'+stateOptions+'</select></div><div class="field"><label>Repartidor</label>'+(manager?'<select data-del-assignee '+(locked?'disabled':'')+'>'+assigneeOptions+'</select>':'<input disabled value="'+esc(j.driver_name||'Sin asignar')+'">')+'</div></div>'+
 '<div class="two"><div class="field"><label>Fecha programada</label><input data-del-date type="datetime-local" value="'+esc(localDate(j.scheduled_at))+'" '+(!manager||locked?'disabled':'')+'></div><div class="field"><label>Zona / barrio</label><input data-del-zone value="'+esc(j.zone||'')+'" maxlength="100" '+(!manager||locked?'disabled':'')+' placeholder="Zona de reparto"></div></div>'+
 '<div class="field"><label>Dirección de entrega</label><input data-del-address value="'+esc(j.address||'')+'" maxlength="500" '+(!manager||locked?'disabled':'')+'></div>'+
 '<div class="two"><div class="field"><label>Quién recibió</label><input data-del-recipient value="'+esc(j.recipient_name||'')+'" maxlength="200" '+(locked?'disabled':'')+' placeholder="Nombre del receptor"></div><div class="field"><label>Observaciones / incidencia</label><input data-del-note value="'+esc(j.notes||'')+'" maxlength="1000" '+(locked?'disabled':'')+' placeholder="Indicaciones de entrega"></div></div>'+
 '<div class="row" style="flex-wrap:wrap"><div class="muted">'+(j.delivered_at?'Entregado: '+fmtDate(j.delivered_at):'Programación: '+fmtDate(j.scheduled_at))+'</div><div class="actions">'+(j.address?'<a class="btn w" target="_blank" rel="noopener noreferrer" href="https://www.google.com/maps/search/?api=1&query='+encodeURIComponent(j.address)+'">Ver dirección</a>':'')+(!locked?'<button class="btn y" data-del-save="'+esc(j.id)+'">Guardar entrega</button>':'')+'</div></div></div>';
 }).join(''):'<div class="box">No hay entregas en este filtro. Los pedidos con delivery aparecen al estar listos para despacho.</div>')+
 '<div class="muted" style="margin:12px 0">Los repartidores solo pueden actualizar sus entregas asignadas. La entrega confirmada se registra en el historial del pedido.</div>';
 $d('deliveryRefresh').onclick=refresh;
 root.querySelectorAll('[data-del-filter]').forEach(b=>b.onclick=()=>{filter=b.dataset.delFilter;render()});
 root.querySelectorAll('[data-del-save]').forEach(b=>b.onclick=async()=>{
 if(busy)return;
 const c=b.closest('[data-del-job]'),id=b.dataset.delSave,j=jobs.find(x=>x.id===id);
 const status=c.querySelector('[data-del-status]').value;
 const assigned=manager?c.querySelector('[data-del-assignee]').value:j.assigned_to;
 const date=manager?c.querySelector('[data-del-date]').value:null;
 const address=(manager?c.querySelector('[data-del-address]').value:j.address||'').trim();
 const zone=manager?c.querySelector('[data-del-zone]').value:j.zone;
 const recipient=c.querySelector('[data-del-recipient]').value.trim();
 const note=c.querySelector('[data-del-note]').value;
 if(['assigned','in_transit','delivered'].includes(status)&&!assigned){notify('Seleccioná un repartidor y guardá la asignación.',true);return;}
 if(['in_transit','delivered'].includes(status)&&!address){notify('Completá la dirección antes de salir a reparto.',true);return;}
 if(status==='in_transit'&&!['assigned','in_transit','failed'].includes(j.status)){notify('Guardá primero la entrega como «Asignado».',true);return;}
 if(status==='delivered'){
  if(j.status!=='in_transit'){notify('Guardá primero la salida «En reparto».',true);return;}
  if(Number(j.balance_due)>0){notify('Falta cancelar el saldo. Registrá el pago y actualizá el tablero antes de confirmar la entrega.',true);return;}
  if(!recipient){notify('Indicá quién recibió el pedido.',true);return;}
 }
 if(status==='delivered'&&!confirm('¿Confirmás que se entregó el pedido al receptor indicado?'))return;
 busy=true;b.disabled=true;
 try{
  const result=await rpc('forma_delivery_update',{
   p_job_id:id,p_status:status,p_assigned_to:assigned||null,
   p_scheduled_at:manager?(date?new Date(date).toISOString():null):j.scheduled_at,
   p_address:address||null,p_zone:zone||null,p_notes:note||null,p_recipient_name:recipient||null
  });
  await refresh();notify(result.unchanged?'La entrega ya tenía estos datos. No se duplicó el historial.':'Entrega actualizada y registrada en el historial.',false);
 }catch(e){notify(e.message,true);b.disabled=false}finally{busy=false}
 });
}
async function refresh(){
 const root=$d('deliverySection');if(!root)return;
 if(!board)root.innerHTML='<div class="notice">Cargando entregas…</div>';
 try{board=await rpc('forma_delivery_board',{});render()}
 catch(e){root.innerHTML='<div class="err">No se pudo cargar Delivery: '+esc(e.message)+'</div>'}
}
window.loadDelivery=refresh;
})();