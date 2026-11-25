// SISTEMA FORMA - Operación de mostrador: venta rápida por código o escáner, clientes frecuentes, borradores,
// tickets (comercial y orden de producción) y vínculo de códigos existentes. Usa el catálogo, precios y funciones actuales.
(function(){
'use strict';
const $o=id=>document.getElementById(id);
const fecha=s=>new Date(s||Date.now()).toLocaleString('es-AR',{day:'2-digit',month:'2-digit',year:'2-digit',hour:'2-digit',minute:'2-digit',hour12:false});
const KEYLABEL={faz:'Faz',color:'Color',tamano:'Tamaño',tipo:'Tipo',formato:'Formato',gramaje:'Gramaje',distancia:'Distancia',cantidad:'Unidades',hojas:'Hojas',
 archivos:'Archivos',paginas_por_archivo:'Páginas por archivo',juegos:'Juegos',caras:'Caras',hojas_fisicas:'Hojas físicas',documento_continuo:'Documento continuo',stickers_por_plancha:'Stickers por plancha',
 trabajo:'Trabajo',parte:'Parte',copias:'Copias',paginas_por_copia:'Páginas por copia',hojas_por_copia:'Hojas por copia',copia:'Copia'};
// Las claves que empiezan con «_» son datos internos del puesto de venta (para editar el trabajo): no se imprimen.
function confText(c){return Object.entries(c||{}).filter(([k,v])=>!k.startsWith('_')&&v!==null&&v!==''&&v!==undefined&&typeof v!=='object').map(([k,v])=>(KEYLABEL[k]||k)+': '+v).join(' · ')}
window.formaConfText=confText;
function errText(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}return isNetworkFailure(e)?'Sin conexión.':m.replace(/^[A-Z_]+:\s*/,'')}
async function rpc(name,body){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(body||{})})}
const uid=()=>session?.user?.id||'';

/* ---------- Códigos y venta rápida ---------- */
let codes=null;
async function loadCodes(force){if(codes&&!force)return codes;try{codes=await req('/rest/v1/forma_product_codes?select=code,product_id,variant_id&active=eq.true');STORE.set('forma_codes_cache',codes)}catch{codes=STORE.get('forma_codes_cache',[])}return codes}
// Búsqueda exacta: código vinculado (por ejemplo, de barras) → código de variante → código maestro del producto.
async function findCode(raw){const c=String(raw||'').trim();if(!c)return null;await loadCodes();
 const link=(codes||[]).find(x=>x.code===c);if(link){const p=prods.find(x=>x.id===link.product_id);const v=link.variant_id?vars.find(x=>x.id===link.variant_id):null;if(p&&(!link.variant_id||v))return{p,v}}
 const v=vars.find(x=>x.code===c);if(v){const p=prods.find(x=>x.id===v.product_id);if(p)return{p,v}}
 const p=prods.find(x=>x.master_code===c);return p?{p,v:null}:null}
window.formaFindCode=findCode;
// Para la búsqueda general y la disponibilidad en las tarjetas.
window.formaCodes=()=>codes||STORE.get('forma_codes_cache',[]);window.formaLoadCodes=()=>loadCodes();
function quickAddable(p,v){if(p.pricing_type==='quote'||isPrint(p)||['encuadernado-espiral','wire-o'].includes(p.slug))return false;
 const vv=vars.filter(x=>x.product_id===p.id);if(!vv.length)return p.base_price!=null;return !!v&&v.min_qty==null&&v.max_qty==null&&packQty(v.attributes)==null&&v.attributes?.tipo!=='adicional agua'}
function presetFrom(v){const a={...(v?.attributes||{})};delete a.tramo;return a}
function addOrIncrement(p,v){const a=presetFrom(v);const same=cart.find(i=>i.product_id===p.id&&(i.variant_id||null)===(v?.id||null)&&!i.notes&&!i.configuration?.caras);
 if(same){const q=Number(same.quantity)+1,s=priceLine(p,a,q);Object.assign(same,{quantity:q,unit_price:s.quote?null:s.price,line_total:s.quote?null:s.total,is_quote:!!s.quote,product_code:s.code})}
 else{const s=priceLine(p,a,1);cart.push(cartLine(p,s,a,1,null))}
 STORE.set('forma_cart',cart);renderCart();
 // Aviso de stock (el control definitivo lo hace el servidor al confirmar la venta).
 loadStock().then(()=>{const s=stockFor(p.id,v?.id||null);if(!s){toast('Agregado: '+p.name+(v?' · '+v.name:''));return}
  const pedido=cart.filter(i=>i.product_id===p.id).reduce((t,i)=>t+Number(i.quantity),0)*Number(s.units_per_sale);
  toast('Agregado: '+p.name+' · stock '+Number(s.stock)+(pedido>Number(s.stock)?' · NO ALCANZA para '+pedido:''),pedido>Number(s.stock))})}
async function lookup(){const inp=$o('codeInput'),c=inp.value.trim();if(!c)return;inp.value='';
 const hit=await findCode(c);
 if(!hit){search=c.toLowerCase();$('searchInput').value=c;renderGrid();toast('No hay un código exacto «'+c+'». Se muestran resultados por nombre.',true);return}
 if(quickAddable(hit.p,hit.v))return addOrIncrement(hit.p,hit.v);
 openProduct(hit.p.id,presetFrom(hit.v),hit.v?.min_qty||packQty(hit.v?.attributes)||null)}
function toast(t,warn){const n=$o('opToast');if(!n)return;n.className='opToast '+(warn?'warn':'ok');n.innerHTML=esc(t)+(cart.length?' · Pedido '+money(cart.reduce((s,i)=>s+Number(i.line_total||0),0))+' <button class="btn w" id="opToastCart">Ver pedido ('+cart.length+')</button>':'');
 if($o('opToastCart'))$o('opToastCart').onclick=openCart;clearTimeout(toast.t);toast.t=setTimeout(()=>{n.className='opToast hide'},6000)}
