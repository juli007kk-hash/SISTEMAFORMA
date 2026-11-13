// SISTEMA FORMA - Caja (solo staging). Los movimientos se guardan en Supabase.
(function(){
'use strict';
const el=()=>document.getElementById('cashSection');
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const pesos=n=>'$'+Number(n||0).toLocaleString('es-AR',{maximumFractionDigits:2});
const fecha=s=>s?new Date(s).toLocaleString('es-AR'):'—';
const box=(label,value)=>'<div class="box" style="flex:1;min-width:170px"><div class="muted">'+esc(label)+'</div><h2 style="margin:6px 0">'+pesos(value)+'</h2></div>';
let snapshot=null,busy=false;
const message=(text,error)=>{const e=document.getElementById('cashMessage');if(e)e.innerHTML='<div class="'+(error?'err':'okmsg')+'">'+esc(text)+'</div>'};
async function rpc(name,data){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(data||{})});}
function num(id){const v=Number(document.getElementById(id)?.value);if(!Number.isFinite(v))throw Error('Importe inválido');return v;}
function methodsOptions(methods){return methods.map(m=>'<option value="'+esc(m.id)+'">'+esc(m.name)+'</option>').join('');}
function render(){
 const root=el();if(!root)return;
 const s=snapshot||{},shift=s.shift,methods=s.methods||[],moves=s.movements||[],history=s.history||[];
 const cash=methods.find(m=>m.code==='cash'),cashTotal=Number(cash?.total||0),expected=Number(shift?.opening_cash||0)+cashTotal;
 const income=methods.reduce((a,m)=>a+Math.max(0,Number(m.total||0)),0);
 const noncash=methods.filter(m=>m.code!=='cash').reduce((a,m)=>a+Number(m.total||0),0);
 const movementList=moves.length?moves.map(m=>'<div class="adminRow"><div class="row" style="gap:12px;flex-wrap:wrap"><div><b>'+esc(m.kind==='payment'?'Cobro pedido #'+(m.order_number||'—'):m.kind==='expense'?'Egreso':'Ajuste')+'</b><div class="muted">'+fecha(m.created_at)+' · '+esc(m.method_name||'Sin medio')+'</div><div>'+esc(m.note||'')+'</div></div><b style="margin-left:auto">'+pesos(m.amount)+'</b></div></div>').join(''):'<div class="notice">Todavía no hay movimientos en esta caja.</div>';
 const historyList=history.length?history.map(h=>'<div class="adminRow"><div class="row" style="flex-wrap:wrap"><div><b>'+fecha(h.closed_at)+'</b><div class="muted">Apertura: '+fecha(h.opened_at)+'</div></div><div>Esperado '+pesos(h.expected_cash)+' · Contado '+pesos(h.counted_cash)+' · Diferencia <b>'+pesos(h.difference)+'</b></div></div></div>').join(''):'<div class="notice">Sin cierres anteriores.</div>';
 const unlinked=s.unlinked||{},repPending=s.representative_pending||{};
 root.innerHTML='<div class="row"><h2>Caja y finanzas</h2><button class="btn w" id="cashReload">Actualizar</button></div>'+
 '<div id="cashMessage"></div>'+
 (Number(unlinked.count)>0?'<div class="notice">Hay '+Number(unlinked.count)+' cobro(s) de los últimos 30 días por '+pesos(unlinked.total)+' sin turno de caja asociado. No se suman al saldo actual ni se duplican. Los cobros nuevos se vinculan automáticamente cuando hay una caja abierta.</div>':'')+
 (Number(repPending.count)>0?'<div class="notice">Efectivo cobrado por preventistas en los últimos 30 días: '+pesos(repPending.total)+' ('+Number(repPending.count)+' cobro(s)). Está en poder de las preventistas: no se suma a esta caja.</div>':'')+
 (shift?
 '<div class="box"><div class="row"><h3>Caja abierta</h3><span class="muted">Desde '+fecha(shift.opened_at)+'</span></div>'+
 '<div class="row" style="gap:10px;flex-wrap:wrap">'+box('Efectivo inicial',shift.opening_cash)+box('Movimientos en efectivo',cashTotal)+box('Efectivo esperado',expected)+box('Otros medios (neto)',noncash)+'</div>'+
 '<div class="row" style="gap:12px;flex-wrap:wrap"><h3>Registrar egreso o ajuste</h3></div>'+
 '<form id="cashMoveForm"><div class="two"><div class="field"><label>Tipo</label><select id="cashKind"><option value="expense">Egreso</option><option value="adjustment">Ajuste (+ o -)</option></select></div><div class="field"><label>Importe en pesos</label><input id="cashAmount" type="number" step="0.01" required></div></div>'+
 '<div class="two"><div class="field"><label>Medio de pago</label><select id="cashMethod">'+methodsOptions(methods)+'</select></div><div class="field"><label>Motivo</label><input id="cashNote" maxlength="240" required placeholder="Ej. Compra de insumos"></div></div>'+
 '<button class="btn y" type="submit">Registrar movimiento</button></form>'+
 '<hr><h3>Cerrar caja</h3><form id="cashCloseForm"><div class="two"><div class="field"><label>Efectivo contado físicamente</label><input id="cashCounted" type="number" min="0" step="0.01" required></div><div class="field"><label>Observaciones</label><input id="cashCloseNote" maxlength="240" placeholder="Opcional"></div></div>'+
 '<button class="btn bad" type="submit">Cerrar y registrar diferencia</button></form></div>'+
 '<div class="box"><h3>Resumen por medio de pago</h3>'+methods.map(m=>'<div class="row" style="padding:7px 0"><span>'+esc(m.name)+'</span><b>'+pesos(m.total)+'</b></div>').join('')+'<div class="muted">Los importes son netos (cobros menos egresos y ajustes) del turno abierto.</div></div>'+
 '<div class="box"><h3>Movimientos del turno</h3>'+movementList+'</div>'
 :
 '<div class="box"><h3>No hay caja abierta</h3><p>Registrá el efectivo inicial para comenzar un turno. Los nuevos cobros de pedidos se incorporarán automáticamente.</p><form id="cashOpenForm"><div class="field"><label>Efectivo inicial (ARS)</label><input id="cashOpening" type="number" min="0" step="0.01" value="0" required></div><button class="btn y" type="submit">Abrir caja</button></form></div>')+
 '<div class="box"><h3>Últimos cierres</h3>'+historyList+'</div>';
 document.getElementById('cashReload').onclick=refresh;
 const open=document.getElementById('cashOpenForm');if(open)open.onsubmit=async e=>{e.preventDefault();if(busy)return;busy=true;try{await rpc('forma_cash_open',{p_opening_cash:num('cashOpening')});await refresh();message('Caja abierta.',false)}catch(err){message(err.message,true)}finally{busy=false}};
 const move=document.getElementById('cashMoveForm');if(move)move.onsubmit=async e=>{e.preventDefault();if(busy)return;busy=true;try{const kind=document.getElementById('cashKind').value,amount=num('cashAmount');if(!amount||kind==='expense'&&amount<0)throw Error('Ingresá un importe válido');await rpc('forma_cash_manual',{p_shift_id:shift.id,p_kind:kind,p_amount:amount,p_method_id:document.getElementById('cashMethod').value,p_note:document.getElementById('cashNote').value});await refresh();message('Movimiento registrado.',false)}catch(err){message(err.message,true)}finally{busy=false}};
 const close=document.getElementById('cashCloseForm');if(close)close.onsubmit=async e=>{e.preventDefault();if(busy)return;const counted=num('cashCounted');if(counted<0)return message('El efectivo contado no puede ser negativo.',true);if(!confirm('¿Cerrar caja? Efectivo esperado: '+pesos(expected)+'; contado: '+pesos(counted)+'. Esta operación registra el cierre definitivo.'))return;busy=true;try{const result=await rpc('forma_cash_close',{p_shift_id:shift.id,p_counted_cash:counted,p_notes:document.getElementById('cashCloseNote').value});await refresh();message('Caja cerrada. Diferencia: '+pesos(result.difference),false)}catch(err){message(err.message,true)}finally{busy=false}};
}
async function refresh(){
 const root=el();if(!root)return;
 if(!snapshot)root.innerHTML='<div class="notice">Cargando caja…</div>';
 try{snapshot=await rpc('forma_cash_snapshot',{});render()}catch(e){root.innerHTML='<div class="err">No se pudo cargar Caja: '+esc(e.message)+'</div>';}
}
window.loadCash=refresh;
})();