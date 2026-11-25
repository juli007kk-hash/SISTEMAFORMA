// SISTEMA FORMA - Caja individual: cada persona abre, opera y cierra su propio turno (20261118120000).
// Administración ve todas las cajas, revisa cierres con diferencia, registra retiros y reintegros, y consulta informes.
(function(){
'use strict';
const el=()=>document.getElementById('cashSection');
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const pesos=n=>'$'+Number(n||0).toLocaleString('es-AR',{maximumFractionDigits:2});
const fecha=s=>s?new Date(s).toLocaleString('es-AR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit',hour12:false}):'—';
const KIND={payment:'Cobro',expense:'Egreso',withdrawal:'Retiro',adjustment:'Ajuste',refund:'Reintegro',transfer_in:'Traspaso recibido',transfer_out:'Traspaso entregado',opening:'Apertura'};
let mine=null,board=null,report=null,busy=false;
const $c=id=>document.getElementById(id);
const card=(label,value,hint)=>'<div class="box" style="flex:1;min-width:160px"><div class="muted">'+esc(label)+'</div><h2 style="margin:6px 0">'+pesos(value)+'</h2>'+(hint?'<div class="muted">'+esc(hint)+'</div>':'')+'</div>';
function note(t,err){const n=$c('cashMessage');if(n)n.innerHTML='<div class="'+(err?'err':'okmsg')+'">'+esc(t)+'</div>';n?.scrollIntoView?.({block:'nearest'})}
function errText(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}return m.replace(/^[A-Z_]+:\s*/,'')}
async function rpc(name,data){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(data||{})})}
const num=id=>{const v=Number($c(id)?.value);if(!Number.isFinite(v))throw Error('Importe inválido');return v};
const cashMethod=()=>methods.find(m=>m.code==='cash');
const opts=list=>list.map(m=>'<option value="'+esc(m.id)+'">'+esc(m.name)+'</option>').join('');
const shiftKey=()=>'forma_my_shift_'+(session?.user?.id||'');
// Para cobrar: devuelve el turno abierto propio (o el último conocido si no hay conexión).
window.formaEnsureShift=async()=>{
 if(!navigator.onLine)return STORE.get(shiftKey(),null);
 try{const r=await rpc('forma_cash_my_shift');const id=r?.shift?.id||null;STORE.set(shiftKey(),id);return id}catch{return null}
};
async function act(fn,ok){if(busy)return;busy=true;try{const r=await fn();await refresh();note(typeof ok==='function'?ok(r):ok,false)}catch(e){note(errText(e),true)}finally{busy=false}}

