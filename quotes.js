// SISTEMA FORMA - Bandeja de presupuestos: consultas cotizadas que todavía no son pedidos.
// Un presupuesto no es venta, no toca la caja ni entra a producción hasta que se registra el cobro verificado del anticipo.
(function(){
'use strict';
const $q=id=>document.getElementById(id);
const LABELS={en_preparacion:'En preparación',enviado:'Enviado',esperando_confirmacion:'Esperando confirmación',
 confirmado_pendiente_pago:'Confirmado · pendiente de pago',vencido:'Vencido · recotizar',archivado:'Archivado'};
const TONE={en_preparacion:'',enviado:'',esperando_confirmacion:'',confirmado_pendiente_pago:'warn',vencido:'bad',archivado:'muted'};
let data=null,archived=false,filter='todos',term='',busy=false,timer=null;
const fecha=s=>s?new Date(s).toLocaleString('es-AR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit',hour12:false}):'';
function errText(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}
 return isNetworkFailure(e)?'Sin conexión: no se pudo completar. Reintentá al volver la señal.':m.replace(/^[A-Z_]+:\s*/,'')}
function note(t,err){const n=$q('quotesMsg');if(n)msg(n,t,err?'err':'okmsg')}
async function rpc(name,body){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(body||{})})}
function message(q){
 const lines=['SOMOS FORMA · Presupuesto #'+q.order_number,'Cliente: '+(q.customer_name||''),''];
 (q.items||[]).forEach(i=>lines.push('• '+i.name+' × '+Number(i.quantity).toLocaleString('es-AR')+(i.is_quote?' · a cotizar':' · '+money(i.line_total))));
 if(Number(q.delivery_amount)>0)lines.push('• Envío · '+money(q.delivery_amount));
 if(Number(q.surcharge_amount)>0)lines.push('• Recargo · '+money(q.surcharge_amount));
 lines.push('','Total: '+money(q.total),'Para confirmar el trabajo: '+money(q.deposit_required)+(Number(q.deposit_required)<Number(q.total)?' de anticipo':''));
 if(q.valid_until&&q.sent_at)lines.push('Válido hasta: '+fecha(q.valid_until));
 return lines.join('\n');
}
function card(q){
 const paid=Number(q.paid_amount||0),dep=Number(q.deposit_required||0),ready=paid+0.001>=dep,a=q.label==='archivado';
 const phone=waPhone(q.customer_phone||'');
 const b=(act,txt,cls)=>'<button class="btn '+(cls||'w')+'" data-qa="'+act+'" data-q="'+esc(q.id)+'">'+txt+'</button>';
 const pending=(q.items||[]).some(i=>i.is_quote);
 const acts=[b('open',pending&&!a?'Abrir y cotizar':'Abrir',pending&&!a?'y':'w'),b('copy','Copiar mensaje')];
 if(phone&&!a)acts.push(b('wa','WhatsApp'));
 if(!a&&!pending){
  if(q.label!=='vencido'||paid>0)acts.push(b('sent',q.sent_at?'Marcar reenviado':'Marcar enviado'));
  if(!q.accepted_at&&(q.label!=='vencido'||paid>0))acts.push(b('accepted','Cliente aceptó'));
  if(q.label==='vencido'&&paid===0)acts.push(b('requote','Recotizar','y'));
  if(ready)acts.push(b('confirm','Habilitar para producción','y'));
 }
 if(!a){
  if(paid===0)acts.push(b('archive','Archivar','bad'));
 }else acts.push(b('reactivate','Reactivar','y'));
 const pay=!a&&Number(q.balance_due)>0?'<div class="quotePay"><input type="number" min="0" step="0.01" data-qpay="'+esc(q.id)+'" placeholder="Cobro verificado (máx. '+money(q.balance_due)+')">'+
  '<select data-qmethod="'+esc(q.id)+'">'+methods.map(m=>'<option value="'+esc(m.id)+'">'+esc(m.name)+'</option>').join('')+'</select>'+b('pay','Registrar cobro')+'</div>':'';
 const venc=q.label==='archivado'?'Archivado '+fecha(q.archived_at):(new Date(q.valid_until)<new Date()?'Venció ':'Vence ')+fecha(q.valid_until);
 return '<div class="box quote" data-quote="'+esc(q.id)+'"><div class="row" style="align-items:flex-start;flex-wrap:wrap;gap:8px"><div><b>#'+esc(q.order_number)+' · '+esc(q.customer_name||'Cliente')+'</b>'+
  '<div class="muted">'+esc(q.customer_phone||'Sin teléfono')+' · '+fecha(q.created_at)+' · '+esc(venc)+'</div></div>'+
  '<div style="text-align:right"><b>'+money(q.total)+'</b><div><span class="quoteTag '+(TONE[q.label]||'')+'">'+esc(LABELS[q.label]||q.label)+'</span></div></div></div>'+
  (pending&&!a?'<div class="notice" style="margin:6px 0">Tiene líneas <b>a cotizar</b>: abrilo y cargá su importe antes de enviarlo o confirmarlo.</div>':'')+
  '<div class="muted" style="margin:6px 0">Anticipo exigido '+money(dep)+' · cobrado '+money(paid)+(ready&&paid>0&&!pending?' · <b>listo para habilitar</b>':'')+'</div>'+
  pay+'<div class="actions">'+acts.join('')+'</div></div>';
}
function render(){
 const root=$q('quotesSection');if(!root)return;
 const all=data?.quotes||[],counts={};all.forEach(q=>counts[q.label]=(counts[q.label]||0)+1);
 const list=filter==='todos'?all:all.filter(q=>q.label===filter);
 const chips=archived?'':'<div class="tabs">'+[['todos','Todos',all.length],...Object.keys(LABELS).filter(k=>k!=='archivado').map(k=>[k,LABELS[k],counts[k]||0])]
  .map(([k,t,n])=>'<button class="tab '+(filter===k?'on':'')+'" data-qf="'+k+'">'+esc(t)+' ('+n+')</button>').join('')+'</div>';
 const admin=profile?.role==='admin'?'<span class="quoteValidity">Validez <input id="quoteHours" type="number" min="1" max="720" value="'+Number(data?.hours||48)+'"> h <button class="btn w" id="quoteHoursSave">Guardar</button></span>':
  '<span class="muted">Validez: '+Number(data?.hours||48)+' h</span>';
 root.innerHTML='<div class="row" style="flex-wrap:wrap;gap:8px"><h2>Presupuestos</h2><div class="actions"><button class="btn y" id="quotesNew">+ Nuevo presupuesto</button>'+admin+'<button class="btn w" id="quotesRefresh">Actualizar</button></div></div>'+
  '<div class="muted">Las consultas cotizadas esperan acá. No son ventas, no tocan la caja ni entran a producción hasta registrar el cobro verificado de la seña.</div>'+
  '<div class="search" style="margin:10px 0"><input id="quotesSearch" placeholder="Buscar por nombre o teléfono" value="'+esc(term)+'"></div>'+
  '<div class="tabs"><button class="tab '+(!archived?'on':'')+'" data-qarch="0">Pendientes ('+Number(data?.counts?.open||0)+')</button><button class="tab '+(archived?'on':'')+'" data-qarch="1">Archivados ('+Number(data?.counts?.archived||0)+')</button></div>'+
  chips+'<div id="quotesMsg"></div>'+(list.length?list.map(card).join(''):'<div class="notice">'+(term?'Sin resultados para la búsqueda.':archived?'No hay presupuestos archivados.':'No hay presupuestos pendientes. Tocá «+ Nuevo presupuesto» para cotizar una consulta.')+'</div>');
 bind(root);
}
function bind(root){
 $q('quotesRefresh').onclick=refresh;
 $q('quotesNew').onclick=()=>window.formaStart?.('presupuesto');
 const s=$q('quotesSearch');s.oninput=()=>{term=s.value;clearTimeout(timer);timer=setTimeout(()=>refresh().then(()=>{const n=$q('quotesSearch');if(n){n.focus();n.setSelectionRange(n.value.length,n.value.length)}}),350)};
 if($q('quoteHoursSave'))$q('quoteHoursSave').onclick=async()=>{const h=Number($q('quoteHours').value);
  try{await rpc('forma_admin_set_quote_validity',{p_hours:h});await refresh();note('Validez actualizada a '+h+' horas para los próximos envíos.')}catch(e){note(errText(e),true)}};
 root.querySelectorAll('[data-qarch]').forEach(b=>b.onclick=()=>{archived=b.dataset.qarch==='1';filter='todos';refresh()});
 root.querySelectorAll('[data-qf]').forEach(b=>b.onclick=()=>{filter=b.dataset.qf;render()});
 root.querySelectorAll('[data-qa]').forEach(b=>b.onclick=()=>act(b.dataset.qa,(data?.quotes||[]).find(q=>q.id===b.dataset.q),b));
}
async function copy(text){try{await navigator.clipboard.writeText(text);return true}catch{const t=document.createElement('textarea');t.value=text;document.body.appendChild(t);t.select();let ok=false;try{ok=document.execCommand('copy')}catch{}t.remove();return ok}}
const CONFIRM={archive:'¿Archivar este presupuesto? No se borra: se puede reactivar después.',
 requote:'¿Recotizar con los precios oficiales vigentes? El importe se recalcula y vuelve a «En preparación».',
 confirm:'¿Habilitar para producción? El anticipo ya está cobrado y verificado.',
 accepted:'¿Registrar que el cliente aceptó? Sin el cobro verificado del anticipo no pasa a producción.'};