window.formaAfterAdd=()=>{toast('Producto agregado');focusCode()};
function focusCode(){const i=$o('codeInput');if(i&&!$('homeSection').classList.contains('hide')&&!document.querySelector('.ov.open'))i.focus()}
// Escáner tipo teclado: si se escribe con la Nueva venta a la vista y sin otro campo activo, va al campo de código.
document.addEventListener('keydown',e=>{const home=$('homeSection');if(!home||home.classList.contains('hide')||document.querySelector('.ov.open'))return;
 const t=e.target;if(t&&(t.tagName==='INPUT'||t.tagName==='TEXTAREA'||t.tagName==='SELECT'||t.isContentEditable))return;
 if(e.ctrlKey||e.metaKey||e.altKey)return;const i=$o('codeInput');if(!i)return;
 if(e.key.length===1){i.focus();i.value+=e.key;e.preventDefault()}else if(e.key==='Enter'&&i.value){e.preventDefault();lookup()}});

/* ---------- Borradores y operación interrumpida ---------- */
const FORM=['customerName','customerPhone','customerInstagram','customerEmail','customerAddress','notes','paidAmount','newOrderStatus','deliverySelect'];
function readForm(){const f={};FORM.forEach(id=>{if($(id))f[id]=$(id).value});f.urgent=!!$('urgentCheck')?.checked;f.installments=!!$('installmentsCheck')?.checked;return f}
function writeForm(f){FORM.forEach(id=>{if($(id)&&f&&f[id]!==undefined)$(id).value=f[id]});if($('urgentCheck'))$('urgentCheck').checked=!!f?.urgent;if($('installmentsCheck'))$('installmentsCheck').checked=!!f?.installments;checkout()}
function clearForm(){writeForm({customerName:'',customerPhone:'',customerInstagram:'',customerEmail:'',customerAddress:'',notes:'',paidAmount:'0',newOrderStatus:'presupuesto',deliverySelect:'0',urgent:false,installments:false});setCustomer(null)}
function drafts(){return STORE.get('forma_drafts',[]).filter(d=>d.actor_id===uid())}
function saveDrafts(list){const others=STORE.get('forma_drafts',[]).filter(d=>d.actor_id!==uid());STORE.set('forma_drafts',[...others,...list])}
function saveDraft(){if(!cart.length)return false;const f=readForm();const list=drafts();list.unshift({id:crypto.randomUUID(),actor_id:uid(),saved_at:new Date().toISOString(),cart,form:f,customer:window.formaCustomer||null,
 label:(f.customerName||'Sin cliente')+' · '+money(cart.reduce((s,i)=>s+Number(i.line_total||0),0))});saveDrafts(list.slice(0,30));return true}
function startNew(){cart=[];STORE.set('forma_cart',cart);renderCart();clearForm();STORE.del('forma_checkout_form');renderDraftCount()}
function renderDraftCount(){const n=drafts().length;if($o('draftsBtn'))$o('draftsBtn').textContent='Continuar trabajo ('+n+')';window.formaOnDrafts?.(n)}
window.formaSaveDraft=saveDraft;window.formaStartNew=startNew;window.formaDraftCount=()=>drafts().length;window.formaFocusCode=()=>focusCode();
window.formaShowDrafts=()=>{const b=$o('draftsBox');if(b)b.classList.add('hide');showDrafts()};
function showDrafts(){const box=$o('draftsBox');if(!box)return;const list=drafts();box.classList.toggle('hide');if(box.classList.contains('hide'))return;
 box.innerHTML='<b>Trabajos pausados en este equipo</b><div class="muted">Solo existen en esta computadora. Los presupuestos guardados están en «Presupuestos».</div>'+(list.length?list.map(d=>'<div class="row draftRow"><span>'+esc(d.label)+'<small class="muted"> · '+fecha(d.saved_at)+' · '+d.cart.length+' producto(s)</small></span><span><button class="btn y" data-dr="'+esc(d.id)+'">Recuperar</button> <button class="btn bad" data-dd="'+esc(d.id)+'">Eliminar</button></span></div>').join(''):'<div class="muted">No hay borradores.</div>');
 box.querySelectorAll('[data-dr]').forEach(b=>b.onclick=()=>{const all=drafts(),d=all.find(x=>x.id===b.dataset.dr);if(!d)return;
  if(cart.length)saveDraft();saveDrafts(drafts().filter(x=>x.id!==d.id));cart=d.cart;STORE.set('forma_cart',cart);renderCart();writeForm(d.form);setCustomer(d.customer);box.classList.add('hide');renderDraftCount();openCart()});
 box.querySelectorAll('[data-dd]').forEach(b=>b.onclick=()=>{if(!confirm('¿Eliminar este borrador?'))return;saveDrafts(drafts().filter(x=>x.id!==b.dataset.dd));box.classList.add('hide');showDrafts();renderDraftCount()})}

/* ---------- Clientes frecuentes ---------- */
window.formaCustomer=null;
function phoneKey(p){let d=String(p||'').replace(/\D/g,'').replace(/^(00)?(54)?9?0?/,'');return d.slice(-10)}
function setCustomer(c){window.formaCustomer=c||null;const s=$o('custSelected');if(!s)return;
 if(!c){s.innerHTML='';return}
 s.innerHTML='<div class="custChip"><span><b>'+esc(c.full_name)+'</b> · '+esc(c.phone||'sin teléfono')+(c.orders_count!=null?' · '+Number(c.orders_count)+' compra(s)':'')+(c.last_order_at?' · última '+fecha(c.last_order_at):'')+'</span><span><button class="btn w" id="custHistBtn">Historial</button> <button class="x" id="custClear" title="Quitar">×</button></span></div><div id="custHist"></div>';
 $o('custClear').onclick=()=>setCustomer(null);$o('custHistBtn').onclick=()=>showHistory(c)}
function pickCustomer(c){setCustomer(c);$('customerName').value=c.full_name||'';$('customerPhone').value=c.phone||'';$('customerInstagram').value=c.instagram||'';$('customerEmail').value=c.email||'';$('customerAddress').value=c.address||'';
 $o('custResults').innerHTML='';$o('custSearch').value='';persistForm()}
let st=null;
async function searchCustomers(q,target){if(!navigator.onLine)return [];try{return await rpc('forma_customer_search',{p_q:q})}catch(e){if(target)target.innerHTML='<div class="muted">'+esc(errText(e))+'</div>';return []}}
function renderResults(list){const r=$o('custResults');r.innerHTML=list.length?list.map((c,i)=>'<button class="custRow" data-ci="'+i+'"><b>'+esc(c.full_name)+'</b> <span class="muted">'+esc(c.phone||'')+' · '+Number(c.orders_count||0)+' compra(s)'+(c.last_order_at?' · '+fecha(c.last_order_at):'')+'</span></button>').join(''):'<div class="muted">Sin coincidencias: se registrará como cliente nuevo.</div>';
 r.querySelectorAll('[data-ci]').forEach(b=>b.onclick=()=>pickCustomer(list[Number(b.dataset.ci)]))}
