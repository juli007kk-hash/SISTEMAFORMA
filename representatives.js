// SOMOS FORMA - Preventistas: gestión y seguimiento sin acceso directo a tablas administrativas.
(function(){
'use strict';
const el=id=>document.getElementById(id);
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const money=n=>'$'+Number(n||0).toLocaleString('es-AR',{maximumFractionDigits:2});
let board=null,commissions=null,busy=false;
async function rpc(name,data={}){if(!await ensureSession())throw Error('Iniciá sesión');return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(data)})}
function notice(t,err=false){const x=el('repsNotice');if(x)x.innerHTML='<div class="'+(err?'err':'okmsg')+'">'+esc(t)+'</div>'}
function localPending(){
 const pending=typeof pendingForUser==='function'?pendingForUser():[];
 return '<div class="box"><h3>Pedidos guardados en este dispositivo</h3>'+
 (pending.length?pending.map(p=>'<div class="adminRow" data-pending-entry><b>'+esc(p.payload?.customer?.full_name||'Cliente')+'</b><div class="muted">'+esc(new Date(p.created_at).toLocaleString('es-AR'))+' · '+money(p.payload?.order?.total)+'</div><div>'+esc(p.last_error||'Pendiente de sincronización con tu cuenta')+'</div><button class="btn w" data-pending-review="'+esc(p.id)+'">Reintentar / revisar precio</button><div data-review-slot role="status" aria-live="polite"></div></div>').join(''):'<div class="muted">No tenés pedidos pendientes de envío.</div>')+
 '<p class="muted">Al volver la conexión se enviarán con la misma cuenta. Los precios se verifican nuevamente antes de aceptar el pedido.</p></div>';
}

function bindPendingActions(){
 const root=el('repsSection');
 root.querySelectorAll('[data-pending-review]').forEach(button=>button.onclick=async()=>{
  const slot=button.closest('[data-pending-entry]').querySelector('[data-review-slot]');
  button.disabled=true;slot.textContent='Comprobando el pedido y los precios actuales…';
  try{
   const review=await preparePendingReview(button.dataset.pendingReview);
   if(review.sent){await refresh();notice('Pedido #'+review.order_number+' sincronizado.');return;}
   const original=review.entry.payload,delivery=original.order.delivery_type!=='retiro';
   const feeOptions=[{name:'Sin cargo de envío',price:0},...review.fees];
   const previousFee=Number(original.order.delivery_amount||0);
   slot.innerHTML='<div class="box"><h3>Revisar importes antes de enviar</h3>'+
    (delivery?'<label>Tarifa de entrega</label><select data-review-fee><option value="">Seleccionar tarifa actual</option>'+feeOptions.map(f=>'<option value="'+esc(f.price)+'" '+(Number(f.price)===previousFee?'selected':'')+'>'+esc(f.name)+' · '+money(f.price)+'</option>').join('')+'</select>':'')+
    '<div data-review-summary></div><button class="btn y" data-review-confirm>Confirmar importes y enviar</button> <button class="btn w" data-review-cancel>Volver</button></div>';
   const summary=slot.querySelector('[data-review-summary]'),save=slot.querySelector('[data-review-confirm]');
   let proposed=null;
   const recalculate=()=>{
    proposed=null;save.disabled=true;
    try{
     const raw=delivery?slot.querySelector('[data-review-fee]').value:'0';
     if(raw==='')throw Error('Seleccioná la tarifa actual de entrega.');
     proposed=repricePendingPayload(original,review.products,review.variants,Number(raw));
     summary.innerHTML=proposed.items.map((item,i)=>'<div class="adminRow">'+esc(item.product_name)+' · '+(item.is_quote?'A cotizar':money(original.items[i].line_total)+' → '+money(item.line_total))+'</div>').join('')+
      '<p>Total anterior: '+money(original.order.total)+' · <b>Nuevo total: '+money(proposed.order.total)+'</b></p>'+
      '<p>Pago registrado: '+money(proposed.order.paid_amount)+' · Saldo: '+money(proposed.order.balance_due)+'</p>'+
      '<p>Estado al enviar: <b>'+esc(proposed.order.status.replaceAll('_',' '))+'</b></p>'+
      '<p class="muted">El pago registrado se conserva. Si falta el anticipo requerido, el pedido queda esperando confirmación.</p>';
     save.disabled=false;
    }catch(e){summary.textContent=e.message;}
   };
   if(delivery)slot.querySelector('[data-review-fee]').onchange=recalculate;
   slot.querySelector('[data-review-cancel]').onclick=()=>{slot.textContent='El pedido sigue guardado sin cambios.';};
   recalculate();
   save.onclick=async()=>{
    if(!proposed||save.disabled)return;
    if(!confirm('¿Confirmar el total de '+money(proposed.order.total)+' y enviar este pedido? El pago registrado se mantiene en '+money(proposed.order.paid_amount)+'.'))return;
    save.disabled=true;
    try{const result=await confirmPendingReview(review,proposed);await refresh();notice('Pedido #'+result.order_number+' sincronizado.');}
    catch(e){summary.textContent=e.message+' El pedido permanece guardado. Usá Reintentar / revisar precio para comprobar su estado.';}
   };
  }catch(e){slot.textContent=e.message;}
  finally{button.disabled=false;}
 });
}