async function act(action,q,btn){
 if(!q||busy)return;
 if(action==='open')return openOrder(q.id);
 if(action==='copy')return note(await copy(message(q))?'Mensaje copiado. Pegalo en WhatsApp.':'No se pudo copiar automáticamente.',false);
 if(action==='wa'){window.open('https://wa.me/'+waPhone(q.customer_phone)+'?text='+encodeURIComponent(message(q)),'_blank');return}
 if(action==='pay')return pay(q,btn);
 if(CONFIRM[action]&&!confirm(CONFIRM[action]))return;
 busy=true;btn.disabled=true;
 try{const r=await rpc('forma_quote_action',{p_order_id:q.id,p_action:action});await refresh();
  note(action==='reactivate'&&r?.needs_requote?'Reactivado. Venció la validez: recotizalo antes de confirmar.':
   action==='accepted'?(r?.status==='confirmado'?'Aceptado y habilitado para producción (el anticipo ya estaba cobrado).':'Aceptación registrada. Queda pendiente del cobro del anticipo.'):
   action==='confirm'?'Pedido habilitado para producción.':action==='requote'?'Recotizado: nuevo total '+money(r?.total)+'.':
   action==='archive'?'Presupuesto archivado.':action==='sent'?'Marcado como enviado.':'Listo.',false)}
 catch(e){note(errText(e),true);btn.disabled=false}finally{busy=false}
}
async function pay(q,btn){
 const amount=Number(document.querySelector('[data-qpay="'+q.id+'"]').value||0),method=document.querySelector('[data-qmethod="'+q.id+'"]').value;
 if(!Number.isFinite(amount)||amount<=0||Math.round(amount*100)!==amount*100)return note('Ingresá un importe válido con hasta dos decimales.',true);
 if(amount>Number(q.balance_due)+0.001)return note('El cobro no puede superar el saldo.',true);
 const code=methods.find(m=>m.id===method)?.code;
 if(['transfer','qr'].includes(code)?!window.formaConfirmVerified(method,amount):!confirm('¿Verificaste que el pago de '+money(amount)+' está acreditado? No registres cobros solo porque el cliente avisó que transfirió.'))return;
 const key='forma_payment_retry_'+q.id+'_'+method+'_'+amount;let id=STORE.get(key);if(!id){id=crypto.randomUUID();STORE.set(key,id)}
 busy=true;btn.disabled=true;
 try{await rpc('forma_register_payment',{p_order_id:q.id,p_method_id:method,p_amount:amount,p_request_id:id});STORE.del(key);
  const paid=Number(q.paid_amount)+amount,ready=paid+0.001>=Number(q.deposit_required);await refresh();
  note('Cobro registrado.'+(ready?(q.accepted_at?' El anticipo está completo: ya podés habilitarlo para producción.':' Anticipo completo: registrá la aceptación del cliente para habilitarlo.'):' Falta '+money(Number(q.deposit_required)-paid)+' para el anticipo.'),false)}
 catch(e){if(/CAJA_(NO_ABIERTA|CERRADA)/.test(String(e?.message||e)))STORE.del(key);
  note('No se pudo registrar el cobro: '+errText(e)+(/CAJA_/.test(String(e?.message||e))?' (Caja → Abrir mi caja).':'. No lo cargues de nuevo: reintentá para comprobarlo.'),true);btn.disabled=false}finally{busy=false}
}
async function refresh(){
 const root=$q('quotesSection');if(!root)return;
 if(!data)root.innerHTML='<div class="notice">Cargando presupuestos…</div>';
 try{data=await rpc('forma_quotes_inbox',{p_search:term||null,p_archived:archived});render()}
 catch(e){root.innerHTML='<div class="err">No se pudieron cargar los presupuestos: '+esc(errText(e))+'</div><button class="btn w" id="quotesRefresh">Reintentar</button>';$q('quotesRefresh').onclick=refresh}
}
window.loadQuotes=refresh;
})();