async function showHistory(c){const h=$o('custHist');h.innerHTML='<div class="muted">Cargando historial…</div>';
 try{const list=await rpc('forma_customer_history',{p_customer_id:c.id});
  h.innerHTML=list.length?list.map((o,i)=>'<div class="histRow"><div class="row"><span><b>#'+esc(o.order_number)+'</b> · '+fecha(o.created_at)+' · '+esc(String(o.status).replaceAll('_',' '))+'</span><span>'+money(o.total)+' <button class="btn y" data-rep="'+i+'">Repetir</button></span></div><div class="muted">'+(o.items||[]).map(x=>esc(x.product_name)+' × '+Number(x.quantity)+(confText(x.configuration)?' ('+esc(confText(x.configuration))+')':'')).join(' · ')+'</div></div>').join(''):'<div class="muted">Sin compras anteriores.</div>';
  h.querySelectorAll('[data-rep]').forEach(b=>b.onclick=()=>repeat(list[Number(b.dataset.rep)]))}
 catch(e){h.innerHTML='<div class="err">'+esc(errText(e))+'</div>'}}
// Repite productos y características con los precios oficiales VIGENTES (no los de la compra anterior).
function repeat(o){let added=0;const skipped=[];
 (o.items||[]).forEach(it=>{const p=prods.find(x=>x.id===it.product_id);if(!p){skipped.push(it.product_name);return}
  const keys=new Set(vars.filter(v=>v.product_id===p.id).flatMap(v=>Object.keys(v.attributes||{})));const a={};Object.entries(it.configuration||{}).forEach(([k,v])=>{if(keys.has(k)&&k!=='tramo')a[k]=v});
  const extra={};['archivos','paginas_por_archivo','juegos','caras','hojas_fisicas','documento_continuo','stickers_por_plancha'].forEach(k=>{if(it.configuration?.[k]!=null)extra[k]=it.configuration[k]});
  const q=Number(it.quantity)||1,s=priceLine(p,a,q);cart.push(cartLine(p,s,{...a,...extra},q,it.notes||null));added++});
 STORE.set('forma_cart',cart);renderCart();
 msg($('checkoutMsg'),added+' producto(s) agregados con los precios vigentes.'+(skipped.length?' No disponibles: '+skipped.join(', ')+'.':''),skipped.length?'notice':'okmsg')}

/* ---------- Tickets ---------- */
function width(){return STORE.get('forma_ticket_width',80)}
// Se imprime desde un marco oculto de la misma pantalla, no desde una ventana emergente: el diálogo de impresión queda a la vista
// sobre el puesto (la ventana emergente podía quedar detrás y dejar el puesto congelado) y cancelarlo o no tener impresora no bloquea nada.
// Imprimir no toca el pedido, el cobro ni el stock: se puede reimprimir desde «Pedidos».
function printDoc(title,body){document.getElementById('formaPrintFrame')?.remove();
 const mm=width(),html='<!doctype html><html><head><meta charset="utf-8"><title>'+esc(title)+'</title><style>@page{size:'+mm+'mm auto;margin:3mm}*{box-sizing:border-box}body{width:'+(mm-6)+'mm;margin:0;font:12px/1.35 Arial,Helvetica,sans-serif;color:#000}h1{font-size:16px;margin:0;text-align:center}h2{font-size:22px;margin:4px 0;text-align:center}.c{text-align:center}.r{display:flex;justify-content:space-between;gap:6px}.r b{white-space:nowrap}.l{border-top:1px dashed #000;margin:6px 0}.big{font-size:15px;font-weight:700}.it{margin:5px 0}.sm{font-size:11px}.box{border:1px solid #000;padding:4px;margin:4px 0}.u{font-weight:700;border:2px solid #000;text-align:center;padding:2px}</style></head><body>'+body+'</body></html>';
 const f=document.createElement('iframe');f.id='formaPrintFrame';f.title=title;f.setAttribute('aria-hidden','true');f.style.cssText='position:fixed;right:0;bottom:0;width:0;height:0;border:0';
 const end=()=>setTimeout(()=>{if(f.isConnected)f.remove()},1000);
 f.onload=()=>{try{const w=f.contentWindow;w.onafterprint=end;w.focus();w.print()}catch(e){f.remove();alert('No se pudo abrir la impresión. La operación ya quedó registrada: podés reimprimir el ticket desde «Pedidos».')}};
 f.srcdoc=html;document.body.appendChild(f)}
// Cantidad visible: en los productos que se cobran por medida (espiral, wire-o) la cantidad son las hojas de UN trabajo.
function qtyText(i){const p=prods.find(x=>x.id===i.product_id);return p&&isMeasure(p)?'1 ('+Number(i.quantity)+' hojas)':String(Number(i.quantity))}
function ticketHTML(o,items,pays){
 const rows=(items||[]).map(i=>'<div class="it"><div class="r"><span>'+esc(i.product_name)+' × '+esc(qtyText(i))+'</span><b>'+(i.is_quote?'A cotizar':money(i.line_total))+'</b></div>'+(confText(i.configuration)?'<div class="sm">'+esc(confText(i.configuration))+'</div>':'')+'</div>').join('');
 const p=(pays||[]).map(x=>'<div class="r sm"><span>'+esc(x.payment_methods?.name||x.method||'Pago')+(x.paid_at?' · '+fecha(x.paid_at):'')+'</span><b>'+money(x.amount)+'</b></div>').join('');
 return '<h1>SOMOS FORMA</h1><div class="c sm">'+fecha(o.created_at)+'</div><div class="l"></div><div class="big">Pedido #'+esc(o.order_number)+'</div><div>Cliente: '+esc(o.customers?.full_name||'')+'</div>'+(o.customers?.phone?'<div class="sm">Tel.: '+esc(o.customers.phone)+'</div>':'')+
  '<div class="l"></div>'+rows+'<div class="l"></div>'+(Number(o.delivery_amount)>0?'<div class="r"><span>Envío</span><b>'+money(o.delivery_amount)+'</b></div>':'')+(Number(o.surcharge_amount)>0?'<div class="r"><span>Recargo cuotas</span><b>'+money(o.surcharge_amount)+'</b></div>':'')+
  '<div class="r big"><span>TOTAL</span><b>'+money(o.total)+'</b></div><div class="r"><span>Pagado</span><b>'+money(o.paid_amount)+'</b></div><div class="r big"><span>SALDO</span><b>'+money(o.balance_due)+'</b></div>'+(p?'<div class="l"></div>'+p:'')+
  '<div class="l"></div><div class="c sm">Estado: '+esc(String(o.status||'').replaceAll('_',' '))+(o.status==='presupuesto'?' · No es comprobante de pago':'')+'</div><div class="c sm">Gracias por elegirnos</div>'}