function renderMine(){
 const s=mine?.shift,moves=mine?.movements||[],tr=mine?.transfers||[],others=mine?.others||[],admin=!!mine?.is_admin;
 if(!s)return '<div class="box"><h3>Tu caja está cerrada</h3><p>Abrila para registrar cobros. Contá el efectivo con el que empezás (tu fondo) y escribilo.</p>'+
  '<form id="cashOpenForm" class="row" style="gap:10px;flex-wrap:wrap;align-items:flex-end"><div class="field" style="margin:0"><label>Efectivo inicial (fondo)</label><input id="cashOpening" type="number" min="0" step="0.01" value="0" required></div><button class="btn y" type="submit">Abrir mi caja</button></form></div>';
 const m=s.methods||[],cash=m.find(x=>x.code==='cash'),cashPay=Number(cash?.payments||0),other=m.filter(x=>x.code!=='cash').reduce((a,x)=>a+Number(x.payments||0),0);
 const inc=tr.filter(t=>t.direction==='entra'),out=tr.filter(t=>t.direction==='sale');
 return '<div class="box"><div class="row" style="flex-wrap:wrap;gap:8px"><h3>Mi caja · abierta desde '+esc(fecha(s.opened_at))+'</h3><span class="quoteTag">Abierta</span></div>'+
  '<div class="row" style="gap:10px;flex-wrap:wrap">'+card('Fondo inicial',s.opening_cash)+card('Efectivo que deberías tener',s.expected_cash,'Fondo + cobros en efectivo − egresos ± traspasos')+card('Cobros en efectivo',cashPay)+card('Transferencias, QR y tarjetas',other,'No suman al efectivo')+'</div>'+
  (inc.length?'<div class="notice"><b>Te enviaron efectivo:</b>'+inc.map(t=>'<div class="row" style="gap:8px;flex-wrap:wrap;margin-top:6px"><span>'+esc(t.other)+' · '+pesos(t.amount)+(t.note?' · '+esc(t.note):'')+'</span><span class="actions"><button class="btn y" data-tr-ok="'+esc(t.id)+'">Recibí el dinero</button><button class="btn w" data-tr-no="'+esc(t.id)+'">No lo recibí</button></span></div>').join('')+'</div>':'')+
  (out.length?'<div class="notice"><b>Traspasos enviados, esperando confirmación:</b>'+out.map(t=>'<div class="row" style="gap:8px;margin-top:6px"><span>A '+esc(t.other)+' · '+pesos(t.amount)+'</span><button class="btn w" data-tr-cancel="'+esc(t.id)+'">Anular</button></div>').join('')+'</div>':'')+
  '<div class="tabs" style="margin-top:10px"><button class="tab on" data-cpanel="move">Registrar egreso</button>'+(others.length?'<button class="tab" data-cpanel="transfer">Traspasar efectivo</button>':'')+'<button class="tab" data-cpanel="close">Cerrar mi caja</button></div>'+
  '<form id="cashMoveForm" data-panel="move"><div class="two"><div class="field"><label>Tipo</label><select id="cashKind"><option value="expense">Egreso (gasto pagado con esta caja)</option>'+
   (admin?'<option value="withdrawal">Retiro personal (solo administración)</option><option value="adjustment">Ajuste por error de conteo (solo administración)</option>':'')+'</select></div>'+
   '<div class="field"><label>Importe</label><input id="cashAmount" type="number" step="0.01" min="0.01" required></div></div>'+
   '<div class="two"><div class="field"><label>Medio</label><select id="cashMethod">'+opts(methods)+'</select></div><div class="field"><label>Motivo</label><input id="cashNote" maxlength="240" required placeholder="GASTO | categoría | detalle | comprobante"></div></div>'+
   '<button class="btn y" type="submit">Registrar</button></form>'+
  (others.length?'<form id="cashTransferForm" data-panel="transfer" class="hide"><div class="two"><div class="field"><label>Para</label><select id="trTo">'+others.map(o=>'<option value="'+esc(o.shift_id)+'">'+esc(o.name)+'</option>').join('')+'</select></div>'+
   '<div class="field"><label>Efectivo a entregar</label><input id="trAmount" type="number" step="0.01" min="0.01" required></div></div><div class="field"><label>Nota (opcional)</label><input id="trNote" maxlength="200" placeholder="Ej. cambio de turno"></div>'+
   '<button class="btn y" type="submit">Enviar traspaso</button><div class="muted">El dinero cambia de caja recién cuando la otra persona confirma que lo recibió.</div></form>':'')+
  '<form id="cashCloseForm" data-panel="close" class="hide"><div class="two"><div class="field"><label>Efectivo contado</label><input id="cashCounted" type="number" min="0" step="0.01" required></div><div class="field"><label>Motivo de la diferencia</label><input id="cashCloseNote" maxlength="240" placeholder="Solo si no coincide"></div></div>'+
   '<div id="cashDiff" class="muted">Deberías tener '+pesos(s.expected_cash)+'.</div><button class="btn bad" type="submit">Cerrar mi caja</button></form>'+
  '</div><div class="box"><h3>Mis movimientos</h3>'+(moves.length?moves.map(x=>'<div class="adminRow"><div class="row" style="gap:12px;flex-wrap:wrap"><div><b>'+esc(KIND[x.kind]||x.kind)+(x.order_number?' · pedido #'+esc(x.order_number):'')+'</b><div class="muted">'+esc(fecha(x.created_at))+' · '+esc(x.method_name||'')+(x.author?' · '+esc(x.author):'')+'</div>'+(x.note&&x.kind!=='payment'?'<div>'+esc(x.note)+'</div>':'')+'</div><b style="margin-left:auto">'+pesos(x.amount)+'</b></div></div>').join(''):'<div class="notice">Todavía no hay movimientos en tu caja.</div>')+'</div>';
}
function shiftRow(s,actions){return '<div class="adminRow"><div class="row" style="gap:10px;flex-wrap:wrap"><div><b>'+esc(s.owner_name||'')+'</b><div class="muted">'+esc(fecha(s.opened_at))+(s.closed_at?' → '+esc(fecha(s.closed_at)):'')+'</div>'+
 (s.closed_at?'<div>Esperado '+pesos(s.expected_cash)+' · contado '+pesos(s.counted_cash)+' · diferencia <b>'+pesos(s.difference)+'</b>'+(s.difference_reason?' · «'+esc(s.difference_reason)+'»':'')+'</div>':'<div>Efectivo esperado <b>'+pesos(s.expected_cash)+'</b></div>')+'</div><span class="actions" style="margin-left:auto">'+actions+'</span></div></div>'}