function render(){
 const root=el('repsSection');if(!root)return;
 const reps=board?.representatives||[],candidates=board?.candidates||[],orders=board?.orders||[],totals=board?.totals||{},admin=board?.role==='admin';
 const terms=commissions?.terms||[],commissionOrders=commissions?.orders||[],cs=commissions?.summary||{};
 root.innerHTML='<div class="row"><h2>Preventistas</h2><button id="repsRefresh" class="btn w">Actualizar</button></div><div id="repsNotice"></div>'+
 localPending()+
 '<div class="kpiGrid">'+[['Activos',totals.active],['Inactivos',totals.inactive],['Pedidos',totals.orders],['Ventas',money(totals.sales)]].map(([t,v])=>'<div class="kpi"><div class="muted">'+t+'</div><b>'+esc(v||0)+'</b></div>').join('')+'</div>'+
 (admin?'<div class="box"><h3>Habilitar o actualizar preventista</h3><p class="muted">Primero creá un usuario con rol Preventista desde Admin → Usuarios. Después asignale un código comercial único.</p>'+
 '<div class="two"><div class="field"><label>Usuario</label><select id="repCandidate"><option value="">Seleccionar usuario</option>'+candidates.map(p=>'<option value="'+esc(p.id)+'">'+esc(p.name)+' · '+esc(p.email)+'</option>').join('')+'</select></div>'+
 '<div class="field"><label>Código de preventista</label><input id="repCode" maxlength="24" placeholder="FORMA-JUAN"></div></div>'+
 '<div class="row"><label><input id="repActive" type="checkbox" checked> Habilitado para registrar pedidos</label><button id="repSave" class="btn y">Guardar preventista</button></div></div>':'')+
 '<h3>Equipo comercial</h3>'+
 (reps.length?reps.map(p=>'<div class="box"><div class="row" style="flex-wrap:wrap"><div><b>'+esc(p.name)+'</b><div class="muted">'+esc(p.email)+'</div><div>Código: <b>'+esc(p.referral_code)+'</b> · '+(p.active?'Habilitado':'Deshabilitado')+'</div></div><div style="text-align:right"><b>'+Number(p.orders_count||0)+' pedidos</b><div>'+money(p.sales_total)+'</div></div></div>'+
 (admin?'<button class="btn w" data-rep-edit="'+esc(p.user_id)+'">Editar código / estado</button>':'')+'</div>').join(''):'<div class="box">Todavía no hay preventistas habilitados.</div>')+
 '<h3>Pedidos atribuidos</h3>'+
 (orders.length?orders.map(o=>'<div class="box"><div class="row" style="flex-wrap:wrap"><div><b>Pedido #'+esc(o.order_number)+'</b> · '+esc(o.customer_name||'Cliente')+'<div class="muted">'+esc(o.representative_name)+' · '+esc(o.referral_code)+' · '+new Date(o.created_at).toLocaleDateString('es-AR')+'</div></div><div style="text-align:right"><b>'+money(o.total)+'</b><div>'+esc(o.status.replaceAll('_',' '))+' · Saldo '+money(o.balance_due)+'</div></div></div></div>').join(''):'<div class="box">No hay pedidos asociados a preventistas.</div>')+
 '<p class="muted">Los pedidos creados por un preventista habilitado se vinculan automáticamente a su código. Los totales no son comisiones ni ganancias.</p>'+
 '<h3>Control de comisiones</h3>'+
 '<div class="kpiGrid">'+[['Pedidos elegibles',cs.eligible_orders],['Comisión estimada',money(cs.estimated_total)]].map(([t,v])=>'<div class="kpi"><div class="muted">'+t+'</div><b>'+esc(v||0)+'</b></div>').join('')+'</div>'+
 '<p class="muted">Las comisiones son estimaciones, no pagos. Se calculan sobre el subtotal (sin envío ni recargo) de pedidos entregados y totalmente cobrados, con la tasa vigente cuando se creó cada pedido. Los cambios de tasa no son retroactivos.</p>'+
 (admin?'<div class="box"><h3>Configurar tasa comercial</h3><p class="muted">No hay un porcentaje predeterminado. Solo administración puede establecerlo. La nueva tasa se aplica a pedidos futuros; suspenderla no elimina el historial.</p>'+
 '<div class="two"><div class="field"><label>Preventista</label><select id="commissionRep"><option value="">Seleccionar</option>'+reps.map(p=>'<option value="'+esc(p.id)+'">'+esc(p.name)+' · '+esc(p.referral_code)+'</option>').join('')+'</select></div>'+
 '<div class="field"><label>Porcentaje sobre subtotal</label><input id="commissionRate" type="number" min="0" max="100" step="0.001" placeholder="Sin definir"></div></div>'+
 '<div class="row" style="flex-wrap:wrap"><label><input id="commissionPause" type="checkbox"> Suspender comisión para nuevos pedidos</label><button id="commissionSave" class="btn y">Guardar nueva tasa</button></div><div id="commissionNotice"></div></div>':'')+
 (terms.length?'<div class="box"><b>Historial de tasas</b>'+terms.map(t=>'<div class="row" style="flex-wrap:wrap;margin-top:8px"><span>'+esc(t.representative_name)+' · '+esc(t.rate_pct===null?'Suspendida':t.rate_pct+'%')+'</span><span class="muted">Desde '+new Date(t.effective_from).toLocaleString('es-AR')+(t.effective_until?' hasta '+new Date(t.effective_until).toLocaleString('es-AR'):' · vigente')+'</span></div>').join('')+'</div>':'<div class="box">No hay porcentajes de comisión configurados.</div>')+
 '<h3>Liquidación informativa por pedido</h3>'+
 (commissionOrders.length?commissionOrders.map(o=>'<div class="box"><div class="row" style="flex-wrap:wrap"><div><b>Pedido #'+esc(o.order_number)+'</b> · '+esc(o.representative_name)+'<div class="muted">'+esc(o.status)+' · '+esc(o.commission_status.replaceAll('_',' '))+' · '+(o.rate_pct===null?'Sin tasa':o.rate_pct+'%')+'</div></div><div style="text-align:right"><b>'+money(o.commission_estimate)+'</b><div class="muted">Subtotal '+money(o.subtotal)+'</div></div></div></div>').join(''):'<div class="box">Sin pedidos para calcular comisiones.</div>');
 bindPendingActions();
 el('repsRefresh').onclick=refresh;
 if(admin){
  el('repCandidate').onchange=()=>{const p=reps.find(x=>x.user_id===el('repCandidate').value);el('repCode').value=p?.referral_code||'';el('repActive').checked=p?.active??true};
  root.querySelectorAll('[data-rep-edit]').forEach(b=>b.onclick=()=>{el('repCandidate').value=b.dataset.repEdit;el('repCandidate').onchange();el('repCandidate').scrollIntoView({behavior:'smooth',block:'center'})});
  el('commissionRep').onchange=()=>{
   const id=el('commissionRep').value,term=terms.find(t=>t.representative_id===id && !t.effective_until);
   el('commissionRate').value=term?.rate_pct??'';
   el('commissionPause').checked=!!term&&term.rate_pct===null;
   el('commissionRate').disabled=el('commissionPause').checked;
  };
  el('commissionPause').onchange=()=>{el('commissionRate').disabled=el('commissionPause').checked};
  el('commissionSave').onclick=async()=>{
   if(busy)return;
   const rep=el('commissionRep').value,paused=el('commissionPause').checked,raw=el('commissionRate').value.trim();
   const n=Number(raw);
   const box=el('commissionNotice');
   if(!rep){box.textContent='Seleccioná un preventista.';return}
   if(!paused&&(raw===''||!Number.isFinite(n)||n<0||n>100||Math.abs(n*1000-Math.round(n*1000))>0.00001)){box.textContent='Ingresá un porcentaje válido (0 a 100, hasta 3 decimales), o suspendé la tasa.';return}
   if(!confirm(paused?'¿Suspender comisiones para los pedidos futuros de este preventista?':'¿Aplicar '+n+'% a los pedidos futuros de este preventista? No modifica pedidos anteriores.'))return;
   busy=true;el('commissionSave').disabled=true;
   try{await rpc('forma_representative_set_commission',{p_representative_id:rep,p_rate_pct:paused?null:n});await refresh();notice('Condición comercial actualizada. No se generaron pagos.')}
   catch(e){box.textContent=e.message;el('commissionSave').disabled=false}finally{busy=false}
  };
  el('repSave').onclick=async()=>{
   if(busy)return;
   const user=el('repCandidate').value,code=el('repCode').value.trim().toUpperCase(),active=el('repActive').checked;
   if(!user)return notice('Seleccioná un usuario con rol preventista.',true);
   if(!/^[A-Z0-9_-]{4,24}$/.test(code))return notice('El código debe tener de 4 a 24 caracteres: letras, números, _ o -.',true);
   busy=true;el('repSave').disabled=true;
   try{await rpc('forma_representative_manage',{p_user_id:user,p_referral_code:code,p_active:active});await refresh();notice('Preventista actualizado.',false)}
   catch(e){notice(e.message,true);el('repSave').disabled=false}finally{busy=false}
  };
 }
}
async function refresh(){
 const root=el('repsSection');if(!root)return;
 if(!navigator.onLine){root.innerHTML='<h2>Preventistas · Sin conexión</h2>'+localPending()+'<div class="notice">Podés usar el catálogo y preparar pedidos con los datos guardados. Las ventas y comisiones se consultan al recuperar conexión.</div>';bindPendingActions();return;}
 if(!board)root.innerHTML='<div class="notice">Cargando preventistas…</div>';
 try{[board,commissions]=await Promise.all([rpc('forma_representative_board'),rpc('forma_representative_commissions')]);render()}
 catch(e){root.innerHTML=localPending()+'<div class="err">No se pudo cargar Preventistas: '+esc(e.message)+'</div>';bindPendingActions();}
}
window.loadRepresentatives=refresh;
})();