function workOrderHTML(o,items){
 const ent=o.delivery_type==='delivery'?'ENVÍO'+(o.customers?.address?' · '+esc(o.customers.address):''):o.delivery_type?'RETIRO EN EL LOCAL':'';
 const rows=(items||[]).map((i,n)=>'<div class="box"><div class="big">'+(n+1)+'. '+esc(i.product_name)+'</div><div class="r"><span>Cantidad</span><b>'+esc(qtyText(i))+'</b></div>'+(i.product_code?'<div class="sm">Código '+esc(i.product_code)+'</div>':'')+(confText(i.configuration)?'<div>'+esc(confText(i.configuration))+'</div>':'')+(i.notes?'<div><b>Indicaciones:</b> '+esc(i.notes)+'</div>':'')+'</div>').join('');
 return '<div class="c sm">SOMOS FORMA · ORDEN DE PRODUCCIÓN</div><h2>#'+esc(o.order_number)+'</h2>'+(o.urgent||String(o.notes||'').includes('[URGENTE]')?'<div class="u">URGENTE</div>':'')+
  '<div class="big">'+esc(o.customers?.full_name||'')+'</div>'+(o.customers?.phone?'<div>'+esc(o.customers.phone)+'</div>':'')+'<div class="sm">Ingreso: '+fecha(o.created_at)+'</div>'+(ent?'<div><b>'+ent+'</b></div>':'')+
  '<div class="l"></div>'+rows+(o.notes?'<div class="l"></div><div><b>Observaciones:</b> '+esc(String(o.notes).replace('[URGENTE]','').trim())+'</div>':'')+
  '<div class="l"></div><div class="sm">☐ Producido   ☐ Controlado   ☐ Entregado</div><div class="c sm">Acompaña al trabajo terminado</div>'}
window.formaPrintTicket=(o,items,pays)=>printDoc('Ticket '+o.order_number,ticketHTML(o,items,pays));
window.formaPrintWorkOrder=(o,items)=>printDoc('Orden '+o.order_number,workOrderHTML(o,items));
window.formaTicketHTML=ticketHTML;window.formaWorkOrderHTML=workOrderHTML;
function printTest(){printDoc('Prueba de ticketera','<h1>SOMOS FORMA</h1><div class="c">Prueba de impresión · '+width()+' mm</div><div class="l"></div><div class="r"><span>Texto a la izquierda</span><b>$ 1.234</b></div><div class="r big"><span>TOTAL</span><b>$ 99.999</b></div><div class="l"></div><div class="c sm">Si este texto entra completo y sin cortes, el ancho es correcto.</div><div class="c">||||| ||| |||| |||||</div>')}

/* ---------- Pedido creado: siguiente operación ---------- */
let lastOrder=null;
window.formaOrderDone=(ord,p)=>{
 const c={full_name:p.customer.full_name,phone:p.customer.phone,address:p.customer.address};
 lastOrder={o:{order_number:ord.order_number,created_at:new Date().toISOString(),customers:c,status:p.order.status,total:ord.total,subtotal:p.order.subtotal,delivery_amount:p.order.delivery_amount,surcharge_amount:p.order.surcharge_amount,paid_amount:ord.paid_amount,balance_due:ord.balance_due,notes:p.order.notes,delivery_type:p.order.delivery_type,urgent:String(p.order.notes||'').includes('[URGENTE]')},
  items:p.items,pays:Number(ord.paid_amount)>0?[{amount:ord.paid_amount,method:methods.find(m=>m.id===p.payment_method_id)?.name}]:[]};
 clearForm();STORE.del('forma_checkout_form');stockInfo=null;
 const n=$('checkoutMsg');n.innerHTML='<div class="okmsg"><b>Pedido #'+esc(ord.order_number)+' creado.</b> '+(ord.customer_id&&p.customer.id?'Cliente frecuente reutilizado.':'')+'</div><div class="actions"><button class="btn y" id="doneTicket">Imprimir ticket</button><button class="btn w" id="doneWork">Orden de producción</button><button class="btn" id="doneNext">Nueva venta</button></div>';
 $o('doneTicket').onclick=()=>window.formaPrintTicket(lastOrder.o,lastOrder.items,lastOrder.pays);
 $o('doneWork').onclick=()=>window.formaPrintWorkOrder(lastOrder.o,lastOrder.items);
 $o('doneNext').onclick=()=>{n.innerHTML='';closeOv('cartOverlay');showSection('home');setTimeout(focusCode,50)};
 renderDraftCount()};

/* ---------- Armado de la pantalla ---------- */
function persistForm(){STORE.set('forma_checkout_form',{actor_id:uid(),form:readForm(),customer:window.formaCustomer})}
function initHome(){const hero=document.querySelector('#homeSection .hero');if(!hero||$o('codeInput'))return;
 const bar=document.createElement('div');bar.className='codeBar';
 bar.innerHTML='<input id="codeInput" placeholder="Código o escáner · Enter" autocomplete="off" spellcheck="false"><button class="btn y" id="codeBtn">Agregar por código</button>';
 hero.appendChild(bar);const extra=document.createElement('div');extra.innerHTML='<div id="opToast" class="opToast hide"></div><div id="draftsBox" class="box hide"></div>';hero.after(extra);
 // Configuración técnica fuera del flujo comercial: ticketera al pie de la pantalla, plegada.
 const cfg=document.createElement('details');cfg.className='uxCfg';cfg.innerHTML='<summary class="muted">Configuración de la ticketera</summary><div class="row" style="justify-content:flex-start;gap:8px;margin-top:8px"><select id="ticketWidth" title="Ancho de la ticketera"><option value="80">Ticket 80 mm</option><option value="58">Ticket 58 mm</option></select><button class="btn w" id="ticketTest">Probar ticketera</button></div>';
 $('homeSection').appendChild(cfg);
 const dr=document.createElement('button');dr.className='btn w';dr.id='draftsBtn';dr.textContent='Continuar trabajo (0)';bar.appendChild(dr);
 $o('codeInput').onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();lookup()}};$o('codeBtn').onclick=lookup;$o('draftsBtn').onclick=showDrafts;
 $o('ticketWidth').value=String(width());$o('ticketWidth').onchange=()=>STORE.set('forma_ticket_width',Number($o('ticketWidth').value));$o('ticketTest').onclick=printTest;renderDraftCount()}
