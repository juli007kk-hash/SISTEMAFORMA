// SISTEMA FORMA - Administración del catálogo (20261118140000): categorías, artículos, servicios, variantes y tramos,
// códigos, imágenes, activar/desactivar e importación desde planilla. Todo pasa por funciones del servidor (solo administración).
(function(){
'use strict';
const $k=id=>document.getElementById(id);
const KIND={stock:'Artículo con stock (reventa)',servicio:'Servicio',personalizado:'Personalizado',medida:'A medida',diseno:'Diseño'};
const PRICE={fixed:'Precio fijo',tiered:'Por tramos de cantidad',configured:'Por opciones (variantes)',quote:'A cotizar'};
let data=null,panel='',editing=null,filter={q:'',cat:'',inactive:false},importRows=null;
async function rpc(name,body){await ensureSession();return req('/rest/v1/rpc/'+name,{method:'POST',body:JSON.stringify(body||{})})}
function errText(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}return m.replace(/^[A-Z_]+:\s*/,'')}
function note(t,err){const n=$k('ctMsg');if(n){msg(n,t,err?'err':'okmsg');n.scrollIntoView({block:'nearest'})}}
const catName=id=>data?.categories.find(c=>c.id===id)?.name||'—';
const opts=(list,sel,val,lab)=>list.map(x=>'<option value="'+esc(x[val])+'"'+(x[val]===sel?' selected':'')+'>'+esc(x[lab])+'</option>').join('');
const attrText=a=>Object.entries(a||{}).map(([k,v])=>k+'='+v).join('; ');
function parseAttrs(t){const o={};String(t||'').split(';').map(s=>s.trim()).filter(Boolean).forEach(p=>{const i=p.indexOf('=');if(i<1)throw Error('Características: usá clave=valor separadas por «;»');
 const k=p.slice(0,i).trim().toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'').replace(/[^a-z_]/g,'_'),v=p.slice(i+1).trim();o[k]=['cantidad','hojas'].includes(k)&&/^\d+$/.test(v)?Number(v):v});return o}
async function reload(keepPanel){data=await rpc('forma_admin_catalog');if(!keepPanel)panel='';render();window.loadData?.()}

function list(){
 const q=filter.q.toLowerCase(),items=data.products.filter(p=>(filter.inactive||p.active)&&(!filter.cat||p.category_id===filter.cat)&&
  (!q||[p.name,p.master_code,...(p.barcodes||[]),...(p.metadata?.tags||[])].join(' ').toLowerCase().includes(q))).slice(0,300);
 return items.map(p=>'<div class="adminRow"><div class="row" style="gap:10px;flex-wrap:wrap"><div><b>'+esc(p.name)+'</b>'+(p.active?'':' <span class="quoteTag bad">Inactivo</span>')+
  '<div class="muted">'+esc(p.master_code||'sin código')+' · '+esc(catName(p.category_id))+' · '+esc(KIND[p.metadata?.kind]||'Tipo sin definir')+' · '+esc(PRICE[p.pricing_type]||p.pricing_type)+
  (p.base_price!=null?' · '+money(p.base_price):'')+(p.stock?' · stock '+Number(p.stock.stock):'')+((p.barcodes||[]).length?' · barras '+esc(p.barcodes.join(', ')):'')+'</div></div>'+
  '<span class="actions" style="margin-left:auto"><button class="btn w" data-ct-edit="'+esc(p.id)+'">Editar</button><button class="btn '+(p.active?'bad':'y')+'" data-ct-act="'+esc(p.id)+'" data-on="'+(p.active?'0':'1')+'">'+(p.active?'Desactivar':'Activar')+'</button></span></div></div>').join('')||'<div class="notice">Sin artículos para ese filtro.</div>';
}
function quickForm(){return '<div class="box"><h3>Nuevo artículo de librería o reventa</h3><div class="muted">Precio fijo, con stock y código. No requiere configurar producción.</div>'+
 '<div class="two"><div class="field"><label>Nombre *</label><input id="qaName" maxlength="150"></div><div class="field"><label>Categoría *</label><select id="qaCat">'+opts(data.categories.filter(c=>c.active),null,'id','name')+'</select></div></div>'+
 '<div class="two"><div class="field"><label>Código interno *</label><input id="qaCode" maxlength="64" placeholder="Ej. LIB-CUA-001"></div><div class="field"><label>Código de barras</label><input id="qaBar" maxlength="64" placeholder="Escaneá o escribí"></div></div>'+
 '<div class="two"><div class="field"><label>Precio de venta *</label><input id="qaPrice" type="number" min="0.01" step="0.01"></div><div class="field"><label>Costo</label><input id="qaCost" type="number" min="0" step="0.01"></div></div>'+
 '<div class="two"><div class="field"><label>Stock inicial (conteo real)</label><input id="qaStock" type="number" min="0" step="1" value="0"></div><div class="field"><label>Stock mínimo</label><input id="qaMin" type="number" min="0" step="1" value="0"></div></div>'+
 '<div class="two"><div class="field"><label>Sinónimos para buscar</label><input id="qaTags" placeholder="libreta, anotador"></div><div class="field"><label>Imagen (https://… o assets/…)</label><input id="qaImg"></div></div>'+
 '<button class="btn y" id="qaSave">Crear artículo</button></div>'}
