// SOMOS FORMA · Recetas de materiales por producto/variante (staging).
(function(){
'use strict';
const el=id=>document.getElementById(id);
const esc=v=>String(v??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const fmt=n=>Number(n||0).toLocaleString('es-AR',{maximumFractionDigits:3});
let catalog=null,selectedProduct='',selectedVariant='',busy=false;
async function rpc(name,data={}){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(data)});}
function notice(s,bad=false){const n=el('recipeMessage');if(n){n.textContent=s;n.className=bad?'err':'okmsg';}}
function render(){
 const root=el('adminRecipes');if(!root||!catalog)return;
 const ps=catalog.products||[],vs=catalog.variants||[],ms=catalog.materials||[],rs=catalog.recipes||[];
 if(!selectedProduct&&ps.length)selectedProduct=ps[0].id;
 const p=ps.find(x=>x.id===selectedProduct),pv=vs.filter(v=>v.product_id===selectedProduct);
 if(selectedVariant&&!pv.some(v=>v.id===selectedVariant))selectedVariant='';
 const current=rs.filter(r=>r.product_id===selectedProduct&&r.variant_id===(selectedVariant||null));
 const specific=rs.filter(r=>r.product_id===selectedProduct&&r.variant_id);
 const itemOptions=ms.map(m=>'<option value="'+esc(m.id)+'">'+esc(m.name)+' · '+fmt(m.stock)+' '+esc(m.unit)+'</option>').join('');
 root.innerHTML='<div class="box"><h3>Recetas de consumo automático</h3><p class="muted">Definí qué insumos consume cada unidad vendida. La receta se descuenta al guardar el trabajo como Terminado, no al crear el pedido. Sin receta, no hay descuento automático.</p>'+
 '<div class="two"><div class="field"><label>Producto o servicio</label><select id="recipeProduct">'+ps.map(x=>'<option value="'+esc(x.id)+'" '+(x.id===selectedProduct?'selected':'')+'>'+esc(x.name)+' · '+esc(x.code||'sin código')+'</option>').join('')+'</select></div>'+
 '<div class="field"><label>Aplicar receta a</label><select id="recipeVariant"><option value="">Todas las variantes / receta general</option>'+pv.map(x=>'<option value="'+esc(x.id)+'" '+(x.id===selectedVariant?'selected':'')+'>'+esc(x.name)+' · '+esc(x.code||'')+'</option>').join('')+'</select></div></div>'+
 '<div class="notice">Una receta específica de variante reemplaza la receta general para esa variante. Si no hay receta específica, se aplica la general. Las cantidades son por unidad del pedido, no por pedido completo.</div>'+
 '<div class="two"><div class="field"><label>Insumo</label><select id="recipeItem">'+itemOptions+'</select></div><div class="field"><label>Consumo por unidad (en la unidad del insumo)</label><input id="recipeQty" type="number" min="0.001" step="0.001" placeholder="Ej. 0,002 resmas por impresión"></div></div>'+
 '<div class="row" style="flex-wrap:wrap"><button class="btn y" id="recipeSave">Guardar insumo de receta</button><button class="btn w" id="recipeReload">Actualizar</button></div><div id="recipeMessage" role="status" aria-live="polite"></div></div>'+
 '<div class="box"><h3>Insumos configurados · '+esc(p?.name||'')+'</h3><div class="muted">'+(selectedVariant?'Receta específica de la variante seleccionada':'Receta general del producto')+'</div>'+
 (current.length?current.map(r=>{const m=ms.find(x=>x.id===r.item_id);return '<div class="adminRow"><div class="row"><div><b>'+esc(m?.name||'Insumo archivado')+'</b><div class="muted">'+fmt(r.quantity_per_unit)+' '+esc(m?.unit||'unidades')+' por '+(r.basis==='hoja_fisica'?'hoja física':'unidad vendida')+' · Stock '+fmt(m?.stock||0)+'</div></div><div class="actions"><select data-recipe-basis="'+esc(r.id)+'" title="Base de consumo"><option value="unidad" '+(r.basis!=='hoja_fisica'?'selected':'')+'>Por unidad vendida</option><option value="hoja_fisica" '+(r.basis==='hoja_fisica'?'selected':'')+'>Por hoja física (impresiones)</option></select><button class="btn bad" data-recipe-remove="'+esc(r.item_id)+'">Quitar</button></div></div></div>'}).join(''):'<div class="muted">Todavía no se configuraron insumos en esta receta.</div>')+
 (!selectedVariant&&specific.length?'<div class="muted">Hay '+new Set(specific.map(r=>r.variant_id)).size+' variante(s) con receta propia.</div>':'')+'</div>';
 el('recipeProduct').onchange=e=>{selectedProduct=e.target.value;selectedVariant='';render()};
 el('recipeVariant').onchange=e=>{selectedVariant=e.target.value;render()};
 el('recipeReload').onclick=refresh;
 el('recipeSave').onclick=async()=>{
  if(busy)return;
  const item=el('recipeItem').value,raw=el('recipeQty').value.trim(),qty=Number(raw);
  if(!item||!raw||!Number.isFinite(qty)||qty<=0||qty>100000000||Math.abs(qty*1000-Math.round(qty*1000))>0.00001){notice('Ingresá una cantidad positiva con hasta tres decimales.',true);return;}
  busy=true;
  try{await rpc('forma_recipe_save',{p_product_id:selectedProduct,p_variant_id:selectedVariant||null,p_item_id:item,p_quantity_per_unit:qty});await refresh();notice('Receta guardada. Solo afectará trabajos que se finalicen después de esta configuración.');}
  catch(e){notice(e.message,true);}finally{busy=false;}
 };
 // Impresiones: se cobran por cara, pero el papel se consume por hoja física (dato guardado en cada renglón).
 root.querySelectorAll('[data-recipe-basis]').forEach(s=>s.onchange=async()=>{
  if(busy)return;busy=true;
  try{await rpc('forma_recipe_set_basis',{p_recipe_id:s.dataset.recipeBasis,p_basis:s.value});await refresh();notice('Base de consumo guardada. Solo afecta trabajos que se finalicen después.');}
  catch(e){notice(e.message,true)}finally{busy=false}
 });
 root.querySelectorAll('[data-recipe-remove]').forEach(b=>b.onclick=async()=>{
  if(busy||!confirm('¿Quitar este insumo de la receta? No modifica consumos ya registrados.'))return;
  busy=true;
  try{await rpc('forma_recipe_save',{p_product_id:selectedProduct,p_variant_id:selectedVariant||null,p_item_id:b.dataset.recipeRemove,p_quantity_per_unit:0});await refresh();notice('Insumo quitado de la receta.');}
  catch(e){notice(e.message,true)}finally{busy=false}
 });
}
async function refresh(){
 const root=el('adminRecipes');if(!root)return;
 root.innerHTML='<div class="notice">Cargando recetas…</div>';
 try{catalog=await rpc('forma_recipe_catalog');render();}
 catch(e){root.innerHTML='<div class="err">No se pudieron cargar las recetas: '+esc(e.message)+'</div>'}
}
window.loadRecipes=refresh;
})();