function initCart(){const name=$('customerName');if(!name||$o('custSearch'))return;const row=name.closest('.two');
 const pick=document.createElement('div');pick.innerHTML='<div class="field"><label>Cliente frecuente (teléfono o nombre)</label><input id="custSearch" placeholder="Buscar para no cargarlo de nuevo" autocomplete="off"></div><div id="custResults"></div><div id="custSelected"></div>';row.before(pick);
 // Datos opcionales plegados: menos campos a la vista.
 const ig=$('customerInstagram').closest('.two'),addr=$('customerAddress').closest('.field'),det=document.createElement('details');det.id='custMore';det.innerHTML='<summary class="muted">Más datos del cliente (Instagram, email, dirección)</summary>';row.after(det);det.appendChild(ig);det.appendChild(addr);
 $('deliverySelect').addEventListener('change',()=>{if(Number($('deliverySelect').value)>0)det.open=true});
 $o('custSearch').oninput=()=>{const q=$o('custSearch').value.trim();clearTimeout(st);if(q.length<2){$o('custResults').innerHTML='';return}st=setTimeout(async()=>renderResults(await searchCustomers(q,$o('custResults'))),300)};
 ['customerName','customerPhone'].forEach(id=>$(id).addEventListener('input',()=>{const c=window.formaCustomer;if(c&&id==='customerPhone'&&phoneKey($(id).value)!==phoneKey(c.phone)){setCustomer(null);msg($('checkoutMsg'),'Cambió el teléfono: se toma como otro cliente (si ese teléfono ya existe, se reutiliza).','notice')}}));
 // Aviso de duplicado al terminar de escribir un teléfono ya registrado.
 $('customerPhone').addEventListener('blur',async()=>{if(window.formaCustomer)return;const k=phoneKey($('customerPhone').value);if(k.length<8)return;const list=await searchCustomers(k);const m=list.find(c=>phoneKey(c.phone)===k);
  if(m){$o('custResults').innerHTML='<div class="notice">Este teléfono ya es de <b>'+esc(m.full_name)+'</b>. <button class="btn y" id="custUse">Usar ese cliente</button></div>';$o('custUse').onclick=()=>pickCustomer(m)}});
 // Cobro en un clic y estado según el anticipo (la regla de anticipo es la vigente).
 const paid=$('paidAmount'),payAll=document.createElement('button');payAll.className='btn w';payAll.id='payAllBtn';payAll.type='button';payAll.textContent='Cobrar total';paid.after(payAll);
 payAll.onclick=()=>{paid.value=String(nums().tot);paid.dispatchEvent(new Event('input'))};
 paid.addEventListener('input',()=>{const n=nums(),q=cart.some(i=>i.is_quote);$('newOrderStatus').value=!q&&n.tot>0&&n.paid+0.001>=n.dep?'confirmado':'presupuesto'});
 const btn=$('createOrderBtn'),save=document.createElement('button');save.className='btn w';save.style.cssText='width:100%;margin-top:8px';save.id='saveDraftBtn';save.textContent='Guardar borrador y atender a otro cliente';btn.after(save);
 save.onclick=()=>{if(!saveDraft())return msg($('checkoutMsg'),'No hay productos para guardar.','err');startNew();closeOv('cartOverlay');showSection('home');toast('Trabajo pausado. Lo retomás desde «Continuar trabajo».');focusCode()};
 document.querySelectorAll('#cartOverlay input,#cartOverlay select,#cartOverlay textarea').forEach(x=>x.addEventListener('input',persistForm));
 const saved=STORE.get('forma_checkout_form');if(saved&&saved.actor_id===uid()){writeForm(saved.form);setCustomer(saved.customer)}}
function initAdmin(){const tabs=document.querySelector('#adminSection .tabs');if(!tabs||$o('adminCodesTab'))return;
 const b=document.createElement('button');b.className='tab';b.id='adminCodesTab';b.textContent='Códigos';tabs.appendChild(b);const box=document.createElement('div');box.id='adminCodes';box.className='hide';$('adminSection').appendChild(box);
 const others=['adminPrices','adminUsers','adminInventory','adminRecipes','adminReports'];
 b.addEventListener('click',()=>{tabs.querySelectorAll('.tab').forEach(x=>x.classList.remove('on'));b.classList.add('on');others.forEach(id=>$(id)?.classList.add('hide'));box.classList.remove('hide');renderCodesAdmin()});
 tabs.querySelectorAll('[data-admin-tab]').forEach(x=>x.addEventListener('click',()=>{box.classList.add('hide');b.classList.remove('on')}))}