function productForm(p){const m=p?.metadata||{},vv=p?data.variants.filter(v=>v.product_id===p.id):[];
 return '<div class="box"><h3>'+(p?'Editar: '+esc(p.name):'Nuevo producto o servicio')+'</h3>'+
 '<div class="two"><div class="field"><label>Nombre *</label><input id="pfName" maxlength="150" value="'+esc(p?.name||'')+'"></div><div class="field"><label>Categoría *</label><select id="pfCat">'+opts(data.categories,p?.category_id,'id','name')+'</select></div></div>'+
 '<div class="two"><div class="field"><label>Código interno</label><input id="pfCode" maxlength="64" value="'+esc(p?.master_code||'')+'"></div><div class="field"><label>Tipo comercial</label><select id="pfKind"><option value="">Sin definir</option>'+Object.entries(KIND).map(([k,t])=>'<option value="'+k+'"'+(m.kind===k?' selected':'')+'>'+t+'</option>').join('')+'</select></div></div>'+
 '<div class="two"><div class="field"><label>Forma de precio</label><select id="pfType">'+Object.entries(PRICE).map(([k,t])=>'<option value="'+k+'"'+((p?.pricing_type||'fixed')===k?' selected':'')+'>'+t+'</option>').join('')+'</select></div><div class="field"><label>Precio (si es fijo)</label><input id="pfPrice" type="number" min="0" step="0.01" value="'+(p?.base_price??'')+'"></div></div>'+
 '<div class="two"><div class="field"><label>Unidad de cobro (cómo se cuenta)</label><input id="pfUnit" placeholder="unidad, cara, plancha, copia…" value="'+esc(m.unit_label||'')+'"></div><div class="field"><label>Sinónimos para buscar</label><input id="pfTags" value="'+esc((m.tags||[]).join(', '))+'"></div></div>'+
 '<div class="two"><div class="field"><label>Imagen (https://… o assets/…)</label><input id="pfImg" value="'+esc(p?.image_url||'')+'"></div><div class="field"><label><input type="checkbox" id="pfFeat"'+(m.featured?' checked':'')+'> Destacado en «Más vendidos»</label></div></div>'+
 '<div class="field"><label>Descripción</label><input id="pfDesc" maxlength="300" value="'+esc(p?.description||'')+'"></div>'+
 '<button class="btn y" id="pfSave">'+(p?'Guardar cambios':'Crear')+'</button>'+
 (p?'<h4 style="margin-top:16px">Variantes, opciones y tramos</h4><div class="muted">Características como «faz=simple; color=B/N». Para paquetes usá «cantidad=100». Tramo: desde/hasta en la unidad de cobro (vacío = sin límite).</div>'+
  '<div class="ctVar ctHead"><span>Código</span><span>Nombre</span><span>Características</span><span>Precio</span><span>Desde</span><span>Hasta</span><span>Activa</span><span></span></div>'+
  vv.map(v=>varRow(v)).join('')+varRow(null)+
  '<h4 style="margin-top:16px">Códigos de barras</h4><div>'+((p.barcodes||[]).map(b=>'<span class="uxPill" style="margin-right:6px">'+esc(b)+'</span>').join('')||'<span class="muted">Ninguno</span>')+'</div>'+
  '<div class="row" style="gap:8px;justify-content:flex-start;margin-top:8px"><input id="pfBar" placeholder="Código de barras" maxlength="64"><select id="pfBarTo"><option value="'+esc(p.master_code||'')+'">El artículo ('+esc(p.master_code||'sin código')+')</option>'+vv.filter(v=>v.code).map(v=>'<option value="'+esc(v.code)+'">'+esc(v.code+' · '+v.name)+'</option>').join('')+'</select><button class="btn w" id="pfBarAdd">Vincular código</button></div>'+
  (p.stock?'<div class="notice">Stock vinculado: <b>'+esc(p.stock.item_name)+'</b> · '+Number(p.stock.stock)+' disponibles · costo '+money(p.stock.cost)+'. Compras, conteos y ajustes en «Inventario y stock».</div>':'')
 :'')+'</div>'}
