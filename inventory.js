// SISTEMA FORMA · Inventario / stock (staging).
// Los permisos y el saldo real se validan en Supabase; la interfaz no es la autoridad.
(function(){
  'use strict';
  let items=[], currentId=null, mode='', busy=false;
  const root=()=>document.getElementById('adminInventory');
  const esc=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
  const number=x=>Number(x||0).toLocaleString('es-AR',{maximumFractionDigits:3});
  const pesos=x=>'$'+Number(x||0).toLocaleString('es-AR',{maximumFractionDigits:2});
  const err=e=>String(e?.message||e||'Error').replace(/[<>]/g,'').slice(0,400);
  function notice(t,good=false){
    const n=document.getElementById('invNotice');if(!n)return;
    n.textContent=t;n.className=t?(good?'okmsg':'err'):'';
  }
  function showLoading(t='Cargando inventario…'){root().innerHTML='<div class="notice">'+esc(t)+'</div>';}
  function fieldNumber(id,minimum='0',step='0.001',value='0'){
    return '<input id="'+id+'" type="number" min="'+minimum+'" step="'+step+'" value="'+esc(value)+'" required>';
  }
  function render(){
    if(!root())return;
    const active=items.filter(x=>x.active);
    const low=active.filter(x=>Number(x.stock)<=Number(x.min_stock));
    const out=active.filter(x=>Number(x.stock)===0);
    root().innerHTML=
      '<div class="kpiGrid">'+
      '<div class="kpi"><div class="muted">Insumos activos</div><b>'+active.length+'</b></div>'+
      '<div class="kpi"><div class="muted">En mínimo o debajo</div><b>'+low.length+'</b></div>'+
      '<div class="kpi"><div class="muted">Sin existencias</div><b>'+out.length+'</b></div>'+
      '<div class="kpi"><div class="muted">Costo estimado del stock</div><b>'+pesos(active.reduce((a,x)=>a+Number(x.stock)*Number(x.cost||0),0))+'</b></div>'+
      '</div>'+
      '<div class="box"><div class="row"><h3>Nuevo insumo</h3><span class="muted">Stock inicial registrado como movimiento</span></div>'+
      '<form id="invCreateForm"><div class="two">'+
      '<div class="field"><label>Código (opcional)</label><input id="invCode" maxlength="50" placeholder="Ej. PAP-A4-75"></div>'+
      '<div class="field"><label>Nombre *</label><input id="invName" maxlength="150" required placeholder="Ej. Papel A4 75 g"></div>'+
      '<div class="field"><label>Unidad *</label><select id="invUnit"><option value="unidad">Unidad</option><option value="hoja">Hoja</option><option value="resma">Resma</option><option value="paquete">Paquete</option><option value="metro">Metro</option><option value="rollo">Rollo</option><option value="litro">Litro</option><option value="kg">Kilogramo</option><option value="placa">Placa</option><option value="anillo">Anillo</option></select></div>'+
      '<div class="field"><label>Stock inicial *</label>'+fieldNumber('invOpening')+'</div>'+
      '<div class="field"><label>Stock mínimo *</label>'+fieldNumber('invMinimum')+'</div>'+
      '<div class="field"><label>Costo unitario (ARS)</label>'+fieldNumber('invCost','0','0.01')+'</div>'+
      '</div><button class="btn y" type="submit">Agregar insumo</button></form></div>'+
      '<div class="box"><div class="row"><h3>Control de inventario</h3><button class="btn w" id="invAuditBtn">Auditar movimientos</button></div><div class="muted">Compara consumos de producción, movimientos vinculados y saldos. Solo consulta datos; no modifica existencias.</div><div id="invAuditResult" role="status" aria-live="polite"></div></div>'+
      '<div class="box"><div class="row"><h3>Existencias</h3><button class="btn w" id="invReload">Actualizar stock</button></div>'+
      '<div class="field"><label>Buscar por código o nombre</label><input id="invSearch" placeholder="Papel, tinta, anillos…"></div>'+
      '<div class="tabs"><label><input type="checkbox" id="invLowOnly"> Mostrar solo faltantes / mínimos</label></div>'+
      '<div id="invRows" class="adminList"></div></div>'+
      '<div id="invNotice" role="status" aria-live="polite"></div>';
    document.getElementById('invCreateForm').onsubmit=createItem;
    document.getElementById('invReload').onclick=refresh;
    document.getElementById('invAuditBtn').onclick=runAudit;
    document.getElementById('invSearch').oninput=filterRows;
    document.getElementById('invLowOnly').onchange=filterRows;
    renderRows();
  }
  function renderRows(){
    const target=document.getElementById('invRows');if(!target)return;
    target.innerHTML=items.length?items.map(x=>{
      const stock=Number(x.stock), min=Number(x.min_stock);
      const warn=x.active&&stock<=min;
      const open=currentId===x.id;
      return '<div class="adminRow" data-inventory-row="'+esc(x.id)+'" data-search="'+esc((x.name+' '+(x.code||'')).toLowerCase())+'" data-low="'+(warn?'1':'0')+'">'+
        '<div class="row"><div><b>'+esc(x.name)+'</b> <span class="muted">'+esc(x.code||'Sin código')+'</span>'+
        '<div class="muted">'+(x.active?'Activo':'Archivado')+' · Mínimo '+number(min)+' '+esc(x.unit)+' · Costo '+pesos(x.cost)+'</div></div>'+
        '<div style="text-align:right"><b style="font-size:21px">'+number(stock)+' '+esc(x.unit)+'</b>'+
        '<div class="muted">'+(warn?'STOCK BAJO / AGOTADO':'Stock disponible')+'</div></div></div>'+
        '<div class="actions" style="margin-top:10px">'+
        '<button class="btn y" data-inv-action="adjust" data-id="'+esc(x.id)+'" '+(!x.active?'disabled':'')+'>Entrada / salida</button>'+
        '<button class="btn w" data-inv-action="edit" data-id="'+esc(x.id)+'">Editar insumo</button>'+
        '<button class="btn w" data-inv-action="history" data-id="'+esc(x.id)+'">Historial</button></div>'+
        (open?panel(x):'')+'</div>';
    }).join(''):'<div class="notice">Todavía no hay insumos cargados.</div>';
    target.querySelectorAll('[data-inv-action]').forEach(b=>b.onclick=()=>{
      const id=b.dataset.id,act=b.dataset.invAction;
      if(currentId===id&&mode===act){currentId=null;mode='';renderRows();return}
      currentId=id;mode=act;renderRows();if(act==='history')history(id);
    });
    const adjust=document.getElementById('invAdjustForm');if(adjust)adjust.onsubmit=adjustStock;
    const edit=document.getElementById('invEditForm');if(edit)edit.onsubmit=editItem;
    filterRows();
  }
  function panel(x){
    if(mode==='adjust')return '<form id="invAdjustForm" class="box">'+
      '<h4>Registrar movimiento · '+esc(x.name)+'</h4><div class="two">'+
      '<div class="field"><label>Operación</label><select id="invDirection"><option value="1">Entrada (+)</option><option value="-1">Salida (−)</option></select></div>'+
      '<div class="field"><label>Cantidad *</label>'+fieldNumber('invDelta','0.001','0.001','1')+'</div>'+
      '<div class="field"><label>Motivo</label><select id="invReason"><option value="compra">Compra / reposición</option><option value="stock_inicial">Stock inicial (conteo real)</option><option value="consumo">Consumo manual (sin vincular a pedido)</option><option value="devolucion">Devolución</option><option value="merma">Merma / pérdida</option><option value="correccion">Corrección de inventario</option></select></div>'+
      '<div class="field"><label>Referencia (factura, remito, conteo…)</label><input id="invRef" maxlength="80" placeholder="Opcional"></div>'+
      '<div class="field"><label>Costo unitario de la entrada (ARS)</label><input id="invUnitCost" type="number" min="0" step="0.01" placeholder="Opcional, solo entradas"></div>'+
      '<div class="field"><label>Nota</label><input id="invNote" maxlength="300" placeholder="Opcional"></div>'+
      '<div class="field"><label><input type="checkbox" id="invSetCost"> Actualizar el costo del insumo con este costo (actual: '+pesos(x.cost)+')</label></div>'+
      '</div><button class="btn" type="submit">Guardar movimiento</button></form>';
    if(mode==='edit')return '<form id="invEditForm" class="box"><h4>Editar insumo</h4><div class="two">'+
      '<div class="field"><label>Código</label><input id="invEditCode" maxlength="50" value="'+esc(x.code||'')+'"></div>'+
      '<div class="field"><label>Nombre</label><input id="invEditName" maxlength="150" required value="'+esc(x.name)+'"></div>'+
      '<div class="field"><label>Unidad</label><input id="invEditUnit" maxlength="30" required value="'+esc(x.unit)+'"></div>'+
      '<div class="field"><label>Stock mínimo</label>'+fieldNumber('invEditMinimum','0','0.001',x.min_stock)+'</div>'+
      '<div class="field"><label>Costo unitario</label>'+fieldNumber('invEditCost','0','0.01',x.cost??0)+'</div>'+
      '<div class="field"><label><input type="checkbox" id="invEditActive" '+(x.active?'checked':'')+'> Insumo activo</label></div>'+
      '</div><button class="btn" type="submit">Guardar datos</button></form>';
    if(mode==='history')return '<div class="box"><h4>Últimos movimientos</h4><div id="invHistory" class="muted">Cargando…</div></div>';
    return '';
  }
  function filterRows(){
    const q=(document.getElementById('invSearch')?.value||'').toLowerCase().trim();
    const low=!!document.getElementById('invLowOnly')?.checked;
    document.querySelectorAll('[data-inventory-row]').forEach(r=>{
      r.hidden=!(r.dataset.search.includes(q)&&(!low||r.dataset.low==='1'));
    });
  }
  async function runAudit(){
    const out=document.getElementById('invAuditResult'),btn=document.getElementById('invAuditBtn');
    if(!out||!btn)return;
    btn.disabled=true;out.textContent='Comprobando movimientos…';
    try{
      await ensureSession();
      const d=await req('/rest/v1/rpc/forma_inventory_reconcile',{method:'POST',body:'{}'});
      const failures=Number(d.negative_stock||0)+Number(d.mismatched_usages||0)+Number(d.duplicate_requests||0)+Number(d.unlinked_order_consumptions||0);
      const warnings=Number(d.completed_jobs_without_usage||0);
      out.innerHTML='<div class="'+(failures?'err':'okmsg')+'" style="margin-top:10px">'+
       (failures?'Hay '+failures+' inconsistencias que requieren revisión.':'Sin inconsistencias en los movimientos vinculados.')+'</div>'+
       '<div class="muted">Insumos activos: '+Number(d.items_active||0)+' · En mínimo: '+Number(d.stock_low||0)+' · Movimientos: '+Number(d.total_movements||0)+' · Consumos asociados a trabajos: '+Number(d.production_usages||0)+'</div>'+
       '<div class="muted">Saldos negativos: '+Number(d.negative_stock||0)+' · Consumos mal vinculados: '+Number(d.mismatched_usages||0)+' · Operaciones repetidas: '+Number(d.duplicate_requests||0)+' · Movimientos de pedidos sin registro de consumo: '+Number(d.unlinked_order_consumptions||0)+'</div>'+
       '<div class="muted">Consumos manuales sin pedido: '+Number(d.manual_consumptions||0)+' · Trabajos terminados sin consumo registrado: '+warnings+' (advertencia, no inconsistencia).</div>';
    }catch(e){out.innerHTML='<div class="err">'+esc(err(e))+'</div>'}
    finally{btn.disabled=false}
  }
  async function refresh(){
    if(busy)return;showLoading();
    try{
      await ensureSession();
      if(profile?.role!=='admin')throw Error('El inventario requiere permisos de administrador');
      const data=await req('/rest/v1/rpc/forma_inventory_snapshot',{method:'POST',body:'{}'});
      if(!Array.isArray(data))throw Error('Respuesta de inventario inválida');
      items=data;render();
    }catch(e){root().innerHTML='<div class="err">No se pudo cargar el inventario: '+esc(err(e))+'</div>'}
  }
  function validNumber(id,allowZero=true,decimals=3){
    const raw=document.getElementById(id).value.trim(),n=Number(raw);
    if(raw===''||!Number.isFinite(n)||n<0||(!allowZero&&n===0)||Math.abs(Math.round(n*10**decimals)-n*10**decimals)>0.0000001)
      throw Error('Revisá el valor de '+id+': cantidad o importe inválido');
    return n;
  }
  async function createItem(e){
    e.preventDefault();if(busy)return;
    const btn=e.submitter;btn.disabled=true;busy=true;
    try{
      const payload={p_code:document.getElementById('invCode').value.trim()||null,
        p_name:document.getElementById('invName').value.trim(),
        p_unit:document.getElementById('invUnit').value,
        p_min_stock:validNumber('invMinimum'),
        p_cost:validNumber('invCost',true,2),
        p_opening_stock:validNumber('invOpening')};
      if(payload.p_name.length<2)throw Error('Ingresá un nombre de insumo');
      await ensureSession();
      await req('/rest/v1/rpc/forma_inventory_create',{method:'POST',body:JSON.stringify(payload)});
      busy=false;await refresh();notice('Insumo registrado con su stock inicial. Si corresponde, cargá las próximas entradas y salidas.',true);
    }catch(e){busy=false;btn.disabled=false;notice(err(e))}
  }
  async function adjustStock(e){
    e.preventDefault();if(busy)return;
    const btn=e.submitter;btn.disabled=true;busy=true;
    try{
      const delta=validNumber('invDelta',false)*Number(document.getElementById('invDirection').value);
      const reason=document.getElementById('invReason').value;
      const rawCost=document.getElementById('invUnitCost').value.trim();
      const unitCost=rawCost===''?null:validNumber('invUnitCost',true,2);
      const setCost=document.getElementById('invSetCost').checked;
      if(unitCost!==null&&delta<0)throw Error('El costo unitario se registra solo en entradas');
      if(setCost&&unitCost===null)throw Error('Para actualizar el costo indicá el costo unitario');
      await ensureSession();
      const result=await req('/rest/v1/rpc/forma_inventory_move',{
        method:'POST',body:JSON.stringify({p_item_id:currentId,p_delta:delta,p_reason:reason,
          p_reference:document.getElementById('invRef').value.trim()||null,p_unit_cost:unitCost,
          p_note:document.getElementById('invNote').value.trim()||null,p_update_cost:setCost})
      });
      busy=false;await refresh();notice('Movimiento registrado. Existencia actual: '+number(result.after)+'.'+(setCost?' Costo actualizado a '+pesos(result.cost)+'.':''),true);
    }catch(e){busy=false;btn.disabled=false;notice(err(e))}
  }
  async function editItem(e){
    e.preventDefault();if(busy)return;
    const btn=e.submitter;btn.disabled=true;busy=true;
    try{
      const data={code:document.getElementById('invEditCode').value.trim()||null,
        name:document.getElementById('invEditName').value.trim(),
        unit:document.getElementById('invEditUnit').value.trim(),
        min_stock:validNumber('invEditMinimum'),
        cost:validNumber('invEditCost',true,2),
        active:document.getElementById('invEditActive').checked};
      if(data.name.length<2||!data.unit)throw Error('Nombre o unidad inválidos');
      await ensureSession();
      const result=await req('/rest/v1/forma_inventory_items?id=eq.'+encodeURIComponent(currentId)+'&select=id',{
        method:'PATCH',headers:{Prefer:'return=representation'},body:JSON.stringify(data)});
      if(!Array.isArray(result)||result.length!==1)throw Error('La base no confirmó el cambio');
      busy=false;await refresh();notice('Datos del insumo actualizados.',true);
    }catch(e){busy=false;btn.disabled=false;notice(err(e))}
  }
  async function history(id){
    const target=document.getElementById('invHistory');if(!target)return;
    try{
      await ensureSession();
      const data=await req('/rest/v1/rpc/forma_inventory_history',{method:'POST',body:JSON.stringify({p_item_id:id,p_limit:50})});
      if(currentId!==id||mode!=='history')return;
      const moves=data.movements||[],costs=data.costs||[];
      const date=d=>esc(new Date(d).toLocaleString('es-AR'));
      target.innerHTML=(moves.length?moves.map(m=>'<div style="border-bottom:1px solid #eee;padding:8px 0"><div class="row">'+
        '<span>'+date(m.created_at)+' · '+esc(({compra:'Compra / reposición',consumo:'Consumo',devolucion:'Devolución',merma:'Merma',correccion:'Corrección',stock_inicial:'Stock inicial',venta:'Venta',anulacion_venta:'Anulación de venta'})[m.reason]||m.reason)+
        (m.order_number?' · pedido #'+esc(m.order_number):'')+'</span>'+
        '<b>'+(Number(m.quantity_delta)>0?'+':'')+number(m.quantity_delta)+'</b></div>'+
        '<div class="muted">'+esc(m.responsible)+(m.reference?' · Ref. '+esc(m.reference):'')+(m.unit_cost!=null?' · Costo '+pesos(m.unit_cost):'')+(m.note?' · '+esc(m.note):'')+'</div></div>').join(''):
        '<div class="muted">Sin movimientos.</div>')+
        '<h4 style="margin-top:14px">Cambios de costo</h4>'+(costs.length?costs.map(c=>'<div class="row" style="border-bottom:1px solid #eee;padding:6px 0">'+
        '<span>'+date(c.changed_at)+' · '+esc(c.responsible)+(c.reference?' · Ref. '+esc(c.reference):'')+'</span>'+
        '<b>'+(c.old_cost==null?'—':pesos(c.old_cost))+' → '+(c.new_cost==null?'—':pesos(c.new_cost))+'</b></div>').join(''):
        '<div class="muted">Sin cambios de costo registrados.</div>');
    }catch(e){if(currentId===id)target.textContent='No se pudo consultar el historial: '+err(e)}
  }
  window.loadInventory=refresh;
})();