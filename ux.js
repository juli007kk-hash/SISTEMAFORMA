// SISTEMA FORMA - UX1: recorridos separados «Nuevo presupuesto» y «Venta rápida», selector de productos con
// búsqueda y favoritos, formulario final según la tarea, cobro combinado, aviso de caja y «siguiente paso».
// Solo presentación: usa el mismo carrito, el mismo motor de precios y las mismas funciones del servidor.
(function(){
'use strict';
const $u=id=>document.getElementById(id);
const uid=()=>session?.user?.id||'';
const MODE={presupuesto:{title:'Nuevo presupuesto',sub:'Elegí los productos y guardá la cotización para enviarla por WhatsApp. No cobra ni manda a producción.',cart:'Presupuesto',btn:'Guardar presupuesto'},
 venta:{title:'Venta rápida',sub:'Escaneá o buscá el producto, revisá el total y cobrá.',cart:'Venta',btn:'Cobrar y confirmar venta'}};
let mode=STORE.get('forma_mode','venta');if(!MODE[mode])mode='venta';
let payEdited=false,shiftState=null;

/* ---------- Modo de trabajo ---------- */
function setMode(m){mode=MODE[m]?m:'venta';STORE.set('forma_mode',mode);applyHome();applyCart()}
window.formaStart=m=>{setMode(m);showSection('home');setTimeout(()=>{if(mode==='venta')window.formaFocusCode?.();else $('searchInput')?.focus()},60)};
window.formaUxAction=k=>{
 if(k==='presupuesto'||k==='venta')return window.formaStart(k);
 if(k==='pendientes'){orderFilter='todos';return showSection('orders')}
 if(k==='entregar'){orderFilter='listo';showSection('orders');return}
 if(k==='continuar'){showSection('home');return setTimeout(()=>window.formaShowDrafts?.(),60)}
 if(k==='caja')return showSection('cash');
};
window.formaOnDrafts=n=>{const d=$u('dashDrafts');if(d)d.textContent=n+' pausado(s) en este equipo';const b=$u('uxDraftsBtn');if(b)b.textContent='Continuar trabajo ('+n+')'};

function applyHome(){
 const sec=$('homeSection');if(!sec)return;const m=MODE[mode];
 const h=sec.querySelector('.hero h1'),sub=sec.querySelector('.hero h1+div');if(h)h.textContent=m.title;if(sub)sub.textContent=m.sub;
 $('searchInput')?.setAttribute('placeholder',mode==='venta'?'Buscar por nombre (o escaneá el código)':'Buscar: impresiones, stickers, fotos, ploteo…');
 const bar=sec.querySelector('.codeBar');if(bar)bar.classList.toggle('hide',mode!=='venta');
 let mb=$u('uxModeBar');
 if(!mb){mb=document.createElement('div');mb.id='uxModeBar';mb.className='uxModeBar';sec.querySelector('.hero')?.prepend(mb)}
 const other=mode==='venta'?'presupuesto':'venta';
 mb.innerHTML='<span class="uxPill">'+esc(m.title)+'</span><button class="btn w" id="uxSwitch">Cambiar a '+esc(MODE[other].title)+'</button><button class="btn w" id="uxDraftsBtn">Continuar trabajo ('+(window.formaDraftCount?.()||0)+')</button>'+
  (cart.length?'<button class="btn w" id="uxNewJob">Pausar el trabajo actual y empezar otro</button>':'');
 $u('uxSwitch').onclick=()=>setMode(other);
 $u('uxDraftsBtn').onclick=()=>window.formaShowDrafts?.();
 if($u('uxNewJob'))$u('uxNewJob').onclick=()=>{window.formaSaveDraft?.();window.formaStartNew?.();applyHome()};
 const cb=$('cartBtn');if(cb)cb.firstChild.textContent=m.cart+' · ';
 renderFavs();
}

/* ---------- Selector: favoritos, más usados y categorías plegadas ---------- */
const favKey=()=>'forma_favs_'+uid(),useKey=()=>'forma_usage_'+uid();
const favs=()=>STORE.get(favKey(),[]);
function toggleFav(id){const f=favs();const i=f.indexOf(id);if(i>=0)f.splice(i,1);else f.unshift(id);STORE.set(favKey(),f.slice(0,24));renderFavs();decorateGrid()}
function renderFavs(){
 const sec=$('homeSection');if(!sec||!prods.length)return;
 let box=$u('uxFavs');if(!box){box=document.createElement('div');box.id='uxFavs';box.className='uxFavs';$('chips').before(box)}
 const use=STORE.get(useKey(),{}),fav=favs().map(id=>prods.find(p=>p.id===id)).filter(Boolean);
 const used=Object.entries(use).sort((a,b)=>b[1]-a[1]).map(([id])=>prods.find(p=>p.id===id)).filter(p=>p&&!fav.includes(p)).slice(0,8);
 const btn=p=>'<button class="uxQuick" data-uxp="'+esc(p.id)+'">'+esc(p.name)+'</button>';
 box.innerHTML=(fav.length?'<div class="uxRowLabel">★ Favoritos</div><div class="uxQuickRow">'+fav.map(btn).join('')+'</div>':'')+
  (used.length?'<div class="uxRowLabel">Más usados</div><div class="uxQuickRow">'+used.map(btn).join('')+'</div>':'')+
  (!fav.length&&!used.length?'<div class="muted">Tocá ☆ en un producto para tenerlo siempre a mano.</div>':'');
 box.querySelectorAll('[data-uxp]').forEach(b=>b.onclick=()=>openProduct(b.dataset.uxp));
 // Categorías como opción secundaria (plegadas).
 const chips=$('chips');if(chips&&!$u('uxCats')){const d=document.createElement('details');d.id='uxCats';d.className='uxCats';d.innerHTML='<summary>Ver por categoría</summary>';chips.before(d);d.appendChild(chips)}
}
function decorateGrid(){const f=favs();$('grid')?.querySelectorAll('.card').forEach(c=>{const b=c.querySelector('[data-p]');if(!b)return;const id=b.dataset.p;let s=c.querySelector('.uxStar');
 if(!s){s=document.createElement('button');s.className='uxStar';s.type='button';s.onclick=e=>{e.stopPropagation();toggleFav(id)};c.querySelector('h3')?.prepend(s)}
 const on=f.includes(id);s.textContent=on?'★':'☆';s.title=on?'Quitar de favoritos':'Agregar a favoritos';s.classList.toggle('on',on);
 // Disponibilidad de los artículos con stock (el control definitivo lo hace el servidor al confirmar).
 const st=window.formaStockFor?.(id,null);let tag=c.querySelector('.uxStock');
 if(st){if(!tag){tag=document.createElement('span');tag.className='uxStock';c.querySelector('h3')?.after(tag)}const n=Number(st.stock);tag.textContent=n>0?'Disponibles: '+n:'Sin stock';tag.classList.toggle('none',n<=0)}else if(tag)tag.remove()})}
let stockAsked=false;
function ensureStockAndCodes(){if(stockAsked||!session?.user?.id)return;stockAsked=true;
 Promise.all([window.formaLoadStock?.(true),window.formaLoadCodes?.()]).then(()=>{decorateGrid();if(search)renderGrid()}).catch(()=>{});setTimeout(()=>{stockAsked=false},60000)}
const origGrid=window.renderGrid;window.renderGrid=function(){origGrid.apply(this,arguments);decorateGrid()};
// Más usados: cuenta cada producto nuevo que entra al carrito.
let seen=new Set((cart||[]).map(i=>i.uid));
const origCart=window.renderCart;window.renderCart=function(){origCart.apply(this,arguments);
 const use=STORE.get(useKey(),{});let changed=false;(cart||[]).forEach(i=>{if(!seen.has(i.uid)){seen.add(i.uid);use[i.product_id]=(use[i.product_id]||0)+1;changed=true}});
 if(changed)STORE.set(useKey(),use);applyHome();if(document.getElementById('cartOverlay')?.classList.contains('open'))applyCart()};

/* ---------- Formulario final según la tarea ---------- */
function fieldOf(id){return $(id)?.closest('.field')}
function buildCart(){
 const modal=$('cartOverlay')?.querySelector('.modal');if(!modal||$u('uxPay'))return;
 // «Más opciones»: entrega, cuotas, urgente (y observaciones en la venta rápida).
 const more=document.createElement('details');more.id='uxMore';more.className='uxMore';more.innerHTML='<summary>Más opciones: entrega, cuotas, urgente, observaciones</summary>';
 const sum=modal.querySelector('.sum');sum.before(more);
 const delRow=$('deliverySelect').closest('.two');more.appendChild(fieldOf('deliverySelect'));more.appendChild(fieldOf('installmentsCheck'));more.appendChild(fieldOf('urgentCheck'));
 delRow.classList.add('hide');                      // medio de pago original: lo maneja el bloque de cobro
 $('paidAmount').closest('.two').classList.add('hide'); // pagado y estado: se calculan según la tarea
 const pay=document.createElement('div');pay.id='uxPay';pay.className='box uxPayBox';
 pay.innerHTML='<div id="uxCashState"></div><b>Cobro</b><div id="uxPayRows"></div><button class="btn w" type="button" id="uxAddPay">+ Agregar otro medio de pago</button><div id="uxPaySum" class="muted"></div>';
 sum.after(pay);
 $u('uxAddPay').onclick=()=>{if($u('uxPayRows').children.length>=3)return;addRow(0);payEdited=true;syncPay()};
 $('deliverySelect').addEventListener('change',()=>{if(Number($('deliverySelect').value)>0)more.open=true});
 // Venta rápida: el cliente es opcional (se registra como «Consumidor final»).
 $('cartOverlay').addEventListener('click',e=>{if(e.target?.id!=='createOrderBtn')return;
  if(mode==='venta'&&!$('customerName').value.trim()){$('customerName').value='Consumidor final';$('customerName').dispatchEvent(new Event('input'))}
  if(mode==='presupuesto'){$('paidAmount').value='0';$('newOrderStatus').value='presupuesto'}else syncPay()},true);
 new MutationObserver(()=>{if($('cartOverlay').classList.contains('open'))applyCart(true)}).observe($('cartOverlay'),{attributes:true,attributeFilter:['class']});
}
function methodOpts(sel){return methods.map(m=>'<option value="'+esc(m.id)+'"'+(m.id===sel?' selected':'')+'>'+esc(m.name)+'</option>').join('')}
function addRow(amount,method){const r=document.createElement('div');r.className='uxPayRow';
 r.innerHTML='<select class="uxPm">'+methodOpts(method||methods.find(m=>m.code==='cash')?.id)+'</select><input class="uxPa" type="number" min="0" step="0.01" value="'+(Number(amount)||'')+'" placeholder="Importe"><button class="x" type="button" title="Quitar">×</button>';
 r.querySelector('.x').onclick=()=>{r.remove();payEdited=true;syncPay()};
 r.querySelectorAll('select,input').forEach(x=>x.addEventListener('input',()=>{payEdited=true;syncPay()}));
 $u('uxPayRows').appendChild(r)}
function rows(){return [...($u('uxPayRows')?.querySelectorAll('.uxPayRow')||[])].map(r=>({payment_method_id:r.querySelector('.uxPm').value,amount:Math.round(Number(r.querySelector('.uxPa').value||0)*100)/100})).filter(x=>x.amount>0)}
window.formaPayParts=()=>mode==='venta'?rows():null;
function canCollect(){const r=profile?.role;if(r==='representative')return true;if(r==='admin')return true;return r==='seller'&&!!profile?.cash_access}
function syncPay(){
 if(mode!=='venta')return;const n=nums(),parts=rows(),paid=parts.reduce((t,x)=>t+x.amount,0),q=cart.some(i=>i.is_quote);
 $('paidAmount').value=String(Math.round(paid*100)/100);if(parts[0])$('paymentSelect').value=parts[0].payment_method_id;
 $('newOrderStatus').value=!q&&n.tot>0&&paid+0.001>=n.dep?'confirmado':'presupuesto';
 const rest=Math.round((n.tot-paid)*100)/100;
 $u('uxPaySum').innerHTML=paid>n.tot+0.001?'<span class="err">El cobro supera el total del pedido.</span>':
  'Cobrás '+money(paid)+' de '+money(n.tot)+(rest>0?' · queda saldo '+money(rest)+(paid+0.001>=n.dep?'':' · <b>la seña mínima es '+money(n.dep)+'</b>'):'');
 const b=$('createOrderBtn');b.textContent=q?'Tiene productos a cotizar: usá Nuevo presupuesto':paid<=0?'Guardar pedido sin cobrar':paid+0.001>=n.tot?'Cobrar y confirmar venta':paid+0.001>=n.dep?'Cobrar seña y confirmar':'Guardar con seña parcial (no se produce)';
 b.disabled=q;persistQuiet()}
function persistQuiet(){$('paidAmount').dispatchEvent(new Event('input'))}
async function cashBanner(){
 const box=$u('uxCashState');if(!box)return;
 if(!canCollect()){box.innerHTML='<div class="notice"><b>No tenés permiso de caja.</b> Podés guardar el pedido sin cobrar; el cobro lo registra quien tiene caja.</div>';$u('uxPayRows').innerHTML='';$u('uxAddPay').classList.add('hide');syncPay();return}
 $u('uxAddPay').classList.remove('hide');
 if(profile?.role==='representative'){box.innerHTML='';return}
 shiftState=await window.formaEnsureShift?.();
 box.innerHTML=shiftState?'':'<div class="notice uxWarn"><b>Tu caja está cerrada.</b> Para cobrar, abrila primero. <button class="btn y" type="button" id="uxOpenCash">Abrir mi caja</button></div>';
 if($u('uxOpenCash'))$u('uxOpenCash').onclick=()=>{closeOv('cartOverlay');showSection('cash')};
}
// Verificación con el precio oficial del servidor (forma_price_quote) antes de guardar: muestra el motivo por renglón.
let checkTimer=null;
function verifyCart(){clearTimeout(checkTimer);checkTimer=setTimeout(async()=>{
 let box=$u('uxPriceCheck');if(!box){box=document.createElement('div');box.id='uxPriceCheck';$('createOrderBtn')?.before(box)}
 if(!cart.length||!navigator.onLine){box.innerHTML='';return}
 try{await ensureSession();const r=await req('/rest/v1/rpc/forma_price_quote',{method:'POST',body:JSON.stringify({p_items:cart.map(i=>({product_id:i.product_id,variant_id:i.variant_id||null,quantity:Number(i.quantity)}))})});
  const bad=[];(r.items||[]).forEach((x,k)=>{const c=cart[k];if(!c)return;if(!x.ok)bad.push(c.product_name+': '+x.error);else if(!x.quote&&!c.is_quote&&Math.abs(Number(x.line_total)-Number(c.line_total||0))>0.01)bad.push(c.product_name+': el precio oficial es '+money(x.line_total)+' (quitalo y volvé a agregarlo)')});
  box.innerHTML=bad.length?'<div class="err"><b>Revisá antes de guardar:</b><br>'+bad.map(esc).join('<br>')+'</div>':'<div class="muted">✓ Precios oficiales verificados con el sistema.</div>'}
 catch{box.innerHTML=''}},250)}
function applyCart(fromOpen){
 const modal=$('cartOverlay')?.querySelector('.modal');if(!modal)return;buildCart();verifyCart();
 const m=MODE[mode],pres=mode==='presupuesto';
 modal.querySelector('.mh h2').textContent=pres?'Guardar presupuesto':'Cobrar venta';
 const nameLabel=fieldOf('customerName')?.querySelector('label');if(nameLabel)nameLabel.textContent=pres?'Cliente *':'Cliente (opcional)';
 const notes=fieldOf('notes'),more=$u('uxMore');
 if(pres){if(notes&&notes.parentElement===more)more.before(notes)}else if(notes&&more&&notes.parentElement!==more)more.appendChild(notes);
 $u('uxPay').classList.toggle('hide',pres);
 const depRow=$('deposit')?.closest('.row');if(depRow)depRow.firstElementChild.textContent=pres?'Seña para confirmar':'Seña mínima para producir';
 $('saveDraftBtn')&&($('saveDraftBtn').textContent='Pausar y atender a otro cliente');
 const b=$('createOrderBtn');
 if(pres){$('paidAmount').value='0';$('newOrderStatus').value='presupuesto';b.disabled=false;b.textContent=cart.some(i=>i.is_quote)?'Guardar presupuesto (con líneas a cotizar)':m.btn}
 else{
  if(fromOpen){const n=nums();if(!$u('uxPayRows').children.length||!payEdited){$u('uxPayRows').innerHTML='';if(canCollect())addRow(n.tot,$('paymentSelect').value)}cashBanner()}
  else if(!payEdited&&$u('uxPayRows').children.length===1){$u('uxPayRows').querySelector('.uxPa').value=String(nums().tot)}
  syncPay()}
}
// Al guardar: mensaje y próximos pasos según la tarea.
const origDone=window.formaOrderDone;
window.formaOrderDone=(ord,p)=>{const pres=p?.order?.status==='presupuesto'&&!(Number(ord.paid_amount)>0);origDone?.(ord,p);payEdited=false;
 const n=$('checkoutMsg');if(!n)return;
 if(mode==='presupuesto'||pres){n.innerHTML='<div class="okmsg"><b>Presupuesto #'+esc(ord.order_number)+' guardado.</b> Está en «Presupuestos»: desde ahí copiás el mensaje para WhatsApp y registrás la respuesta del cliente.</div><div class="actions"><button class="btn y" id="uxGoQuotes">Ir a Presupuestos</button><button class="btn w" id="uxAnother">Nuevo presupuesto</button></div>';
  $u('uxGoQuotes').onclick=()=>{closeOv('cartOverlay');showSection('quotes')};$u('uxAnother').onclick=()=>{closeOv('cartOverlay');window.formaStart('presupuesto')}}
 else{const head=n.querySelector('.okmsg b');if(head)head.textContent=(Number(ord.balance_due)>0?'Pedido #'+ord.order_number+' guardado · saldo '+money(ord.balance_due)+'.':'Venta #'+ord.order_number+' cobrada.');
  const nx=$u('doneNext');if(nx){nx.textContent='Nueva venta';nx.onclick=()=>{n.innerHTML='';closeOv('cartOverlay');window.formaStart('venta')}}}
 applyHome()};

/* ---------- Estado y siguiente paso ---------- */
function step(o){const bal=Number(o.balance_due||0),paid=Number(o.paid_amount||0),dep=Number(o.deposit_required||0);
 switch(o.status){
  case 'presupuesto':case 'esperando_confirmacion':
   if(o.quote_archived_at)return{t:'Presupuesto archivado',n:'Reactivarlo si el cliente vuelve',go:'quotes'};
   if(dep>0&&paid+0.001>=dep)return{t:'Seña cobrada',n:'Enviar a producción (Presupuestos → Habilitar)',go:'quotes'};
   if(paid>0)return{t:'Pedido pendiente de pago',n:'Cobrar el resto de la seña ('+money(dep-paid)+')',go:'quotes',warn:1};
   if(o.quote_accepted_at)return{t:'Pedido pendiente de pago',n:'Cobrar la seña ('+money(dep)+')',go:'quotes',warn:1};
   return o.quote_sent_at?{t:'Esperando respuesta del cliente',n:'Registrar si acepta',go:'quotes'}:{t:'Presupuesto guardado',n:'Enviarlo por WhatsApp',go:'quotes'};
  case 'confirmado':return{t:'Trabajo listo para producir',n:'Producción: empezar el trabajo',go:'production'};
  case 'en_produccion':return{t:'En producción',n:'Producción: marcarlo terminado',go:'production'};
  case 'listo':return bal>0.001?{t:'No se puede entregar: saldo pendiente '+money(bal),n:'Cobrar el saldo',warn:1,pay:1}
   :{t:'Listo para entregar',n:o.delivery_type==='retiro'?'Entregarlo al cliente':'Asignarlo en Entregas',deliver:o.delivery_type==='retiro',go:o.delivery_type==='retiro'?null:'delivery'};
  case 'enviado':return{t:'En reparto',n:'Confirmar la entrega (Entregas)',go:'delivery'};
  case 'entregado':return{t:'Entregado',n:''};
  case 'cancelado':return{t:'Anulado',n:''};
 }return{t:o.status,n:''}}
window.formaNextStepHTML=o=>{const s=step(o);return '<div class="uxNext'+(s.warn?' warn':'')+'"><b>'+esc(s.t)+'</b>'+(s.n?' · Siguiente: '+esc(s.n):'')+'</div>'};
const origExtras=window.formaOrderExtras;
window.formaOrderExtras=async(o,items)=>{await origExtras?.(o,items);const box=$u('orderExtras');if(!box)return;const s=step(o);
 const el=document.createElement('div');el.className='uxNextBox'+(s.warn?' warn':'');
 el.innerHTML='<div><b>'+esc(s.t)+'</b>'+(s.n?'<div>Siguiente: '+esc(s.n)+'</div>':'')+'</div><div class="actions">'+
  (s.deliver?'<button class="btn y" id="uxDeliver">Entregar ahora</button>':'')+(s.pay?'<button class="btn y" id="uxPayBal">Cobrar saldo</button>':'')+
  (s.go?'<button class="btn w" id="uxGo">Ir a '+({quotes:'Presupuestos',production:'Producción',delivery:'Entregas'})[s.go]+'</button>':'')+'</div>';
 $('orderDetail').prepend(el);
 if($u('uxDeliver'))$u('uxDeliver').onclick=()=>{if(confirm('¿Entregar el pedido #'+o.order_number+' al cliente?'))updateOrderStatus(o.id,'entregado',o)};
 if($u('uxPayBal'))$u('uxPayBal').onclick=()=>{const i=$('detailPayment');if(i){i.value=String(o.balance_due);i.focus();i.scrollIntoView({block:'center'})}};
 if($u('uxGo'))$u('uxGo').onclick=()=>{closeOv('orderOverlay');showSection(s.go)}};

/* ---------- Ayuda breve en Pedidos, Producción y Entregas ---------- */
const HINT={orders:'Cada pedido muestra su estado y el siguiente paso. Tocá uno para cobrar, entregar o ver el detalle.',
 production:'Para cada trabajo: «En producción» al empezar y «Terminado» al finalizar. Cuando todos los trabajos del pedido están terminados, el pedido pasa a «Listo para entregar».',
 delivery:'Asigná el reparto, marcá «En camino» al salir y «Entregado» con el nombre de quien recibió. Con saldo pendiente no se puede entregar.'};
const origShow=window.showSection;window.showSection=function(s){origShow.apply(this,arguments);
 let h=$u('uxHint');if(!h){h=document.createElement('div');h.id='uxHint';h.className='uxHint'}
 const sec=$(s+'Section');if(HINT[s]&&sec){sec.before(h);h.textContent=HINT[s];h.classList.remove('hide')}else h.classList.add('hide');
 if(s==='home'){applyHome();ensureStockAndCodes()}};

/* ---------- Navegación ---------- */
function initNav(){const hb=$('homeBtn');if(hb){hb.textContent='Venta rápida';hb.onclick=()=>window.formaStart('venta')}
 const db=$('dashBtn');if(db)db.textContent='Inicio'}
function init(){initNav();buildCart();applyHome();
 // El catálogo llega después del inicio de sesión: se completan favoritos y estrellas cuando hay productos.
 let tries=0;const t=setInterval(()=>{if(prods.length||++tries>40){clearInterval(t);applyHome();decorateGrid()}},500)}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();
})();
