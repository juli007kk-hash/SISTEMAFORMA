// SOMOS FORMA · Informes operativos de solo lectura para administración.
(function(){
'use strict';
const $r=id=>document.getElementById(id);
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const num=n=>Number(n||0);
const qty=n=>num(n).toLocaleString('es-AR',{maximumFractionDigits:2});
const cash=n=>'$'+Math.round(num(n)).toLocaleString('es-AR');
const dateLocal=d=>{const x=new Date(d);return x.getFullYear()+'-'+String(x.getMonth()+1).padStart(2,'0')+'-'+String(x.getDate()).padStart(2,'0')};
const today=()=>dateLocal(new Date());
const monthStart=()=>{const d=new Date();d.setDate(1);return dateLocal(d)};
let data=null,busy=false;
async function rpc(from,to){await ensureSession();return req('/rest/v1/rpc/forma_admin_reports',{method:'POST',body:JSON.stringify({p_from:from,p_to:to})})}
function card(label,value,sub=''){return '<div class="kpi"><div class="muted">'+esc(label)+'</div><b>'+esc(value)+'</b>'+(sub?'<div class="muted">'+esc(sub)+'</div>':'')+'</div>'}
function rows(items,render){return items?.length?items.map(render).join(''):'<tr><td colspan="3" class="muted">Sin datos para este período.</td></tr>'}
function list(items,renderItem,emptyText){return items?.length?items.map(renderItem).join(''):'<div class="muted">'+esc(emptyText)+'</div>'}
function render(){
 const root=$r('adminReports');if(!root)return;
 const d=data||{},s=d.sales||{},p=d.payments||{},cashData=d.cash||{},prod=d.production||{},del=d.delivery||{},inv=d.inventory||{},com=d.commissions||{};
 root.innerHTML='<div class="box"><h3>Informes operativos</h3><p class="muted">Los pedidos se agrupan por fecha de creación; los cobros por fecha de pago. Las alertas de stock y la cola de producción muestran el estado actual.</p>'+
 '<div class="two"><div class="field"><label>Desde</label><input id="reportFrom" type="date" value="'+esc(d.meta?.from||monthStart())+'"></div><div class="field"><label>Hasta</label><input id="reportTo" type="date" value="'+esc(d.meta?.to||today())+'"></div></div>'+
 '<button class="btn y" id="reportRun" '+(busy?'disabled':'')+'>Consultar período</button><span class="muted" style="margin-left:10px">'+(d.meta?'Período: '+esc(d.meta.from)+' al '+esc(d.meta.to)+' · hora local de La Rioja':'')+'</span><div id="reportMessage" role="status" aria-live="polite"></div></div>'+
 (data?'<div class="kpiGrid">'+
 card('Pedidos activos',qty(s.orders_active),'Cancelados: '+qty(s.orders_cancelled))+
 card('Venta total',cash(s.gross_total),'Pedidos creados en el período (sin presupuestos sin cobro)')+
 (d.quotes?card('Presupuestos sin cobro',qty(d.quotes.open),cash(d.quotes.open_amount)+' cotizados · '+qty(d.quotes.archived)+' archivados'):'')+
 card('Cobrado en el período',cash(p.collected),qty(p.count)+' pagos registrados')+
 card('Saldo pendiente',cash(s.balance_due),'En los pedidos creados en el período')+
 card('Ticket promedio',cash(s.average_ticket),'Sin pedidos cancelados')+
 card('Diferencia de caja',cash(cashData.difference_total),qty(cashData.closed_shifts)+' cierres')+
 '</div>'+
 '<div class="two"><div class="box"><h3>Pedidos por estado</h3><div class="adminList">'+list(d.orders_by_status,x=>'<div class="adminRow row"><span>'+esc(x.status)+'</span><b>'+qty(x.count)+'</b></div>','Sin pedidos para este período.')+'</div></div>'+
 '<div class="box"><h3>Cobros por medio</h3><div class="adminList">'+list(p.by_method,x=>'<div class="adminRow row"><span>'+esc(x.method)+' · '+qty(x.count)+' pagos</span><b>'+cash(x.amount)+'</b></div>','Sin cobros para este período.')+'</div></div></div>'+
 '<div class="box"><h3>Productos más vendidos</h3><div class="adminList">'+list(d.top_products,x=>'<div class="adminRow row"><span>'+esc(x.product)+' · '+qty(x.quantity)+' unidades</span><b>'+cash(x.amount)+'</b></div>','Sin productos vendidos en este período.')+'</div></div>'+
 '<div class="two"><div class="box"><h3>Producción</h3><div class="adminRow row"><span>Trabajos terminados en el período</span><b>'+qty(prod.completed_in_period)+'</b></div><div class="adminRow row"><span>Duración promedio</span><b>'+qty(prod.average_hours)+' h</b></div><div class="adminRow row"><span>Trabajos activos pendientes</span><b>'+qty(prod.active_backlog)+'</b></div></div>'+
 '<div class="box"><h3>Entregas y preventistas</h3><div class="adminRow row"><span>Entregas completadas en el período</span><b>'+qty(del.delivered_in_period)+'</b></div><div class="adminRow row"><span>Comisiones generadas</span><b>'+cash(com.amount)+'</b></div><div class="muted">Comisiones del período: '+qty(com.count)+'</div></div></div>'+
 '<div class="box"><h3>Stock bajo o agotado · estado actual</h3><div class="adminList">'+list(inv.low_stock,x=>'<div class="adminRow row"><span>'+esc(x.item)+' · mínimo '+qty(x.minimum)+' '+esc(x.unit)+'</span><b>'+qty(x.quantity)+' '+esc(x.unit)+'</b></div>','No hay insumos activos en mínimo o agotados.')+'</div></div>'
 :'<div class="box muted">Elegí un período y consultá para ver el informe.</div>');
 const btn=$r('reportRun');if(btn)btn.onclick=load;
}
async function load(){
 if(busy)return;
 const from=$r('reportFrom')?.value,to=$r('reportTo')?.value;
 const message=$r('reportMessage');
 if(!from||!to){if(message){message.className='err';message.textContent='Completá las dos fechas.'}return}
 if(to<from){if(message){message.className='err';message.textContent='La fecha final no puede ser anterior a la inicial.'}return}
 const days=(Date.parse(to+'T00:00:00Z')-Date.parse(from+'T00:00:00Z'))/86400000;
 if(days>365){if(message){message.className='err';message.textContent='El período máximo es de 366 días.'}return}
 busy=true;render();
 try{data=await rpc(from,to);busy=false;render()}
 catch(e){busy=false;render();const n=$r('reportMessage');if(n){n.className='err';n.textContent='No se pudo cargar el informe: '+String(e.message||e)}}
}
window.loadReports=async()=>{data=null;busy=false;render();await load()};
})();