// SISTEMA FORMA - Escritorio operativo (Inicio). Solo lectura: usa las mismas consultas y funciones seguras que cada módulo.
// Cada tarjeta carga por separado: si una falla o no hay conexión, las demás siguen funcionando.
(function(){
'use strict';
const el=()=>document.getElementById('dashSection');
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const pesos=n=>'$'+Math.round(Number(n||0)).toLocaleString('es-AR');
const hora=s=>s?new Date(s).toLocaleTimeString('es-AR',{hour:'2-digit',minute:'2-digit',hour12:false}):'';
const STATUS={presupuesto:'Presupuesto',esperando_confirmacion:'Esperando confirmación',confirmado:'Confirmado',en_produccion:'En producción',listo:'Listo',enviado:'En reparto',entregado:'Entregado',cancelado:'Cancelado'};
let busy=false;
async function rpc(name){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:'{}'});}
function role(){return profile?.role||''}
function can(){const r=role();return{
 sell:['admin','seller','representative'].includes(r),
 orders:['admin','seller','cashier','representative'].includes(r),
 cash:['admin','cashier'].includes(r)||!!profile?.cash_access,
 production:['admin','seller','production'].includes(r),
 delivery:['admin','seller','delivery'].includes(r),
 reps:['admin','representative'].includes(r),
 quotes:['admin','seller'].includes(r)}}