function varRow(v){const id=v?.id||'new';return '<div class="ctVar" data-vrow="'+esc(id)+'"><input data-f="code" value="'+esc(v?.code||'')+'" placeholder="Código"><input data-f="name" value="'+esc(v?.name||'')+'" placeholder="Nombre"><input data-f="attrs" value="'+esc(attrText(v?.attributes))+'" placeholder="clave=valor; …">'+
 '<input data-f="price" type="number" min="0" step="0.01" value="'+(v?.price??'')+'"><input data-f="min" type="number" min="1" step="1" value="'+(v?.min_qty??'')+'"><input data-f="max" type="number" min="1" step="1" value="'+(v?.max_qty??'')+'">'+
 '<input data-f="active" type="checkbox"'+(!v||v.active?' checked':'')+'><button class="btn '+(v?'w':'y')+'" data-vsave="'+esc(id)+'">'+(v?'Guardar':'Agregar')+'</button></div>'}
function catPanel(){return '<div class="box"><h3>Categorías</h3>'+data.categories.map(c=>'<div class="row" style="gap:8px;margin:6px 0"><input data-cname="'+esc(c.id)+'" value="'+esc(c.name)+'" maxlength="80" style="flex:1"><input data-csort="'+esc(c.id)+'" type="number" value="'+Number(c.sort_order||0)+'" style="width:80px" title="Orden"><label><input type="checkbox" data-cact="'+esc(c.id)+'"'+(c.active?' checked':'')+'> Activa</label><button class="btn w" data-csave="'+esc(c.id)+'">Guardar</button></div>').join('')+
 '<div class="row" style="gap:8px;margin-top:10px"><input id="ctNewCat" placeholder="Nueva categoría" maxlength="80" style="flex:1"><button class="btn y" id="ctAddCat">Agregar</button></div></div>'}
function importPanel(){return '<div class="box"><h3>Importar artículos desde planilla</h3><div class="muted">Columnas (primera fila): nombre, categoria, codigo, codigo_barras, precio, costo, stock, stock_minimo, sinonimos, tipo (stock o servicio). Separador «;», «,» o tabulación. Primero se muestra la vista previa: los códigos repetidos o existentes no se cargan.</div>'+
 '<input type="file" id="ctFile" accept=".csv,.txt,.tsv"><textarea id="ctPaste" rows="6" placeholder="O pegá aquí las filas copiadas de Excel" style="width:100%;margin-top:8px"></textarea><button class="btn w" id="ctPreview">Ver vista previa</button><div id="ctImportOut"></div></div>'}
function parseSheet(text){const lines=String(text||'').replace(/\r/g,'').split('\n').filter(l=>l.trim());if(lines.length<2)throw Error('La planilla necesita una fila de títulos y al menos una fila de datos.');
 const sep=lines[0].includes('\t')?'\t':lines[0].includes(';')?';':',';const norm=s=>s.trim().toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'').replace(/\s+/g,'_');
 const head=lines[0].split(sep).map(norm);if(!head.includes('nombre')||!head.includes('codigo'))throw Error('Faltan las columnas «nombre» y «codigo».');
 return lines.slice(1).map(l=>{const c=l.split(sep);const o={};head.forEach((h,i)=>o[h]=(c[i]||'').trim().replace(/^"|"$/g,''));return o})}
