// SOMOS FORMA - Tablero de producción: asignación, avance y trazabilidad.
(function(){
'use strict';
const $p=id=>document.getElementById(id);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const states={queued:'En cola',in_progress:'En producción',proof_pending:'Esperando prueba',approved:'Aprobado',completed:'Terminado',blocked:'Bloqueado'};
const dates=s=>s?new Date(s).toLocaleString('es-AR'):'Sin fecha';
const dt=s=>s?new Date(s).toLocaleString('sv-SE').slice(0,16).replace(' ','T'):'';
let board=null,materials=null,filter='active',busy=false;
async function rpc(name,data){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(data||{})});}
function notify(t,err){const n=$p('productionMessage');if(n)n.innerHTML='<div class="'+(err?'err':'okmsg')+'">'+esc(t)+'</div>'}
function render(){
 const root=$p('productionSection');if(!root)return;
 const jobs=board?.jobs||[],staff=board?.staff||[],counts=board?.counts||{};
 const stock=materials?.items||[],usages=materials?.usages||[];
 const low=stock.filter(i=>Number(i.stock)<=Number(i.min_stock));
 const filtered=jobs.filter(j=>filter==='all'||(filter==='active'?j.status!=='completed':j.status===filter));
 root.innerHTML='<div class="row"><h2>Producción</h2><button class="btn w" id="productionRefresh">Actualizar</button></div><div id="productionMessage"></div>'+
 '<div class="kpiGrid">'+[['En cola',counts.queued],['En proceso',counts.in_progress],['Pruebas pendientes',counts.proof_pending],['Bloqueados',counts.blocked],['Terminados',counts.completed]].map(([name,n])=>'<div class="kpi"><div class="muted">'+esc(name)+'</div><b>'+Number(n||0)+'</b></div>').join('')+'</div>'+
 '<div class="box"><b>Insumos de producción</b><div class="muted">'+stock.length+' insumos activos · '+low.length+' en mínimo o agotados. El consumo se registra por trabajo y descuenta stock una sola vez por operación.</div>'+(low.length?'<div class="notice">Reponer: '+low.slice(0,12).map(i=>esc(i.name)+' ('+Number(i.stock).toLocaleString('es-AR')+' '+esc(i.unit)+')').join(' · ')+'</div>':'')+'</div>'+ 
 '<div class="tabs">'+[['active','Activos'],['queued','En cola'],['in_progress','En proceso'],['proof_pending','Pruebas'],['blocked','Bloqueados'],['completed','Terminados'],['all','Todos']].map(([id,label])=>'<button class="tab '+(filter===id?'on':'')+'" data-prod-filter="'+id+'">'+label+'</button>').join('')+'</div>'+
 (filtered.length?filtered.map(j=>{
 const staffOptions='<option value="">Sin asignar</option>'+staff.map(p=>'<option value="'+esc(p.id)+'" '+(p.id===j.assigned_to?'selected':'')+'>'+esc(p.name)+'</option>').join('');
 const statusOptions=Object.entries(states).map(([k,v])=>'<option value="'+k+'" '+(k===j.status?'selected':'')+'>'+v+'</option>').join('');
 const late=j.due_at&&new Date(j.due_at)<new Date()&&j.status!=='completed';
 return '<div class="box" data-production-job="'+esc(j.id)+'"><div class="row" style="align-items:flex-start;flex-wrap:wrap"><div><b>Pedido #'+esc(j.order_number)+' · '+esc(j.product_name)+'</b><div class="muted">'+esc(j.customer_name||'Sin cliente')+' · Cantidad '+esc(j.quantity)+' · Código '+esc(j.product_code||'—')+'</div><div class="muted">Pedido '+esc(j.order_status)+(j.urgent?' · URGENTE':'')+'</div></div><span class="orderStatus">'+esc(states[j.status]||j.status)+'</span></div>'+
 (late?'<div class="notice">Plazo de producción vencido.</div>':'')+
 '<div class="two"><div class="field"><label>Estado del trabajo</label><select data-prod-status>'+statusOptions+'</select></div><div class="field"><label>Responsable</label><select data-prod-assignee>'+staffOptions+'</select></div></div>'+
 '<div class="two"><div class="field"><label>Fecha y hora límite</label><input data-prod-due type="datetime-local" value="'+esc(dt(j.due_at))+'"></div><div class="field"><label>Observaciones de producción</label><input data-prod-note maxlength="1000" value="'+esc(j.notes||'')+'" placeholder="Material, terminación, instrucciones..."></div></div>'+
 '<div class="row" style="flex-wrap:wrap"><div class="muted">Creado: '+dates(j.created_at)+' · Pago: 
 }).join(''):'<div class="box">No hay trabajos en este filtro. Los pedidos confirmados y con el anticipo requerido se incorporan automáticamente al tablero.</div>')+
 '<div class="muted" style="margin:12px 0">Los cambios quedan registrados en el historial del pedido. Al completar todos sus trabajos, el pedido pasa a «Listo».</div>';
 $p('productionRefresh').onclick=refresh;
 root.querySelectorAll('[data-prod-filter]').forEach(b=>b.onclick=()=>{filter=b.dataset.prodFilter;render()});
 root.querySelectorAll('[data-material-consume]').forEach(b=>b.onclick=async()=>{
  if(busy)return;
  const c=b.closest('[data-production-job]'),jobId=b.dataset.materialConsume;
  const itemId=c.querySelector('[data-material-item]').value,raw=c.querySelector('[data-material-qty]').value.trim(),qty=Number(raw);
  const item=stock.find(x=>x.id===itemId);
  if(!item){notify('Seleccioná un insumo.',true);return}
  if(!raw||!Number.isFinite(qty)||qty<=0||qty>100000000||Math.abs(qty*1000-Math.round(qty*1000))>0.00001){notify('Ingresá una cantidad positiva con hasta tres decimales.',true);return}
  if(qty>Number(item.stock)){notify('Stock insuficiente. Disponible: '+item.stock+' '+item.unit+'.',true);return}
  if(!confirm('¿Descontar '+qty+' '+item.unit+' de '+item.name+' para este trabajo? La operación queda registrada en el pedido.'))return;
  if(!b.dataset.requestKey)b.dataset.requestKey=crypto.randomUUID();
  busy=true;b.disabled=true;
  try{
   const result=await rpc('forma_production_consume_material',{p_job_id:jobId,p_item_id:itemId,p_quantity:qty,p_request_key:b.dataset.requestKey});
   await refresh();notify(result.duplicate?'Este consumo ya estaba registrado; no se descontó nuevamente.':'Consumo registrado. Stock restante: '+result.after+' '+result.unit+(result.low_stock?' · REPOSICIÓN NECESARIA':''),false);
  }catch(e){notify(e.message,true);b.disabled=false}finally{busy=false}
 });
 root.querySelectorAll('[data-prod-save]').forEach(b=>b.onclick=async()=>{
 if(busy)return;
 const c=b.closest('[data-production-job]'),id=b.dataset.prodSave;
 const status=c.querySelector('[data-prod-status]').value,assigned=c.querySelector('[data-prod-assignee]').value,due=c.querySelector('[data-prod-due]').value,note=c.querySelector('[data-prod-note]').value;
 if(status==='completed'&&!confirm('¿Marcar este trabajo como terminado?'))return;
 busy=true;b.disabled=true;
 try{await rpc('forma_production_update',{p_job_id:id,p_status:status,p_assigned_to:assigned||null,p_due_at:due?new Date(due).toISOString():null,p_notes:note});await refresh();notify('Avance de producción guardado.',false)}
 catch(e){notify(e.message,true);b.disabled=false}finally{busy=false}
 });
}
async function refresh(){
 const root=$p('productionSection');if(!root)return;
 if(!board)root.innerHTML='<div class="notice">Cargando tablero de producción…</div>';
 try{[board,materials]=await Promise.all([rpc('forma_production_board',{}),rpc('forma_production_materials',{})]);render()}catch(e){root.innerHTML='<div class="err">No se pudo cargar Producción: '+esc(e.message)+'</div>'}
}
window.loadProduction=refresh;
})();+Number(j.paid_amount||0).toLocaleString('es-AR')+'</div><button class="btn y" data-prod-save="'+esc(j.id)+'">Guardar avance</button></div>'+
 '<div style="margin-top:14px;padding-top:12px;border-top:1px solid #eee"><b>Materiales consumidos</b>'+
 (usages.filter(u=>u.job_id===j.id).length?usages.filter(u=>u.job_id===j.id).map(u=>'<div class="muted">−'+esc(u.quantity)+' '+esc(u.unit)+' · '+esc(u.item_name)+' · '+dates(u.created_at)+' · '+esc(u.actor||'Operador')+'</div>').join(''):'<div class="muted">Sin consumo registrado.</div>')+
 (['in_progress','proof_pending','approved'].includes(j.status)?'<div class="two" style="margin-top:10px"><div class="field"><label>Insumo</label><select data-material-item><option value="">Seleccionar material</option>'+stock.map(i=>'<option value="'+esc(i.id)+'">'+esc(i.name)+' · '+Number(i.stock).toLocaleString('es-AR')+' '+esc(i.unit)+(Number(i.stock)<=Number(i.min_stock)?' · BAJO':'')+'</option>').join('')+'</select></div>'+
 '<div class="field"><label>Cantidad consumida</label><input data-material-qty type="number" min="0.001" step="0.001" placeholder="Ej. 12"></div></div>'+
 '<button class="btn w" data-material-consume="'+esc(j.id)+'">Registrar consumo del pedido</button>':'<div class="muted">Para registrar consumo, guardá primero el estado «En producción». No se registran consumos nuevos al terminar o bloquear el trabajo.</div>')+
 '</div></div>';
 }).join(''):'<div class="box">No hay trabajos en este filtro. Los pedidos confirmados y con el anticipo requerido se incorporan automáticamente al tablero.</div>')+
 '<div class="muted" style="margin:12px 0">Los cambios quedan registrados en el historial del pedido. Al completar todos sus trabajos, el pedido pasa a «Listo».</div>';
 $p('productionRefresh').onclick=refresh;
 root.querySelectorAll('[data-prod-filter]').forEach(b=>b.onclick=()=>{filter=b.dataset.prodFilter;render()});
 root.querySelectorAll('[data-prod-save]').forEach(b=>b.onclick=async()=>{
 if(busy)return;
 const c=b.closest('[data-production-job]'),id=b.dataset.prodSave;
 const status=c.querySelector('[data-prod-status]').value,assigned=c.querySelector('[data-prod-assignee]').value,due=c.querySelector('[data-prod-due]').value,note=c.querySelector('[data-prod-note]').value;
 if(status==='completed'&&!confirm('¿Marcar este trabajo como terminado?'))return;
 busy=true;b.disabled=true;
 try{await rpc('forma_production_update',{p_job_id:id,p_status:status,p_assigned_to:assigned||null,p_due_at:due?new Date(due).toISOString():null,p_notes:note});await refresh();notify('Avance de producción guardado.',false)}
 catch(e){notify(e.message,true);b.disabled=false}finally{busy=false}
 });
}
async function refresh(){
 const root=$p('productionSection');if(!root)return;
 if(!board)root.innerHTML='<div class="notice">Cargando tablero de producción…</div>';
 try{board=await rpc('forma_production_board',{});render()}catch(e){root.innerHTML='<div class="err">No se pudo cargar Producción: '+esc(e.message)+'</div>'}
}
window.loadProduction=refresh;
})();