function errMsg(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}return isNetworkFailure(e)?'Sin conexión: no se pudo actualizar.':m}
function card(id,title){return '<div class="dashCard" id="'+id+'"><div class="dashCardHead"><h3>'+esc(title)+'</h3></div><div class="dashBody"><div class="skel"></div><div class="skel short"></div></div></div>'}
function fill(id,html){const c=document.getElementById(id);if(c)c.querySelector('.dashBody').innerHTML=html}
function fail(id,e){fill(id,'<div class="err">'+esc(errMsg(e))+'</div>')}
function kpi(label,value,go,tone){return '<button class="dashKpi'+(tone?' '+tone:'')+'"'+(go?' data-go="'+go+'"':'')+'><span>'+esc(label)+'</span><b>'+esc(value)+'</b></button>'}
function quick(c){
 const q=[];
 if(c.sell)q.push(['home','Nueva venta','y']);
 if(c.quotes)q.push(['quotes','Presupuestos','']);
 if(c.orders)q.push(['orders','Pedidos','']);
 if(c.cash)q.push(['cash','Caja','']);
 if(c.production)q.push(['production','Producción','']);
 if(c.delivery)q.push(['delivery',role()==='delivery'?'Mis entregas':'Entregas','']);
 if(c.reps)q.push(['reps','Preventistas','']);
 if(role()==='admin')q.push(['admin','Administración','']);
 return '<div class="quick">'+q.map(([s,t,k])=>'<button class="btn '+(k||'w')+'" data-go="'+s+'">'+esc(t)+'</button>').join('')+'</div>';
}
function today(d){const x=new Date(d),n=new Date();return x.getFullYear()===n.getFullYear()&&x.getMonth()===n.getMonth()&&x.getDate()===n.getDate()}
async function loadOrdersCard(){
 const a=await req('/rest/v1/orders?select=id,order_number,status,total,paid_amount,balance_due,created_at,quote_archived_at,customers(full_name)&status=neq.cancelado&order=created_at.desc&limit=300');
 const by=s=>a.filter(o=>s.includes(o.status)).length;
 // Un presupuesto sin cobro no es venta ni saldo a cobrar; los archivados no cuentan como abiertos.
 const quote=o=>['presupuesto','esperando_confirmacion'].includes(o.status);
 const sale=o=>!quote(o)||Number(o.paid_amount||0)>0;
 const due=a.filter(sale).reduce((t,o)=>t+Number(o.balance_due||0),0);
 const sold=a.filter(o=>today(o.created_at)&&sale(o)).reduce((t,o)=>t+Number(o.total||0),0);
 const openQuotes=a.filter(o=>quote(o)&&!o.quote_archived_at).length;
 fill('dashOrders','<div class="dashKpis">'+
  kpi('Presupuestos abiertos',openQuotes,can().quotes?'quotes':'orders')+
  kpi('Para producir',by(['confirmado','en_produccion']),'orders')+
  kpi('Listos o en reparto',by(['listo','enviado']),'orders','ok')+
  kpi('Saldo a cobrar',pesos(due),'orders',due>0?'warn':'')+
  kpi(role()==='representative'?'Mis ventas de hoy':'Vendido hoy',pesos(sold),'orders')+'</div>');
 const recent=a.slice(0,6);
 fill('dashRecent',recent.length?'<div class="dashList">'+recent.map(o=>'<button class="dashRow" data-order="'+esc(o.id)+'"><span><b>#'+esc(o.order_number)+'</b> '+esc(o.customers?.full_name||'Cliente')+'<small>'+new Date(o.created_at).toLocaleDateString('es-AR')+' '+hora(o.created_at)+'</small></span><span class="dashRight"><em class="st st-'+esc(o.status)+'">'+esc(STATUS[o.status]||o.status)+'</em><small>Saldo '+pesos(o.balance_due)+'</small></span></button>').join('')+'</div>':'<div class="notice">Todavía no hay pedidos.</div>');
}
async function loadCashCard(){
 const s=await rpc('forma_cash_snapshot');const sh=s?.shift;
 const cash=(s?.methods||[]).find(m=>m.code==='cash');const expected=Number(sh?.opening_cash||0)+Number(cash?.total||0);
 fill('dashCash',sh?'<div class="dashKpis">'+kpi('Caja abierta desde',hora(sh.opened_at),'cash','ok')+kpi('Efectivo esperado',pesos(expected),'cash')+kpi('Movimientos',(s.movements||[]).length,'cash')+'</div>'
  :'<div class="notice">La caja está cerrada.</div><button class="btn y" data-go="cash">Abrir caja</button>');
}
async function loadProductionCard(){
 const b=await rpc('forma_production_board');const c=b?.counts||{};
 fill('dashProduction','<div class="dashKpis">'+kpi('En cola',c.queued||0,'production')+kpi('En proceso',(c.in_progress||0)+(c.proof_pending||0),'production')+kpi('Bloqueados',c.blocked||0,'production',c.blocked?'warn':'')+'</div>');
}
async function loadDeliveryCard(){
 const b=await rpc('forma_delivery_board');const c=b?.counts||{};
 const mine=role()==='delivery'?(b.jobs||[]).filter(j=>j.status!=='delivered').slice(0,6):[];
 fill('dashDelivery','<div class="dashKpis">'+kpi(role()==='delivery'?'Asignadas':'Por asignar',role()==='delivery'?c.assigned||0:c.pending||0,'delivery')+kpi('En camino',c.in_transit||0,'delivery')+kpi('Entregadas',c.delivered||0,'delivery','ok')+'</div>'+
  (mine.length?'<div class="dashList">'+mine.map(j=>'<button class="dashRow" data-go="delivery"><span><b>#'+esc(j.order_number)+'</b> '+esc(j.customer_name||'Cliente')+'<small>'+esc(j.address||'Sin dirección')+(j.zone?' · '+esc(j.zone):'')+'</small></span><span class="dashRight"><em class="st">'+esc(j.status==='in_transit'?'En camino':'Asignada')+'</em></span></button>').join('')+'</div>':''));
}
function pendingCard(){
 const list=typeof pendingForUser==='function'?pendingForUser():[],errors=list.filter(x=>x.last_error).length;
 if(!list.length)return '';
 return '<div class="dashAlert"><b>'+list.length+' pedido(s) guardados en este dispositivo</b> esperan sincronización'+(errors?' · '+errors+' para revisar':'')+'. <button class="btn w" id="dashSync">Sincronizar ahora</button></div>';
}
async function refresh(){
 const root=el();if(!root||!profile)return;if(busy)return;busy=true;
 const c=can(),name=String(profile.display_name||session?.user?.email||'').split('@')[0];
 const fecha=new Date().toLocaleDateString('es-AR',{weekday:'long',day:'numeric',month:'long'});
 root.innerHTML='<div class="dashHead"><div><h1>Hola, '+esc(name.split(' ')[0])+'</h1><div class="muted">'+esc(fecha)+' · '+esc(document.getElementById('roleBadge')?.textContent||'')+'</div></div><button class="btn w" id="dashReload">Actualizar</button></div>'+
  (navigator.onLine?'':'<div class="dashAlert off">Sin conexión. Podés seguir cargando pedidos: se guardan en este dispositivo y se envían al volver la conexión.</div>')+
  pendingCard()+quick(c)+
  '<div class="dashGrid">'+(c.orders?card('dashOrders','Pedidos'):'')+(c.cash?card('dashCash','Caja'):'')+(c.production?card('dashProduction','Producción'):'')+(c.delivery?card('dashDelivery',role()==='delivery'?'Mis entregas':'Entregas'):'')+'</div>'+
  (c.orders?'<div class="dashGrid one">'+card('dashRecent','Últimos pedidos')+'</div>':'');
 const jobs=[];
 if(c.orders)jobs.push(loadOrdersCard().catch(e=>{fail('dashOrders',e);fail('dashRecent',e)}));
 if(c.cash)jobs.push(loadCashCard().catch(e=>fail('dashCash',e)));
 if(c.production)jobs.push(loadProductionCard().catch(e=>fail('dashProduction',e)));
 if(c.delivery)jobs.push(loadDeliveryCard().catch(e=>fail('dashDelivery',e)));
 root.onclick=ev=>{const g=ev.target.closest('[data-go]'),o=ev.target.closest('[data-order]');
  if(ev.target.id==='dashReload')return refresh();
  if(ev.target.id==='dashSync'){document.getElementById('syncBtn')?.click();return}
  if(o&&typeof openOrder==='function')return openOrder(o.dataset.order);
  if(g&&typeof showSection==='function')showSection(g.dataset.go)};
 try{await Promise.all(jobs)}finally{busy=false}
}
window.loadDashboard=refresh;
// Al cambiar la conexión se actualiza el aviso y los datos si el escritorio está a la vista.
['online','offline'].forEach(ev=>window.addEventListener(ev,()=>{const r=el();if(r&&!r.classList.contains('hide'))setTimeout(refresh,ev==='online'?1500:0)}));
})();