function render(){
 const root=$k('adminCatalog');if(!root)return;
 root.innerHTML='<div class="row" style="flex-wrap:wrap;gap:8px"><h3>Catálogo</h3><div class="actions"><button class="btn y" id="ctQuick">+ Artículo de librería</button><button class="btn w" id="ctNewProd">+ Producto o servicio</button><button class="btn w" id="ctCats">Categorías</button><button class="btn w" id="ctImport">Importar planilla</button></div></div><div id="ctMsg"></div>'+
  (panel==='quick'?quickForm():panel==='product'?productForm(editing):panel==='cats'?catPanel():panel==='import'?importPanel():'')+
  '<div class="row" style="gap:8px;flex-wrap:wrap;margin:10px 0"><input id="ctQ" placeholder="Buscar por nombre, código, código de barras o sinónimo" value="'+esc(filter.q)+'" style="flex:1;min-width:240px"><select id="ctCatF"><option value="">Todas las categorías</option>'+opts(data.categories,filter.cat,'id','name')+'</select><label><input type="checkbox" id="ctInact"'+(filter.inactive?' checked':'')+'> Ver inactivos</label></div><div class="adminList">'+list()+'</div>';
 bind(root);
}
function bind(root){
 $k('ctQuick').onclick=()=>{panel='quick';render()};$k('ctNewProd').onclick=()=>{panel='product';editing=null;render()};$k('ctCats').onclick=()=>{panel='cats';render()};$k('ctImport').onclick=()=>{panel='import';importRows=null;render()};
 $k('ctQ').oninput=e=>{filter.q=e.target.value;root.querySelector('.adminList').innerHTML=list();bindRows(root)};$k('ctCatF').onchange=e=>{filter.cat=e.target.value;render()};$k('ctInact').onchange=e=>{filter.inactive=e.target.checked;render()};
 bindRows(root);
 if($k('qaSave'))$k('qaSave').onclick=async()=>{try{const r=await rpc('forma_admin_quick_article',{p:{name:$k('qaName').value,category_id:$k('qaCat').value,code:$k('qaCode').value,barcode:$k('qaBar').value,
   price:$k('qaPrice').value,cost:$k('qaCost').value,stock:$k('qaStock').value,min_stock:$k('qaMin').value,tags:$k('qaTags').value,image_url:$k('qaImg').value}});await reload();note('Artículo creado ('+r.code+'). Ya aparece en Venta rápida.')}catch(e){note(errText(e),true)}};
 if($k('pfSave'))$k('pfSave').onclick=async()=>{try{const body={id:editing?.id||null,name:$k('pfName').value,category_id:$k('pfCat').value,master_code:$k('pfCode').value,kind:$k('pfKind').value||null,pricing_type:$k('pfType').value,
   base_price:$k('pfPrice').value,unit_label:$k('pfUnit').value,tags:$k('pfTags').value,image_url:$k('pfImg').value,featured:$k('pfFeat').checked,description:$k('pfDesc').value};
   if(editing&&Number(editing.base_price)!==Number(body.base_price)&&body.base_price!==''&&!confirm('¿Cambiar el precio de '+money(editing.base_price)+' a '+money(body.base_price)+'? Los pedidos anteriores no cambian.'))return;
   const r=await rpc('forma_admin_save_product',{p:body});await reload(true);editing=data.products.find(x=>x.id===r.id);panel='product';render();note(body.id?'Cambios guardados.':'Creado. Ahora podés agregarle variantes o tramos.')}catch(e){note(errText(e),true)}};
 root.querySelectorAll('[data-vsave]').forEach(b=>b.onclick=async()=>{const row=b.closest('[data-vrow]'),f=k=>row.querySelector('[data-f="'+k+'"]');
  try{await rpc('forma_admin_save_variant',{p:{id:b.dataset.vsave==='new'?null:b.dataset.vsave,product_id:editing.id,code:f('code').value,name:f('name').value,attributes:parseAttrs(f('attrs').value),
   price:f('price').value,min_qty:f('min').value,max_qty:f('max').value,active:f('active').checked}});await reload(true);editing=data.products.find(x=>x.id===editing.id);panel='product';render();note('Variante guardada.')}catch(e){note(errText(e),true)}});
 if($k('pfBarAdd'))$k('pfBarAdd').onclick=async()=>{try{await rpc('forma_admin_link_code',{p_code:$k('pfBar').value,p_internal:$k('pfBarTo').value,p_replace:false});await reload(true);editing=data.products.find(x=>x.id===editing.id);panel='product';render();note('Código vinculado.')}catch(e){note(errText(e),true)}};
 root.querySelectorAll('[data-csave]').forEach(b=>b.onclick=async()=>{const id=b.dataset.csave;try{await rpc('forma_admin_save_category',{p_id:id,p_name:root.querySelector('[data-cname="'+id+'"]').value,p_sort:Number(root.querySelector('[data-csort="'+id+'"]').value),p_active:root.querySelector('[data-cact="'+id+'"]').checked});await reload(true);panel='cats';render();note('Categoría guardada.')}catch(e){note(errText(e),true)}});
 if($k('ctAddCat'))$k('ctAddCat').onclick=async()=>{try{await rpc('forma_admin_save_category',{p_id:null,p_name:$k('ctNewCat').value});await reload(true);panel='cats';render();note('Categoría creada.')}catch(e){note(errText(e),true)}};
 if($k('ctFile'))$k('ctFile').onchange=async e=>{const f=e.target.files?.[0];if(f)$k('ctPaste').value=await f.text()};
 if($k('ctPreview'))$k('ctPreview').onclick=async()=>{try{importRows=parseSheet($k('ctPaste').value);const r=await rpc('forma_admin_import_articles',{p_rows:importRows,p_apply:false});showImport(r)}catch(e){note(errText(e),true)}};
}
function bindRows(root){
 root.querySelectorAll('[data-ct-edit]').forEach(b=>b.onclick=()=>{editing=data.products.find(p=>p.id===b.dataset.ctEdit);panel='product';render();window.scrollTo?.(0,0)});
 root.querySelectorAll('[data-ct-act]').forEach(b=>b.onclick=async()=>{const on=b.dataset.on==='1';if(!on&&!confirm('¿Desactivar? Deja de aparecer para vender; los pedidos y el historial se conservan.'))return;
  try{await rpc('forma_admin_set_active',{p_kind:'product',p_id:b.dataset.ctAct,p_active:on});await reload(true);render();note(on?'Activado.':'Desactivado.')}catch(e){note(errText(e),true)}});
}
function showImport(r){const out=$k('ctImportOut');out.innerHTML='<div class="notice"><b>'+r.validas+' fila(s) válidas</b> · '+r.con_error+' con error'+(r.aplicado?' · CARGADAS':'')+'</div>'+
 r.filas.map(f=>'<div class="row" style="gap:8px;padding:4px 0;border-bottom:1px solid var(--l)"><span>Fila '+f.fila+' · '+esc(f.codigo||'')+' · '+esc(f.nombre||'')+'</span><span class="'+(f.ok?'':'err')+'" style="padding:2px 6px">'+(f.ok?'OK'+(f.categoria_nueva?' (categoría nueva)':''):esc(f.error))+'</span></div>').join('')+
 (!r.aplicado&&r.validas>0?'<button class="btn y" id="ctApply" style="margin-top:8px">Cargar '+r.validas+' artículo(s) válidos</button>':'');
 if($k('ctApply'))$k('ctApply').onclick=async()=>{if(!confirm('¿Cargar '+r.validas+' artículo(s)? Las filas con error no se cargan.'))return;try{const a=await rpc('forma_admin_import_articles',{p_rows:importRows,p_apply:true});await reload(true);panel='import';render();showImport(a);note(a.validas+' artículo(s) cargados.')}catch(e){note(errText(e),true)}}}
async function open(){const root=$k('adminCatalog');if(!root)return;root.innerHTML='<div class="notice">Cargando catálogo…</div>';try{data=await rpc('forma_admin_catalog');render()}catch(e){root.innerHTML='<div class="err">'+esc(errText(e))+'</div>'}}
function init(){const tabs=document.querySelector('#adminSection .tabs');if(!tabs||$k('adminCatalogTab'))return;
 const b=document.createElement('button');b.className='tab';b.id='adminCatalogTab';b.textContent='Catálogo';tabs.insertBefore(b,tabs.children[1]||null);
 const box=document.createElement('div');box.id='adminCatalog';box.className='hide';$('adminSection').appendChild(box);
 b.addEventListener('click',()=>{document.querySelectorAll('#adminSection .tabs .tab').forEach(x=>x.classList.toggle('on',x===b));
  ['adminPrices','adminUsers','adminInventory','adminRecipes','adminReports','adminCodes'].forEach(id=>$(id)?.classList.add('hide'));box.classList.remove('hide');open()});
 tabs.addEventListener('click',e=>{if(e.target.classList?.contains('tab')&&e.target!==b)box.classList.add('hide')})}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();
})();