function itemLabel(code){const v=vars.find(x=>x.code===code);if(v){const p=prods.find(x=>x.id===v.product_id);return (p?.name||'')+' · '+v.name}const p=prods.find(x=>x.master_code===code);return p?p.name:''}
async function renderCodesAdmin(){const box=$o('adminCodes');await loadCodes(true);
 const label=c=>{const p=prods.find(x=>x.id===c.product_id),v=vars.find(x=>x.id===c.variant_id);return (p?.name||'Producto inactivo')+(v?' · '+v.name+' ('+v.code+')':p?.master_code?' ('+p.master_code+')':'')};
 const printing=prods.filter(isPrint);
 box.innerHTML='<div class="box"><h3>Vincular un código existente</h3><p class="muted">Escaneá o escribí el código que ya usa el producto (por ejemplo, el de barras) y elegí el producto del catálogo por su código interno. No se crean ni se reemplazan códigos internos.</p>'+
  '<div class="two"><div class="field"><label>Código existente</label><input id="lkCode" autocomplete="off"></div><div class="field"><label>Código interno del catálogo</label><input id="lkInt" list="lkList" autocomplete="off"><datalist id="lkList">'+vars.map(v=>'<option value="'+esc(v.code)+'">'+esc(itemLabel(v.code))+'</option>').join('')+prods.filter(p=>p.master_code).map(p=>'<option value="'+esc(p.master_code)+'">'+esc(p.name)+'</option>').join('')+'</datalist><div class="muted" id="lkName"></div></div></div>'+
  '<label class="muted"><input type="checkbox" id="lkReplace"> Reemplazar si ese código ya está vinculado a otro producto</label><div><button class="btn y" id="lkSave">Vincular</button></div><div id="lkMsg"></div></div>'+
  '<div class="box"><h3>Importar una lista</h3><p class="muted">Una fila por código: <b>código existente;código interno</b> (separado por punto y coma, coma o tabulación). Se informa fila por fila; nunca reemplaza vínculos.</p><textarea id="lkBulk" rows="5" placeholder="7790001112223;210101"></textarea><button class="btn w" id="lkImport">Importar</button><div id="lkBulkMsg"></div></div>'+
  '<div class="box"><h3>Códigos vinculados ('+codes.length+')</h3><input id="lkFilter" placeholder="Buscar"><div id="lkRows" class="adminList"></div></div>'+
  '<div class="box"><h3>Unidad de cobro de impresiones</h3><p class="muted">Necesaria para que la calculadora convierta páginas en cantidad a cobrar. Es una definición comercial: elegí la que corresponde a los precios vigentes.</p>'+
  printing.map(p=>'<div class="adminRow row"><span>'+esc(p.name)+'</span><select data-pu="'+esc(p.id)+'"><option value="">Sin definir</option><option value="cara" '+(p.metadata?.print_unit==='cara'?'selected':'')+'>Por cara impresa</option><option value="hoja" '+(p.metadata?.print_unit==='hoja'?'selected':'')+'>Por hoja física</option></select></div>').join('')+'<div id="puMsg"></div></div>'+
  '<div class="box"><h3>Stock de artículos físicos</h3><p class="muted">Solo productos marcados como «Artículo físico con stock». Al confirmarse la venta se descuenta del ítem de inventario vinculado; al anular se reintegra. El stock inicial y las compras se cargan en Inventario y stock (no se inventan cantidades).</p><div id="skRows" class="adminList"><div class="muted">Cargando…</div></div><div id="skMsg"></div></div>'+
  '<div class="box"><h3>Tipo operativo de cada producto</h3><p class="muted">Ordena el catálogo por rubro operativo (librería con stock, servicios, personalizados, por medida, diseño). No cambia precios.</p><input id="kdFilter" placeholder="Buscar producto"><div id="kdRows" class="adminList"></div><div id="kdMsg"></div></div>';
 const rows=()=>{const q=($o('lkFilter').value||'').toLowerCase();$o('lkRows').innerHTML=codes.filter(c=>!q||(c.code+' '+label(c)).toLowerCase().includes(q)).slice(0,200).map(c=>'<div class="adminRow row"><span><b>'+esc(c.code)+'</b> → '+esc(label(c))+'</span><button class="btn bad" data-unl="'+esc(c.code)+'">Desvincular</button></div>').join('')||'<div class="muted">Sin códigos vinculados.</div>';
  $o('lkRows').querySelectorAll('[data-unl]').forEach(x=>x.onclick=async()=>{if(!confirm('¿Desvincular '+x.dataset.unl+'?'))return;try{await rpc('forma_admin_unlink_code',{p_code:x.dataset.unl});renderCodesAdmin()}catch(e){alert(errText(e))}})};
 $o('lkFilter').oninput=rows;rows();
 $o('lkInt').oninput=()=>{$o('lkName').textContent=itemLabel($o('lkInt').value.trim())||'Código interno no encontrado'};
 $o('lkSave').onclick=async()=>{try{await rpc('forma_admin_link_code',{p_code:$o('lkCode').value.trim(),p_internal:$o('lkInt').value.trim(),p_replace:$o('lkReplace').checked});await renderCodesAdmin();msg($o('lkMsg'),'Código vinculado.','okmsg')}catch(e){msg($o('lkMsg'),errText(e),'err')}};
 $o('lkImport').onclick=async()=>{const list=$o('lkBulk').value.split(/\r?\n/).map(l=>l.trim()).filter(Boolean).map(l=>{const [code,internal]=l.split(/[;,\t]/).map(s=>(s||'').trim());return{code,internal}});
  if(!list.length)return;if(!confirm('¿Importar '+list.length+' fila(s)?'))return;
  try{const r=await rpc('forma_admin_link_codes',{p_rows:list});const bad=r.filter(x=>!x.ok);await renderCodesAdmin();msg($o('lkBulkMsg'),(r.length-bad.length)+' vinculado(s).'+(bad.length?' Con problemas: '+bad.map(x=>x.code+' ('+x.error+')').join('; '):''),bad.length?'notice':'okmsg')}catch(e){msg($o('lkBulkMsg'),errText(e),'err')}};
 const KINDS=[['','Sin definir'],['stock','Artículo físico con stock'],['servicio','Servicio configurable'],['personalizado','Personalizado con producción'],['medida','Por medidas y materiales'],['diseno','Diseño profesional']];
 const kinds=()=>{const q=($o('kdFilter').value||'').toLowerCase();$o('kdRows').innerHTML=prods.filter(p=>!q||p.name.toLowerCase().includes(q)).map(p=>'<div class="adminRow row"><span>'+esc(p.name)+'</span><select data-kd="'+esc(p.id)+'">'+KINDS.map(([v,t])=>'<option value="'+v+'" '+((p.metadata?.kind||'')===v?'selected':'')+'>'+t+'</option>').join('')+'</select></div>').join('');
  $o('kdRows').querySelectorAll('[data-kd]').forEach(s=>s.onchange=async()=>{try{await rpc('forma_admin_set_product_kind',{p_product_id:s.dataset.kd,p_kind:s.value||null});const p=prods.find(x=>x.id===s.dataset.kd);if(p){p.metadata={...(p.metadata||{})};if(s.value)p.metadata.kind=s.value;else delete p.metadata.kind}msg($o('kdMsg'),'Guardado.','okmsg')}catch(e){msg($o('kdMsg'),errText(e),'err')}})};
 $o('kdFilter').oninput=kinds;kinds();
 renderStockLinks();
 box.querySelectorAll('[data-pu]').forEach(s=>s.onchange=async()=>{try{await rpc('forma_admin_set_print_unit',{p_product_id:s.dataset.pu,p_unit:s.value||null});const p=prods.find(x=>x.id===s.dataset.pu);if(p){p.metadata={...(p.metadata||{})};if(s.value)p.metadata.print_unit=s.value;else delete p.metadata.print_unit}msg($o('puMsg'),'Guardado.','okmsg')}catch(e){msg($o('puMsg'),errText(e),'err')}})}