function renderBoard(){
 if(!board)return '';
 const open=board.open||[],rev=board.to_review||[],ref=board.refunds||[],trs=board.transfers||[];
 const n=new Date(),today=n.getFullYear()+'-'+String(n.getMonth()+1).padStart(2,'0')+'-'+String(n.getDate()).padStart(2,'0'); // fecha local del equipo (La Rioja), no UTC
 return '<div class="box"><h3>Control de cajas (administración)</h3>'+
  '<h4>Cajas abiertas ('+open.length+')</h4>'+(open.length?open.map(s=>shiftRow(s,(s.owner_id!==session?.user?.id?'<button class="btn w" data-adm-wd="'+esc(s.id)+'">Retiro</button><button class="btn w" data-adm-close="'+esc(s.id)+'">Cerrar por la persona</button>':''))).join(''):'<div class="muted">Ninguna.</div>')+
  (trs.length?'<h4>Traspasos pendientes</h4>'+trs.map(t=>'<div class="adminRow"><div class="row"><span>'+esc(t.from)+' → '+esc(t.to)+' · '+pesos(t.amount)+'</span><button class="btn w" data-tr-cancel="'+esc(t.id)+'">Anular</button></div></div>').join(''):'')+
  '<h4>Cierres con diferencia para revisar ('+rev.length+')</h4>'+(rev.length?rev.map(s=>shiftRow(s,'<button class="btn y" data-adm-review="'+esc(s.id)+'">Marcar revisado</button>')).join(''):'<div class="muted">Ninguno.</div>')+
  '<h4>Reintegros pendientes de anulaciones ('+ref.length+')</h4>'+(ref.length?ref.map(r=>'<div class="adminRow"><div class="row" style="gap:8px;flex-wrap:wrap"><div><b>Pedido #'+esc(r.order_number)+'</b><div class="muted">Cobrado '+pesos(r.paid_amount)+' · reintegrado '+pesos(r.refunded_amount)+' · '+esc(r.reason)+'</div></div><span class="actions" style="margin-left:auto"><input type="number" min="0.01" step="0.01" data-rf-amount="'+esc(r.order_id)+'" value="'+(Number(r.paid_amount)-Number(r.refunded_amount))+'" style="width:110px"><select data-rf-method="'+esc(r.order_id)+'">'+opts(methods)+'</select><button class="btn y" data-rf="'+esc(r.order_id)+'">Registrar reintegro</button></span></div></div>').join(''):'<div class="muted">Ninguno.</div>')+
  (Number(board.unlinked?.count)>0?'<div class="notice">Cobros anteriores a la caja individual sin turno: '+Number(board.unlinked.count)+' por '+pesos(board.unlinked.total)+' (no se suman a ninguna caja).</div>':'')+
  '<h4>Informe por turno y empleado</h4><div class="row" style="gap:8px;flex-wrap:wrap;align-items:flex-end"><div class="field" style="margin:0"><label>Desde</label><input id="crFrom" type="date" value="'+today+'"></div><div class="field" style="margin:0"><label>Hasta</label><input id="crTo" type="date" value="'+today+'"></div><button class="btn w" id="crGo">Ver informe</button></div><div id="crOut">'+renderReport()+'</div></div>';
}
function renderReport(){
 if(!report)return '';
 const emp=(report.employees||[]).map(e=>'<div class="adminRow"><div class="row" style="flex-wrap:wrap;gap:8px"><b>'+esc(e.name)+'</b><span>'+Number(e.shifts)+' turno(s) · efectivo '+pesos(e.cash_payments)+' · otros medios '+pesos(e.other_payments)+' · egresos '+pesos(e.expenses)+' · retiros '+pesos(e.withdrawals)+' · diferencias '+pesos(e.difference)+'</span></div></div>').join('');
 const sh=(report.shifts||[]).map(s=>'<div class="adminRow"><div class="row" style="flex-wrap:wrap;gap:8px"><span><b>'+esc(s.owner_name)+'</b> · '+esc(fecha(s.opened_at))+' → '+esc(s.closed_at?fecha(s.closed_at):'abierta')+'</span><span>Fondo '+pesos(s.opening_cash)+' · efectivo '+pesos(s.cash_payments)+' · otros '+pesos(s.other_payments)+' · egresos '+pesos(s.expenses)+' · traspasos '+pesos(Number(s.transfers_in)+Number(s.transfers_out))+' · esperado '+pesos(s.expected_cash)+(s.closed_at?' · contado '+pesos(s.counted_cash)+' · dif. '+pesos(s.difference):'')+'</span></div></div>').join('');
 return '<h4>Por empleado</h4>'+(emp||'<div class="muted">Sin turnos en el período.</div>')+'<h4>Por turno</h4>'+(sh||'');
}
function render(){
 const root=el();if(!root)return;
 root.innerHTML='<div class="row"><h2>Caja</h2><button class="btn w" id="cashReload">Actualizar</button></div><div id="cashMessage"></div>'+renderMine()+renderBoard();
 $c('cashReload').onclick=refresh;
 const s=mine?.shift;
 root.querySelectorAll('[data-cpanel]').forEach(b=>b.onclick=()=>{root.querySelectorAll('[data-cpanel]').forEach(x=>x.classList.toggle('on',x===b));root.querySelectorAll('[data-panel]').forEach(f=>f.classList.toggle('hide',f.dataset.panel!==b.dataset.cpanel))});
 const open=$c('cashOpenForm');if(open)open.onsubmit=e=>{e.preventDefault();act(()=>rpc('forma_cash_open',{p_opening_cash:num('cashOpening')}),'Caja abierta. Ya podés cobrar.')};
 const kind=$c('cashKind');if(kind)kind.onchange=()=>{if(kind.value==='withdrawal'&&cashMethod())$c('cashMethod').value=cashMethod().id};
 const move=$c('cashMoveForm');if(move)move.onsubmit=e=>{e.preventDefault();const k=$c('cashKind').value,a=num('cashAmount');
  if(!(a>0)&&k!=='adjustment')return note('Ingresá un importe mayor a $0.',true);
  if(!confirm('¿Registrar '+(KIND[k]||k).toLowerCase()+' de '+pesos(a)+'? Los movimientos no se borran.'))return;
  act(()=>rpc('forma_cash_manual',{p_shift_id:s.id,p_kind:k,p_amount:a,p_method_id:$c('cashMethod').value,p_note:$c('cashNote').value}),'Movimiento registrado.')};
 const trf=$c('cashTransferForm');if(trf)trf.onsubmit=e=>{e.preventDefault();const a=num('trAmount');const to=$c('trTo');
  if(!confirm('¿Entregar '+pesos(a)+' en efectivo a '+to.options[to.selectedIndex].text+'?'))return;
  act(()=>rpc('forma_cash_transfer_create',{p_to_shift_id:to.value,p_amount:a,p_note:$c('trNote').value||null}),'Traspaso enviado. Cuando la otra persona confirme, el dinero pasa a su caja.')};
 const counted=$c('cashCounted');if(counted)counted.oninput=()=>{const d=Number(counted.value||0)-Number(s.expected_cash||0);$c('cashDiff').innerHTML=d===0?'Coincide con lo esperado.':'<b>Diferencia de '+pesos(d)+'</b>: explicá el motivo; administración la revisa.'};
 const close=$c('cashCloseForm');if(close)close.onsubmit=e=>{e.preventDefault();const c=num('cashCounted');
  if(!confirm('¿Cerrar tu caja? Esperado '+pesos(s.expected_cash)+', contado '+pesos(c)+'.'))return;
  act(()=>rpc('forma_cash_close',{p_shift_id:s.id,p_counted_cash:c,p_notes:$c('cashCloseNote').value||null}),r=>Number(r?.difference)===0?'Caja cerrada sin diferencias.':'Caja cerrada con una diferencia de '+pesos(r?.difference)+'. Queda para revisión de administración.')};
 root.querySelectorAll('[data-tr-ok]').forEach(b=>b.onclick=()=>act(()=>rpc('forma_cash_transfer_resolve',{p_transfer_id:b.dataset.trOk,p_action:'aceptar'}),'Traspaso recibido: el efectivo ya está en tu caja.'));
 root.querySelectorAll('[data-tr-no]').forEach(b=>b.onclick=()=>{if(confirm('¿Rechazar? El dinero sigue en la caja de quien lo envió.'))act(()=>rpc('forma_cash_transfer_resolve',{p_transfer_id:b.dataset.trNo,p_action:'rechazar'}),'Traspaso rechazado.')});
 root.querySelectorAll('[data-tr-cancel]').forEach(b=>b.onclick=()=>{if(confirm('¿Anular el traspaso?'))act(()=>rpc('forma_cash_transfer_resolve',{p_transfer_id:b.dataset.trCancel,p_action:'anular'}),'Traspaso anulado.')});
 root.querySelectorAll('[data-adm-review]').forEach(b=>b.onclick=()=>{const n=prompt('Conclusión de la revisión:','');if(n===null)return;act(()=>rpc('forma_cash_review',{p_shift_id:b.dataset.admReview,p_note:n}),'Cierre revisado.')});
 root.querySelectorAll('[data-adm-wd]').forEach(b=>b.onclick=()=>{const a=Number(prompt('Importe del retiro en efectivo:','')||0);if(!(a>0))return;const n=prompt('Motivo (ej. RETIRO PERSONAL | Julián):','RETIRO PERSONAL | ');if(n===null)return;
  act(()=>rpc('forma_cash_manual',{p_shift_id:b.dataset.admWd,p_kind:'withdrawal',p_amount:a,p_method_id:cashMethod()?.id,p_note:n}),'Retiro registrado.')});
 root.querySelectorAll('[data-adm-close]').forEach(b=>b.onclick=()=>{const c=Number(prompt('Efectivo contado de esa caja:','')||NaN);if(!Number.isFinite(c))return;const n=prompt('¿Por qué la cierra administración?','');if(n===null)return;
  act(()=>rpc('forma_cash_close',{p_shift_id:b.dataset.admClose,p_counted_cash:c,p_notes:n}),'Caja cerrada por administración.')});
 root.querySelectorAll('[data-rf]').forEach(b=>b.onclick=()=>{const id=b.dataset.rf,a=Number(root.querySelector('[data-rf-amount="'+id+'"]').value||0),m=root.querySelector('[data-rf-method="'+id+'"]').value;
  const n=prompt('Motivo del reintegro:','Reintegro de pedido anulado');if(n===null)return;if(!confirm('¿Registrar el reintegro de '+pesos(a)+'? Sale de tu caja.'))return;
  act(()=>rpc('forma_cash_refund',{p_order_id:id,p_amount:a,p_method_id:m,p_reason:n}),'Reintegro registrado.')});
 const go=$c('crGo');if(go)go.onclick=async()=>{try{report=await rpc('forma_cash_report',{p_from:$c('crFrom').value,p_to:$c('crTo').value});$c('crOut').innerHTML=renderReport()}catch(e){note(errText(e),true)}};
}
async function refresh(){
 const root=el();if(!root)return;
 if(!mine)root.innerHTML='<div class="notice">Cargando caja…</div>';
 try{mine=await rpc('forma_cash_my_shift');STORE.set(shiftKey(),mine?.shift?.id||null);
  board=mine?.is_admin?await rpc('forma_cash_admin_board').catch(()=>null):null;render()}
 catch(e){root.innerHTML='<div class="err">No se pudo cargar la caja: '+esc(errText(e))+'</div>';}
}
window.loadCash=refresh;
})();
