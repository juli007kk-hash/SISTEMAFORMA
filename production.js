// SOMOS FORMA - Tablero de producción: asignación, avance y trazabilidad.
(function(){
'use strict';
const $p=id=>document.getElementById(id);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const states={queued:'En cola',in_progress:'En producción',proof_pending:'Esperando prueba',approved:'Aprobado',completed:'Terminado',blocked:'Bloqueado'};
const dates=s=>s?new Date(s).toLocaleString('es-AR'):'Sin fecha';
const dt=s=>s?new Date(s).toLocaleString('sv-SE').slice(0,16).replace(' ','T'):'';
let board=null,materials=null,previews=[],filter='active',busy=false;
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
 (materials?'<div class="box"><b>Insumos de producción</b><div class="muted">'+stock.length+' insumos activos · '+low.length+' en mínimo o agotados. Los consumos se registran por trabajo.</div>'+(low.length?'<div class="notice">Reponer: '+low.slice(0,12).map(i=>esc(i.name)+' ('+Number(i.stock).toLocaleString('es-AR')+' '+esc(i.unit)+')').join(' · ')+'</div>':'')+'</div>':'')+
 '<div class="tabs">'+[['active','Activos'],['queued','En cola'],['in_progress','En proceso'],['proof_pending','Pruebas'],['blocked','Bloqueados'],['completed','Terminados'],['all','Todos']].map(([id,label])=>'<button class="tab '+(filter===id?'on':'')+'" data-prod-filter="'+id+'">'+label+'</button>').join('')+'</div>'+
 (filtered.length?filtered.map(j=>{
 const staffOptions='<option value="">Sin asignar</option>'+staff.map(p=>'<option value="'+esc(p.id)+'" '+(p.id===j.assigned_to?'selected':'')+'>'+esc(p.name)+'</option>').join('');
 const statusOptions=Object.entries(states).map(([k,v])=>'<option value="'+k+'" '+(k===j.status?'selected':'')+'>'+v+'</option>').join('');
 const late=j.due_at&&new Date(j.due_at)<new Date()&&j.status!=='completed';
 const recipe=previews.find(x=>x.job_id===j.id),parts=recipe?.materials||[];
 const insufficient=parts.some(x=>Number(x.pending)>Number(x.stock));
 const recipeText=recipe?.already_applied?'Receta aplicada y descontada (sin nuevos descuentos).':
   recipe?.configured?'Consumo previsto al terminar: '+parts.map(x=>esc(x.name)+': '+Number(x.pending).toLocaleString('es-AR')+' '+esc(x.unit)+' pendientes / '+Number(x.stock).toLocaleString('es-AR')+' disponibles').join(' · '):
   'Sin receta configurada: la finalización no descuenta stock automáticamente.';
 const conf=window.formaConfText?window.formaConfText(j.configuration):'';
 return '<div class="box" data-production-job="'+esc(j.id)+'"><div class="row" style="align-items:flex-start;flex-wrap:wrap"><div><b>Pedido #'+esc(j.order_number)+' · '+esc(j.product_name)+'</b><div class="muted">'+esc(j.customer_name||'Sin cliente')+' · Cantidad '+esc(j.quantity)+' · Código '+esc(j.product_code||'—')+'</div>'+
 (conf?'<div><b>'+esc(conf)+'</b></div>':'')+(j.item_notes?'<div class="notice" style="margin:6px 0">'+esc(j.item_notes)+'</div>':'')+(j.order_notes?'<div class="muted">Pedido: '+esc(j.order_notes)+'</div>':'')+
 '<div class="muted">Pedido '+esc(j.order_status)+(j.urgent?' · URGENTE':'')+'</div></div><div style="text-align:right"><span class="orderStatus">'+esc(states[j.status]||j.status)+'</span><div><button class="btn w" data-prod-print="'+esc(j.order_id)+'" style="margin-top:6px">Imprimir orden</button></div></div></div>'+
 '<div class="'+(insufficient?'err':'notice')+'" style="margin:10px 0">'+recipeText+(insufficient?' · STOCK INSUFICIENTE PARA FINALIZAR':'')+'</div>'+
 (late?'<div class="notice">Plazo de producción vencido.</div>':'')+
 '<div class="two"><div class="field"><label>Estado del trabajo</label><select data-prod-status>'+statusOptions+'</select></div><div class="field"><label>Responsable</label><select data-prod-assignee>'+staffOptions+'</select></div></div>'+
 '<div class="two"><div class="field"><label>Fecha y hora límite</label><input data-prod-due type="datetime-local" value="'+esc(dt(j.due_at))+'"></div><div class="field"><label>Observaciones de producción</label><input data-prod-note maxlength="1000" value="'+esc(j.notes||'')+'" placeholder="Material, terminación, instrucciones..."></div></div>'+
 '<div class="row" style="flex-wrap:wrap"><div class="muted">Creado: '+dates(j.created_at)+' · '+(j.paid_amount==null?(j.payment_ok?'Pago habilitante registrado':'Pago pendiente'):'Pago: $'+Number(j.paid_amount||0).toLocaleString('es-AR'))+'</div><button class="btn y" data-prod-save="'+esc(j.id)+'">Guardar avance</button></div>'+
 (materials?'<div style="margin-top:14px;padding-top:12px;border-top:1px solid #eee"><b>Materiales consumidos</b>'+
 (usages.filter(u=>u.job_id===j.id).length?usages.filter(u=>u.job_id===j.id).map(u=>'<div class="muted">−'+esc(u.quantity)+' '+esc(u.unit)+' · '+esc(u.item_name)+' · '+dates(u.created_at)+' · '+esc(u.actor||'Operador')+'</div>').join(''):'<div class="muted">Sin consumo registrado.</div>')+
 (['in_progress','proof_pending','approved'].includes(j.status)?'<div class="two" style="margin-top:10px"><div class="field"><label>Insumo</label><select data-material-item><option value="">Seleccionar material</option>'+stock.map(i=>'<option value="'+esc(i.id)+'">'+esc(i.name)+' · '+Number(i.stock).toLocaleString('es-AR')+' '+esc(i.unit)+(Number(i.stock)<=Number(i.min_stock)?' · BAJO':'')+'</option>').join('')+'</select></div>'+
 '<div class="field"><label>Cantidad consumida</label><input data-material-qty type="number" min="0.001" step="0.001" placeholder="Ej. 12"></div></div>'+
 '<button class="btn w" data-material-consume="'+esc(j.id)+'">Registrar consumo del pedido</button>':'<div class="muted">Para registrar consumo, guardá primero el estado «En producción». No se registran consumos nuevos al terminar o bloquear el trabajo.</div>')+
 '</div>':'')+'</div>';
 }).join(''):'<div class="box">No hay trabajos en este filtro. Los pedidos confirmados y con el anticipo requerido se incorporan automáticamente al tablero.</div>')+
 '<div class="muted" style="margin:12px 0">Los cambios quedan registrados en el historial del pedido. Al completar todos sus trabajos, el pedido pasa a «Listo».</div>';
 $p('productionRefresh').onclick=refresh;
 root.querySelectorAll('[data-prod-filter]').forEach(b=>b.onclick=()=>{filter=b.dataset.prodFilter;render()});
 // Orden de producción impresa con los datos del tablero (sin importes), agrupando los trabajos del mismo pedido.
 root.querySelectorAll('[data-prod-print]').forEach(b=>b.onclick=()=>{const js=jobs.filter(x=>x.order_id===b.dataset.prodPrint),f=js[0];if(!f||!window.formaPrintWorkOrder)return;
  window.formaPrintWorkOrder({order_number:f.order_number,created_at:f.created_at,urgent:f.urgent,notes:f.order_notes,delivery_type:f.delivery_type,customers:{full_name:f.customer_name}},
   js.map(x=>({product_name:x.product_name,product_code:x.product_code,quantity:x.quantity,configuration:x.configuration,notes:x.item_notes})))});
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
 if(status==='completed'){
   const p=previews.find(x=>x.job_id===id),m=p?.materials||[];
   if(p?.configured&&!p?.already_applied&&m.some(x=>Number(x.pending)>Number(x.stock))){
     notify('No se puede terminar: la receta requiere más insumo del disponible. Revisá el stock o corregí la receta.',true);
     return;
   }
   const desc=p?.already_applied?'El consumo automático ya fue aplicado.':
    p?.configured?'Se descontarán automáticamente: '+m.filter(x=>Number(x.pending)>0).map(x=>x.pending+' '+x.unit+' de '+x.name).join('; ')+'.':
    'No hay receta configurada: NO se descontarán materiales.';
   if(!confirm('¿Marcar este trabajo como terminado?\n'+desc))return;
 }
 busy=true;b.disabled=true;
 try{await rpc('forma_production_update',{p_job_id:id,p_status:status,p_assigned_to:assigned||null,p_due_at:due?new Date(due).toISOString():null,p_notes:note});await refresh();notify('Avance de producción guardado.',false)}
 catch(e){notify(e.message,true);b.disabled=false}finally{busy=false}
 });
}
async function refresh(){
 const root=$p('productionSection');if(!root)return;
 if(!board)root.innerHTML='<div class="notice">Cargando tablero de producción…</div>';
 // Insumos y consumos son solo de administración y producción; ventas ve y actualiza el tablero.
 const stockAccess=['admin','production'].includes(profile?.role);
 try{[board,materials,previews]=await Promise.all([rpc('forma_production_board',{}),stockAccess?rpc('forma_production_materials',{}):null,rpc('forma_recipe_job_preview',{})]);render()}catch(e){root.innerHTML='<div class="err">No se pudo cargar Producción: '+esc(e.message)+'</div>'}
}
window.loadProduction=refresh;
})();