/* ---------- Stock de artículos físicos ---------- */
let stockInfo=null;
async function loadStock(force){if(stockInfo&&!force)return stockInfo;try{stockInfo=await rpc('forma_stock_available')}catch{stockInfo=[]}return stockInfo}
function stockFor(pid,vid){const s=stockInfo||[];return s.find(x=>x.product_id===pid&&x.variant_id===vid)||s.find(x=>x.product_id===pid&&!x.variant_id)||null}
window.formaStockFor=stockFor;window.formaLoadStock=loadStock;
async function renderStockLinks(){const box=$o('skRows');if(!box)return;await loadStock(true);let items=[];try{items=await rpc('forma_inventory_snapshot')}catch{}
 const fisicos=prods.filter(p=>p.metadata?.kind==='stock');
 if(!fisicos.length){box.innerHTML='<div class="muted">Todavía no hay productos marcados como «Artículo físico con stock» (ver «Tipo operativo» abajo).</div>';return}
 const opts=items.filter(i=>i.active).map(i=>'<option value="'+esc(i.id)+'">'+esc(i.name)+' · stock '+Number(i.stock)+' '+esc(i.unit)+'</option>').join('');
 box.innerHTML=fisicos.map(p=>{const l=stockFor(p.id,null);return '<div class="adminRow"><div class="row" style="flex-wrap:wrap;gap:8px"><span><b>'+esc(p.name)+'</b> <span class="muted">'+esc(p.master_code||'')+'</span>'+
  (l?'<div class="muted">→ '+esc(l.item_name)+' · '+Number(l.units_per_sale)+' por venta · stock actual <b>'+Number(l.stock)+'</b> '+esc(l.unit)+'</div>':'<div class="muted">Sin vincular: la venta no descuenta stock.</div>')+'</span>'+
  (l?'<button class="btn bad" data-sk-un="'+esc(l.link_id)+'">Desvincular</button>':'<span class="actions"><select data-sk-item="'+esc(p.id)+'"><option value="">Elegir ítem de inventario</option>'+opts+'</select><input data-sk-units="'+esc(p.id)+'" type="number" min="0.001" step="0.001" value="1" style="width:80px" title="Unidades por venta"><button class="btn y" data-sk-link="'+esc(p.id)+'">Vincular</button></span>')+'</div></div>'}).join('');
 box.querySelectorAll('[data-sk-link]').forEach(b=>b.onclick=async()=>{const pid=b.dataset.skLink,item=box.querySelector('[data-sk-item="'+pid+'"]').value,units=Number(box.querySelector('[data-sk-units="'+pid+'"]').value||1);
  if(!item)return msg($o('skMsg'),'Elegí el ítem de inventario.','err');try{await rpc('forma_admin_link_stock',{p_product_id:pid,p_variant_id:null,p_item_id:item,p_units:units});await renderStockLinks();msg($o('skMsg'),'Vinculado. Las ventas confirmadas descontarán stock.','okmsg')}catch(e){msg($o('skMsg'),errText(e),'err')}});
 box.querySelectorAll('[data-sk-un]').forEach(b=>b.onclick=async()=>{if(!confirm('¿Desvincular? Las ventas siguientes no descontarán stock; el historial se conserva.'))return;try{await rpc('forma_admin_unlink_stock',{p_link_id:b.dataset.skUn});await renderStockLinks()}catch(e){msg($o('skMsg'),errText(e),'err')}})}
// Devolución de artículos físicos de un pedido (administración): repone stock; el reintegro de dinero se trata aparte.
window.formaStockReturn=(o,items)=>{const n=$('detailMsg');if(!n)return;
 n.innerHTML='<div class="box"><b>Devolución de artículos</b><div class="two"><div class="field"><label>Artículo</label><select id="srItem">'+items.map(i=>'<option value="'+esc(i.id)+'">'+esc(i.product_name)+' × '+Number(i.quantity)+'</option>').join('')+'</select></div><div class="field"><label>Cantidad devuelta</label><input id="srQty" type="number" min="0.001" step="0.001" value="1"></div></div><button class="btn y" id="srSave">Registrar devolución</button><div class="muted">Repone el stock del artículo. El dinero no se devuelve desde aquí.</div><div id="srMsg"></div></div>';
 let key=crypto.randomUUID();$o('srItem').onchange=$o('srQty').oninput=()=>{key=crypto.randomUUID()};
 $o('srSave').onclick=async()=>{const q=Number($o('srQty').value);if(!(q>0))return msg($o('srMsg'),'Cantidad inválida.','err');if(!confirm('¿Registrar la devolución de '+q+' unidad(es)?'))return;
  try{const r=await rpc('forma_stock_return',{p_order_item_id:$o('srItem').value,p_quantity:q,p_request_key:key});msg($o('srMsg'),r.replayed?'Ya estaba registrada (no se repitió).':'Devolución registrada; stock repuesto.','okmsg')}catch(e){msg($o('srMsg'),errText(e),'err')}}};

/* ---------- Detalle del pedido: líneas a cotizar y anulación ---------- */
const PAYABLE_QUOTE=['presupuesto','esperando_confirmacion'];
window.formaOrderExtras=async(o,items)=>{const box=$o('orderExtras');if(!box)return;let html='';
 if(o.status==='cancelado'){let c=null;try{c=(await req('/rest/v1/forma_order_cancellations?order_id=eq.'+encodeURIComponent(o.id)+'&select=*'))[0]}catch{}
  html+='<div class="box"><b>Pedido anulado</b>'+(c?'<div>'+esc(fecha(c.cancelled_at))+' · Motivo: '+esc(c.reason)+'</div><div class="muted">Estado anterior: '+esc(String(c.previous_status).replaceAll('_',' '))+' · Cobrado al anular: '+money(c.paid_amount)+
   (c.refund_status==='reintegro_pendiente'?' · <b>Reintegro de dinero pendiente de definir</b> (no se registró ninguna devolución automática)':'')+'</div>':'<div class="muted">Anulado sin motivo registrado (anterior a esta versión).</div>')+'</div>'}
 const quoting=PAYABLE_QUOTE.includes(o.status)&&!o.quote_archived_at&&!o.quote_accepted_at;
 const lines=items.filter(i=>i.is_quote||i.special_price);
 if(quoting&&lines.length&&['admin','seller'].includes(profile?.role))
  html+='<div class="box"><b>Presupuesto especial</b><div class="muted">Importe total de cada línea a cotizar. Queda registrado quién lo cargó; sin importe la línea no se puede confirmar.</div>'+
   lines.map(i=>'<div class="row" style="margin-top:8px;gap:8px;flex-wrap:wrap"><span>'+esc(i.product_name)+' × '+Number(i.quantity)+(confText(i.configuration)?'<br><small>'+esc(confText(i.configuration))+'</small>':'')+
    (i.special_price?'<br><small>Cotizado '+money(i.line_total)+(i.priced_at?' · '+esc(fecha(i.priced_at)):'')+'</small>':'<br><small><b>Sin cotizar</b></small>')+'</span>'+
    '<span class="actions"><input type="number" min="0.01" step="0.01" data-ql="'+esc(i.id)+'" placeholder="Importe de la línea" style="width:150px"><button class="btn y" data-ql-save="'+esc(i.id)+'">'+(i.special_price?'Corregir':'Cotizar')+'</button></span></div>').join('')+'<div id="qlMsg"></div></div>';
 box.innerHTML=html;
 box.querySelectorAll('[data-ql-save]').forEach(b=>b.onclick=async()=>{const id=b.dataset.qlSave,v=Number(box.querySelector('[data-ql="'+id+'"]').value||0);
  if(!(v>0)||Math.round(v*100)!==v*100)return msg($o('qlMsg'),'Ingresá un importe mayor a $0 con hasta dos decimales.','err');
  if(!confirm('¿Cotizar esta línea en '+money(v)+'? El total y el anticipo se recalculan; si ya lo enviaste, hay que volver a enviarlo.'))return;
  b.disabled=true;try{const r=await rpc('forma_quote_set_line_price',{p_item_id:id,p_line_total:v,p_note:null});msg($o('qlMsg'),'Cotizado. Nuevo total '+money(r.total)+(r.pending_quote?' · quedan líneas sin cotizar.':'.'),'okmsg');setTimeout(()=>openOrder(o.id),700)}
  catch(e){msg($o('qlMsg'),errText(e),'err');b.disabled=false}})};
// Anulación con motivo. Ventas solo anula presupuestos sin cobros; el resto lo autoriza administración (también lo exige la base).
window.formaCancelOrder=async o=>{const n=$('detailMsg');const admin=profile?.role==='admin';
 if(!admin&&(Number(o.paid_amount)>0||!PAYABLE_QUOTE.includes(o.status)))return msg(n,'Este pedido tiene cobros o ya está confirmado: la anulación la autoriza administración (Julián o Lulú).','err');
 const reason=prompt('Motivo de la anulación (obligatorio):','');if(reason===null)return;
 if(reason.trim().length<5)return msg(n,'Indicá un motivo de al menos 5 caracteres.','err');
 if(!confirm('¿Anular el pedido #'+o.order_number+'?'+(Number(o.paid_amount)>0?'\n\nTiene '+money(o.paid_amount)+' cobrado. La anulación NO devuelve dinero: el reintegro se registra aparte.':'')+'\n\nSi tenía artículos de stock, se reintegran.'))return;
 try{const r=await rpc('forma_order_cancel',{p_order_id:o.id,p_reason:reason.trim()});msg(n,r.already?'El pedido ya estaba anulado.':'Pedido anulado.'+(r.refund_status==='reintegro_pendiente'?' Reintegro de '+money(r.paid_amount)+' pendiente de definir.':''),'okmsg');setTimeout(()=>{openOrder(o.id);loadOrders()},700)}
 catch(e){msg(n,errText(e),'err')}};

/* ---------- Administración: precio base de productos de precio fijo ---------- */
window.formaBasePrices=()=>{const box=$o('basePriceList');if(!box||profile?.role!=='admin')return;
 const withVar=new Set(vars.map(v=>v.product_id));const list=prods.filter(p=>p.pricing_type==='fixed'&&!withVar.has(p.id));
 box.innerHTML='<h3>Productos de precio fijo</h3><div class="muted">Precio por unidad. Los pedidos ya creados conservan su precio; los presupuestos abiertos lo toman al recotizar.</div>'+
  list.map(p=>'<div class="adminRow"><div class="adminGrid"><div><b>'+esc(p.name)+'</b><div class="muted">Código '+esc(p.master_code||'')+'</div></div><input data-bp="'+esc(p.id)+'" type="number" min="0.01" step="0.01" value="'+Number(p.base_price||0)+'"><button class="btn" data-bp-save="'+esc(p.id)+'">Guardar</button></div></div>').join('')+'<div id="bpMsg"></div>';
 box.querySelectorAll('[data-bp-save]').forEach(b=>b.onclick=async()=>{const id=b.dataset.bpSave,v=Number(box.querySelector('[data-bp="'+id+'"]').value),p=prods.find(x=>x.id===id);
  if(!(v>0)||Math.round(v*100)!==v*100)return msg($o('bpMsg'),'Ingresá un precio mayor a $0 con hasta dos decimales.','err');
  if(!confirm('¿Cambiar el precio de '+(p?.name||'')+' de '+money(p?.base_price)+' a '+money(v)+'?'))return;
  b.disabled=true;try{const r=await rpc('forma_admin_set_base_price',{p_product_id:id,p_price:v});if(p)p.base_price=v;msg($o('bpMsg'),r.unchanged?'Sin cambios.':'Precio actualizado y registrado en el historial.','okmsg')}
  catch(e){msg($o('bpMsg'),errText(e),'err')}finally{b.disabled=false}})};

function init(){initHome();initCart();initAdmin()}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();
// Al mostrar Nueva venta, el foco queda listo para el escáner.
document.addEventListener('click',e=>{if(e.target?.id==='homeBtn')setTimeout(focusCode,60)});
})();
