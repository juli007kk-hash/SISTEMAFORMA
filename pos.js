// SISTEMA FORMA - Puesto de venta (POS V2): búsqueda y pedido a la vista al mismo tiempo, artículos físicos directos,
// configuradores según el servicio, trabajos agrupados (impresión + terminaciones), trabajos pausados por usuario y cierre como
// Presupuesto, Venta directa o Pedido con producción. Reutiliza el catálogo, el motor de precios del servidor (forma_price_quote),
// el alta de pedidos (formaSubmitOrder: cola, idempotencia), la caja individual y los tickets. El servidor sigue siendo la autoridad.
(function(){
'use strict';
const $p=id=>document.getElementById(id);
const uid=()=>session?.user?.id||'';
const r2=n=>Math.round((Number(n)+Number.EPSILON)*100)/100;
const VAL_LABEL={'adicional agua':'A prueba de agua (incluye la plancha)',base:'Común',holografico:'Holográfico'};
const blankState=()=>({mode:'venta',customer:{id:null,full_name:'',phone:'',address:''},delivery:0,installments:false,urgent:false,notes:''});
let st=blankState(),stOwner=null,list=[],sel=0,cat=null,cfg=null,server=null,busy=false,built=false,vTimer=null,vSeq=0,custTimer=null;

/* ---------- Estado por usuario (el carrito ya es por usuario: forma_cart) ---------- */
const stateKey=()=>'forma_pos_'+uid();
function loadState(){if(stOwner===uid())return;stOwner=uid();st={...blankState(),...STORE.get(stateKey(),{})};st.customer={...blankState().customer,...(st.customer||{})};cart=STORE.get('forma_cart',[]);cart.forEach(l=>{l.uid=l.uid||crypto.randomUUID();l.chk='pending'})}
function saveState(){if(uid())STORE.set(stateKey(),st)}
function saveCart(){STORE.set('forma_cart',cart);renderCart()}

/* ---------- Clasificación de productos ---------- */
const varsOf=p=>vars.filter(v=>v.product_id===p.id);
const stockOf=(pid,vid)=>window.formaStockFor?.(pid,vid||null)||null;
function kindOf(p){
 if(p.pricing_type==='quote')return 'quote';
 if(isPrint(p))return 'print';
 const vv=varsOf(p);
 if(!vv.length)return p.base_price==null?'quote':p.metadata?.min_qty?'opts':'direct';
 if(vv.length===1&&vv[0].min_qty==null&&vv[0].max_qty==null&&!isPack(vv[0])&&!ruleAddon(p)&&!isMeasure(p))return 'direct';
 return 'opts'}
const ACTION={direct:['dir','Se agrega directo'],print:['cfg','Elegir opciones'],opts:['cfg','Elegir opciones'],quote:['quo','Cotización especial']};
// Terminaciones de una impresión: por copia (productos que se cobran por medida de hojas: espiral, wire-o) o por hoja (plastificado,
// laminado), solo si existe la variante del mismo tamaño. Se leen del catálogo; el nombre del producto es respaldo de transición.
function finishes(size){if(!size)return [];const out=[];
 prods.forEach(f=>{const per=isMeasure(f)?'copy':(f.metadata?.finish==='per_sheet'||(f.metadata?.finish==null&&['plastificados','laminado-termico'].includes(f.slug)))?'sheet':null;
  if(per&&varsOf(f).some(v=>v.attributes?.tamano===size&&v.price!=null))out.push({id:f.id,p:f,per,label:per==='copy'?f.name+' por copia':f.name+' de cada hoja'})});return out}

/* ---------- Pantalla ---------- */
function build(){if(built||!$('homeSection'))return;built=true;
 const app=document.createElement('div');app.id='posApp';
 app.innerHTML='<div class="posTop"><div class="posModes"><button id="posMV" type="button">Venta rápida</button><button id="posMP" type="button">Presupuesto</button></div><span class="posSp"></span>'+
  '<button class="btn w posTb" id="posPausedBtn" type="button">Trabajos pausados (<span id="posNP">0</span>)</button><span class="posPill" id="posCash"></span></div>'+
  '<div class="posMain"><section class="posLeft"><div class="posSearchBar"><div class="posSearch"><span aria-hidden="true">🔎</span><input id="posQ" placeholder="Buscar por nombre, código o sinónimo — o escaneá" autocomplete="off" spellcheck="false"></div>'+
  '<div class="posHint">↑ ↓ para elegir · Enter agrega o abre las opciones · Esc cierra · el lector de códigos escribe acá</div></div>'+
  '<div class="posFreq" id="posFreq"></div><div class="posChips" id="posCats"></div><div id="posCfg" class="posCfg hide"></div>'+
  '<div class="posResults"><table><thead><tr><th>Código</th><th>Producto</th><th class="posHideSm">Se cobra por</th><th class="posNum">Precio</th><th>Stock</th><th>Al elegirlo</th><th></th></tr></thead><tbody id="posRows"></tbody></table></div></section>'+
  '<aside class="posRight" id="posPane"><div class="posCHead" id="posCHead"><h2>Pedido <span class="posTag" id="posTag">VENTA</span></h2><span id="posCount" class="posUnit"></span></div>'+
  '<div class="posCart" id="posCart"></div><div class="posKind hide" id="posKind"></div>'+
  '<div class="posCust"><input id="posName" placeholder="Cliente" autocomplete="off"><input id="posTel" placeholder="Teléfono" autocomplete="off"><div id="posCustRes" class="posCustRes"></div></div>'+
  '<details class="posMore" id="posMore"><summary>Entrega, cuotas, urgente y observaciones</summary><div class="posMoreBody"><select id="posDel"></select>'+
  '<label><input type="checkbox" id="posInst"> Cuotas (recargo según política vigente)</label><label><input type="checkbox" id="posUrg"> Pedido urgente</label>'+
  '<input id="posAddr" placeholder="Dirección de entrega" class="hide"><textarea id="posNotes" rows="2" maxlength="1500" placeholder="Observaciones del pedido"></textarea></div></details>'+
  '<div class="posTot" id="posTot"></div><div class="posActs"><button class="btn" id="posGo" type="button">Cobrar</button><button class="btn w" id="posPause" type="button">Pausar y atender a otro cliente</button></div></aside></div>';
 const sec=$('homeSection');sec.prepend(app);sec.classList.add('posOn');
 // Configuración de la ticketera (operacion.js): plegada en la barra del puesto.
 const tk=sec.querySelector('.uxCfg');if(tk)app.querySelector('.posTop').appendChild(tk);
 $p('posMV').onclick=()=>setMode('venta');$p('posMP').onclick=()=>setMode('pres');
 $p('posPausedBtn').onclick=showPaused;$p('posPause').onclick=pause;$p('posGo').onclick=go;
 $p('posCHead').onclick=()=>{if(matchMedia('(max-width:1099px)').matches)$p('posPane').classList.toggle('open')};
 const q=$p('posQ');q.oninput=()=>{cat=q.value.trim()?null:cat;doSearch()};q.onkeydown=searchKey;
 $p('posName').oninput=()=>{st.customer.full_name=$p('posName').value;if(st.customer.id&&!st.customer.full_name.trim())st.customer.id=null;saveState();findCustomers($p('posName').value)};
 $p('posTel').oninput=()=>{const c=st.customer;if(c.id&&phoneDigits($p('posTel').value)!==phoneDigits(c.phone_saved)){c.id=null;toast('Cambió el teléfono: se toma como otro cliente (si ese teléfono ya existe, se reutiliza).')}c.phone=$p('posTel').value;saveState();findCustomers($p('posTel').value)};
 $p('posDel').onchange=()=>{st.delivery=Number($p('posDel').value)||0;saveState();verify();render()};
 $p('posInst').onchange=()=>{st.installments=$p('posInst').checked;saveState();verify();render()};
 $p('posUrg').onchange=()=>{st.urgent=$p('posUrg').checked;saveState()};
 $p('posAddr').oninput=()=>{st.customer.address=$p('posAddr').value;saveState()};
 $p('posNotes').oninput=()=>{st.notes=$p('posNotes').value;saveState()};
 // El lector de códigos y el teclado escriben en la búsqueda del puesto (antes que el atajo de la pantalla anterior).
 document.addEventListener('keydown',e=>{if(!visible()||document.querySelector('.ov.open'))return;
  if(e.key==='Escape'&&cfg){e.preventDefault();e.stopImmediatePropagation();closeCfg();return}
  const t=e.target;if(t&&(t.tagName==='INPUT'||t.tagName==='TEXTAREA'||t.tagName==='SELECT'||t.isContentEditable))return;
  if(e.ctrlKey||e.metaKey||e.altKey)return;
  if(e.key.length===1){q.focus();q.select();e.stopImmediatePropagation()}else if(e.key==='Enter')e.stopImmediatePropagation()},true);
 window.addEventListener('online',()=>{if(visible())verify()});
}
const visible=()=>built&&!$('homeSection').classList.contains('hide');
function enter(){build();loadState();
 Promise.all([window.formaLoadStock?.(true),window.formaLoadCodes?.()]).then(()=>{doSearch();render()}).catch(()=>{});
 cashPill();writeForm();renderCats();doSearch();verify();render();setTimeout(()=>{if(!cfg)$p('posQ')?.focus()},60)}
function writeForm(){$p('posName').value=st.customer.full_name||'';$p('posTel').value=st.customer.phone||'';$p('posAddr').value=st.customer.address||'';$p('posNotes').value=st.notes||'';$p('posInst').checked=!!st.installments;$p('posUrg').checked=!!st.urgent;
 const dp=prods.find(x=>isDeliveryProduct(x)),dv=dp?varsOf(dp).filter(v=>v.price!=null):[];
 $p('posDel').innerHTML='<option value="0">Retiro en el local · $0</option>'+dv.map(v=>'<option value="'+esc(v.price)+'">'+esc(v.name)+' · '+money(v.price)+'</option>').join('');
 if(st.delivery&&!dv.some(v=>Number(v.price)===Number(st.delivery)))st.delivery=0;$p('posDel').value=String(st.delivery||0);if(st.delivery||st.installments||st.urgent||st.notes)$p('posMore').open=true}
function setMode(m){st.mode=m==='pres'?'pres':'venta';saveState();render();if(!cfg)$p('posQ').focus()}
async function cashPill(){const el=$p('posCash');if(!el)return;const r=profile?.role;
 if(r==='representative'||!['admin','seller'].includes(r)){el.textContent='';el.className='posPill hide';return}
 if(r==='seller'&&!profile.cash_access){el.textContent='Sin permiso de caja';el.className='posPill';return}
 const sh=await window.formaEnsureShift?.();el.className='posPill '+(sh?'ok':'bad');el.textContent=sh?'Mi caja: abierta':'Mi caja: cerrada';el.onclick=sh?null:()=>showSection('cash')}

/* ---------- Búsqueda, frecuentes y categorías ---------- */
function doSearch(){if(!built)return;const q=$p('posQ').value.trim();let a=prods.filter(p=>!isDeliveryProduct(p));
 if(q)a=a.map(p=>[p,searchScore(p,q)]).filter(x=>x[1]>0).sort((x,y)=>y[1]-x[1]||x[0].name.localeCompare(y[0].name)).map(x=>x[0]);
 else if(cat)a=a.filter(p=>p.category_id===cat);
 else{const f=a.filter(p=>p.metadata?.featured===true);if(f.length)a=f}
 list=a.slice(0,120);sel=0;renderRows();renderFreq()}
function renderCats(){const el=$p('posCats');if(!el)return;
 el.innerHTML='<button class="posChip'+(cat?'':' on')+'" data-cat="">Más vendidos</button>'+cats.filter(c=>c.slug!=='mas-vendidos').map(c=>'<button class="posChip'+(cat===c.id?' on':'')+'" data-cat="'+esc(c.id)+'">'+esc(c.name)+'</button>').join('');
 el.querySelectorAll('[data-cat]').forEach(b=>b.onclick=()=>{cat=b.dataset.cat||null;$p('posQ').value='';renderCats();doSearch()})}
function renderFreq(){const el=$p('posFreq');if(!el)return;const favs=STORE.get('forma_favs_'+uid(),[]),use=STORE.get('forma_usage_'+uid(),{});
 const ids=[...favs,...Object.entries(use).sort((a,b)=>b[1]-a[1]).map(x=>x[0])].filter((x,i,s)=>s.indexOf(x)===i);
 const ps=ids.map(id=>prods.find(p=>p.id===id)).filter(p=>p&&!isDeliveryProduct(p)).slice(0,10);
 el.innerHTML=ps.length?'<span class="posLbl">FRECUENTES</span>'+ps.map(p=>'<button class="posFq" data-fq="'+esc(p.id)+'">'+esc(p.name)+'</button>').join(''):'';el.classList.toggle('hide',!ps.length);
 el.querySelectorAll('[data-fq]').forEach(b=>b.onclick=()=>pick(prods.find(p=>p.id===b.dataset.fq)))}
function priceCell(p){const k=kindOf(p);if(k==='quote')return '<span class="posUnit">a cotizar</span>';const s=startPrice(p);if(s==null)return '—';return (varsOf(p).length>1?'<span class="posUnit">desde</span> ':'')+money(s)}
function stockCell(p){const s=stockOf(p.id,null);if(!s)return '<span class="posUnit">—</span>';const n=Number(s.stock)/Math.max(Number(s.units_per_sale)||1,0.001);
 return n<=0?'<span class="posStk none">Sin stock</span>':n<=Math.max(Number(s.min_stock)||0,5)?'<span class="posStk low">Quedan '+Math.floor(n)+'</span>':'<span class="posStk">'+Math.floor(n)+'</span>'}
function renderRows(){const el=$p('posRows');if(!el)return;
 el.innerHTML=list.map((p,i)=>{const a=ACTION[kindOf(p)];return '<tr class="posRow'+(i===sel?' sel':'')+'" data-i="'+i+'"><td class="posCode">'+esc(p.master_code||varsOf(p)[0]?.code||'')+'</td><td><b>'+esc(p.name)+'</b></td><td class="posUnit posHideSm">'+esc(unitLabel(p))+'</td><td class="posNum"><b>'+priceCell(p)+'</b></td><td>'+stockCell(p)+'</td><td><span class="posAct '+a[0]+'">'+a[1]+'</span></td><td><button class="posAdd" type="button" data-i="'+i+'" title="'+esc(a[1])+'">'+(a[0]==='dir'?'+':'›')+'</button></td></tr>'}).join('')||
  '<tr><td colspan="7" class="posEmpty">'+(prods.length?'No encontramos «'+esc($p('posQ').value)+'». Probá con otra palabra o con el código.':'Cargando el catálogo…')+'</td></tr>';
 el.querySelectorAll('tr.posRow').forEach(r=>r.onclick=()=>{sel=Number(r.dataset.i);pick(list[sel])});el.querySelector('tr.sel')?.scrollIntoView({block:'nearest'})}
async function searchKey(e){
 if(e.key==='ArrowDown'||e.key==='ArrowUp'){e.preventDefault();if(!list.length)return;sel=(sel+(e.key==='ArrowDown'?1:-1)+list.length)%list.length;renderRows();return}
 if(e.key==='Escape'){e.preventDefault();if(cfg)closeCfg();else if($p('posQ').value){$p('posQ').value='';doSearch()}return}
 if(e.key!=='Enter')return;e.preventDefault();const q=$p('posQ').value.trim();
 // Código exacto (lector, código interno o de variante): se agrega o abre sus opciones sin pasar por la lista.
 if(q){const hit=await window.formaFindCode?.(q);if(hit){$p('posQ').value='';doSearch();return pick(hit.p,hit.v)}}
 if(list[sel])pick(list[sel])}

/* ---------- Agregar ---------- */
function pick(p,v){if(!p)return;const k=kindOf(p);
 if(k==='direct')return addDirect(p,v||varsOf(p)[0]||null);
 const preset=v?Object.fromEntries(Object.entries(v.attributes||{}).filter(([x])=>x!=='tramo')):null;openCfg(p,null,preset,v?.min_qty||packQty(v?.attributes)||null)}
function mkLine(p,a,q,o={}){const s=priceLine(p,a,q);
 return{uid:crypto.randomUUID(),product_id:p.id,variant_id:s.variant?.id||null,product_name:p.name,product_code:s.code||p.master_code||null,configuration:{...a,...(o.extra||{})},
  quantity:q,unit_price:s.quote?null:s.price,line_total:s.quote?null:s.total,is_quote:!!s.quote,notes:o.notes||null,job:o.job||null,role:o.role||null,_cfg:o.cfg||null,chk:'pending'}}
function reprice(l){const p=prods.find(x=>x.id===l.product_id);if(!p)return;const a={};const keys=new Set(varsOf(p).flatMap(v=>Object.keys(v.attributes||{})));Object.entries(l.configuration||{}).forEach(([k,v])=>{if(keys.has(k)&&k!=='tramo')a[k]=v});
 const s=priceLine(p,a,Number(l.quantity));Object.assign(l,{variant_id:s.variant?.id||null,product_code:s.code||p.master_code||null,unit_price:s.quote?null:s.price,line_total:s.quote?null:s.total,is_quote:!!s.quote,chk:'pending',chkMsg:null})}
function addDirect(p,v){const s=stockOf(p.id,v?.id),same=cart.find(i=>i.product_id===p.id&&(i.variant_id||null)===(v?.id||null)&&!i.job&&!i.notes);
 const want=(same?Number(same.quantity):0)+1;
 if(s&&st.mode==='venta'){const units=Number(s.units_per_sale)||1;if(Number(s.stock)<units)return toast(p.name+': sin stock. No se puede vender ahora.',true);
  if(Number(s.stock)<want*units)toast(p.name+': quedan '+Math.floor(Number(s.stock)/units)+'. El sistema no deja confirmar más de lo disponible.',true)}
 const a=v?Object.fromEntries(Object.entries(v.attributes||{}).filter(([x])=>x!=='tramo')):{};
 if(same){same.quantity=want;reprice(same)}else cart.push(mkLine(p,a,1));
 saveCart();verify();render();if(!same||!s||Number(s.stock)>=want*(Number(s.units_per_sale)||1))toast((same?'Sumado: ':'Agregado: ')+p.name+(same?' (× '+want+')':''))}

/* ---------- Configuradores contextuales (también para EDITAR un trabajo sin duplicarlo) ---------- */
function openCfg(p,edit,preset,presetQty){const k=kindOf(p);
 const o=edit?JSON.parse(JSON.stringify(edit.cfg)):k==='print'?{attrs:{...(preset||{})},files:[1],copias:1,continuo:false,term:'',qty:1,notes:''}:k==='quote'?{desc:'',qty:presetQty||1}:{attrs:{...(preset||{})},qty:presetQty||Number(p.metadata?.min_qty)||1,notes:'',spp:''};
 cfg={p,k,o,edit};renderCfg();$p('posCfg').classList.remove('hide');setTimeout(()=>$p('posCfg').querySelector('input:not([type=checkbox]),textarea')?.focus(),30)}
function closeCfg(){cfg=null;$p('posCfg').classList.add('hide');$p('posCfg').innerHTML='';$p('posQ').focus()}
// Páginas de cada documento → caras impresas (lo que se cobra si el producto es por cara) y hojas físicas (papel y terminaciones).
// Doble faz: cada archivo redondea su última hoja, salvo que se imprima todo seguido como un único documento.
function calcPrint(o){const files=o.files.map(n=>Math.max(1,Math.floor(Number(n)||1))),pages=files.reduce((a,b)=>a+b,0),copias=Math.max(1,Math.floor(Number(o.copias)||1)),doble=o.attrs?.faz==='doble';
 const hpc=doble?(o.continuo&&files.length>1?Math.ceil(pages/2):files.reduce((a,b)=>a+Math.ceil(b/2),0)):pages;return{files,pages,copias,caras:pages*copias,hpc,hojas:hpc*copias}}
function normAttrs(p,a){const out={};attrOptions(p.id,a).forEach(([k,,v])=>out[k]=v);return out}
function buildLines(){const {p,k,o}=cfg,job=cfg.edit?.job||crypto.randomUUID();
 if(k==='quote')return[mkLine(p,{},Math.max(1,Math.floor(Number(o.qty)||1)),{notes:o.desc.trim(),job,role:'main',cfg:o})];
 o.attrs=normAttrs(p,o.attrs);
 if(k==='print'){const c=calcPrint(o),unit=p.metadata?.print_unit,q=unit==='cara'?c.caras:unit==='hoja'?c.hojas:Math.max(1,Math.floor(Number(o.qty)||1));
  const extra={archivos:c.files.length,paginas_por_archivo:c.files.join(' + '),paginas_por_copia:c.pages,copias:c.copias,caras:c.caras,hojas_por_copia:c.hpc,hojas_fisicas:c.hojas,...(o.continuo&&c.files.length>1?{documento_continuo:'sí'}:{})};
  const out=[mkLine(p,o.attrs,q,{extra,notes:o.notes?.trim()||null,job,role:'main',cfg:o})];
  const f=finishes(printSize(p,o.attrs)).find(x=>x.id===o.term);
  if(f){const a={tamano:printSize(p,o.attrs)};
   if(f.per==='copy')for(let i=1;i<=c.copias;i++)out.push(mkLine(f.p,a,c.hpc,{extra:{hojas_por_copia:c.hpc,copia:i+' de '+c.copias},job,role:'term'}));
   else out.push(mkLine(f.p,a,c.hojas,{extra:{hojas_fisicas:c.hojas},job,role:'term'}))}
  return out}
 const pack=packQty(o.attrs),q=pack||Math.max(1,Math.floor(Number(o.qty)||1)),spp=Math.floor(Number(o.spp)||0);
 return[mkLine(p,o.attrs,q,{extra:spp>0?{stickers_por_plancha:spp}:{},notes:o.notes?.trim()||null,job,role:'main',cfg:o})]}
const seg=(name,vals,cur,labels)=>'<div class="posSeg" data-seg="'+esc(name)+'">'+vals.map((v,i)=>'<button type="button" class="'+(String(v)===String(cur)?'on':'')+'" data-v="'+esc(v)+'">'+esc(labels?labels[i]:v)+'</button>').join('')+'</div>';
function renderCfg(){const {p,k,o,edit}=cfg;let h='<div class="posCfgRow posBetween"><h3>'+(edit?'Editar: ':'')+esc(p.name)+' <span class="posUnit">· se cobra por '+esc(k==='quote'?'trabajo cotizado':unitLabel(p))+'</span></h3><button class="posX" id="posCfgX" type="button" title="Cerrar (Esc)">✕</button></div>';
 if(p.description)h+='<div class="posUnit">'+esc(p.description)+'</div>';
 if(k==='quote'){h+='<div class="notice">No tiene precio de lista: queda <b>a cotizar</b> y se guarda como presupuesto. Administración carga el importe.</div>'+
   '<div class="posCfgRow"><div class="posF posGrow"><label>Qué necesita el cliente</label><textarea id="posDesc" rows="2" maxlength="900" placeholder="Ej. 80 invitaciones 10x15, papel opalina, 2 diseños">'+esc(o.desc)+'</textarea></div><div class="posF"><label>Cantidad</label><input data-n="qty" type="number" min="1" value="'+esc(o.qty)+'"></div></div>'}
 else{o.attrs=normAttrs(p,o.attrs);const opts=attrOptions(p.id,o.attrs);h+='<div class="posCfgRow">';
  opts.forEach(([key,vals,val])=>{const lbl=ATTR_LABEL[key]||key;if(vals.length<2&&!['cantidad','hojas'].includes(key)){h+='<div class="posF"><label>'+esc(lbl)+'</label><b class="posFixed">'+esc(VAL_LABEL[val]||val)+'</b></div>';return}
   h+='<div class="posF"><label>'+esc(lbl)+'</label>'+seg(key,vals,val,vals.map(v=>key==='cantidad'?v+' unidades':key==='hojas'?v+' hojas':VAL_LABEL[v]||v))+'</div>'});h+='</div>'}
 if(k==='print'){const c=calcPrint(o),unit=p.metadata?.print_unit,fin=finishes(printSize(p,o.attrs));if(o.term&&!fin.some(f=>f.id===o.term))o.term='';
  h+='<div class="posF"><label>Páginas de cada archivo</label><div class="posFiles">'+c.files.map((n,i)=>'<span class="posFile">Archivo '+(i+1)+' <input data-file="'+i+'" type="number" min="1" value="'+n+'"> pág.'+(c.files.length>1?'<button class="posX sm" type="button" data-rmf="'+i+'" title="Quitar archivo">✕</button>':'')+'</span>').join('')+'<button class="btn w posSmallBtn" id="posAddFile" type="button">+ Otro archivo</button></div></div>'+
   '<div class="posCfgRow"><div class="posF"><label>Copias de todo</label><input data-n="copias" type="number" min="1" value="'+c.copias+'"></div>'+
   (o.attrs.faz==='doble'&&c.files.length>1?'<div class="posF"><label>&nbsp;</label><label class="posCheck"><input type="checkbox" id="posCont"'+(o.continuo?' checked':'')+'> Imprimir todo seguido (un solo documento)</label></div>':'')+
   (fin.length?'<div class="posF"><label>Terminación</label>'+seg('term',['',...fin.map(f=>f.id)],o.term,['Ninguna',...fin.map(f=>f.label)])+'</div>':'')+'</div>'+
   (unit?'':'<div class="notice">Administración todavía no indicó si este servicio se cobra <b>por cara</b> o <b>por hoja</b>: cargá a mano la cantidad a cobrar.</div><div class="posF"><label>Cantidad a cobrar</label><input data-n="qty" type="number" min="1" value="'+esc(o.qty)+'"></div>')}
 if(k==='opts'){const pack=packQty(o.attrs),min=Number(p.metadata?.min_qty)||0;
  if(!pack)h+='<div class="posCfgRow"><div class="posF"><label>Cantidad ('+esc(unitLabel(p))+')</label><input data-n="qty" type="number" min="1" value="'+esc(o.qty)+'"></div>'+(p.slug==='stickers-etiquetas'?'<div class="posF"><label>Stickers por plancha (dato de producción)</label><input data-n="spp" type="number" min="1" value="'+esc(o.spp||'')+'"></div>':'')+'</div>';
  else h+='<div class="posUnit">Paquete cerrado de '+pack+': se cobra una vez.</div>';
  if(min&&!pack&&Number(o.qty)<min)h+='<div class="notice">El catálogo indica un mínimo de '+min+'. Revisalo con el cliente.</div>'}
 if(k!=='quote')h+='<div class="posF"><label>Indicaciones para producción (opcional)</label><input id="posItemNotes" maxlength="300" value="'+esc(o.notes||'')+'" placeholder="Archivo, papel, terminación…"></div>';
 h+='<div class="posCfgRow posBetween"><div class="posCalc" id="posCalc"></div><button class="btn y" id="posCfgAdd" type="button">'+(edit?'Guardar cambios':'Agregar al pedido')+' (Enter)</button></div>';
 const el=$p('posCfg');el.innerHTML=h;$p('posCfgX').onclick=closeCfg;drawCalc();
 el.querySelectorAll('[data-seg] button').forEach(b=>b.onclick=()=>{const n=b.parentElement.dataset.seg;if(n==='term')o.term=b.dataset.v;else{o.attrs[n]=b.dataset.v;const ks=Object.keys(o.attrs);o.attrs=Object.fromEntries(ks.slice(0,ks.indexOf(n)+1).map(x=>[x,o.attrs[x]]))}if(o.attrs?.faz!=='doble')o.continuo=false;renderCfg()});
 el.querySelectorAll('[data-n]').forEach(i=>i.oninput=()=>{o[i.dataset.n]=i.value;drawCalc()});
 el.querySelectorAll('[data-file]').forEach(i=>i.oninput=()=>{o.files[Number(i.dataset.file)]=i.value;drawCalc()});
 el.querySelectorAll('[data-rmf]').forEach(b=>b.onclick=()=>{o.files.splice(Number(b.dataset.rmf),1);renderCfg()});
 if($p('posAddFile'))$p('posAddFile').onclick=()=>{o.files.push(1);renderCfg();el.querySelector('[data-file="'+(o.files.length-1)+'"]')?.select()};
 if($p('posCont'))$p('posCont').onchange=e=>{o.continuo=e.target.checked;drawCalc()};
 if($p('posDesc'))$p('posDesc').oninput=e=>{o.desc=e.target.value};
 if($p('posItemNotes'))$p('posItemNotes').oninput=e=>{o.notes=e.target.value};
 el.querySelectorAll('input').forEach(i=>i.addEventListener('keydown',e=>{if(e.key==='Enter'){e.preventDefault();cfgAdd()}}));
 $p('posCfgAdd').onclick=cfgAdd}
function drawCalc(){const box=$p('posCalc');if(!box||!cfg)return;const ls=buildLines();let tot=0,q=false;
 let h='';if(cfg.k==='print'){const c=calcPrint(cfg.o);h+='Páginas por copia: <b>'+c.pages+'</b> · Copias: <b>'+c.copias+'</b> · Caras impresas: <b>'+c.caras+'</b> · Hojas físicas: <b>'+c.hojas+'</b> ('+c.hpc+' por copia)<br>'}
 h+=groupRows(ls).map(g=>{if(g.quote)q=true;else tot+=g.total;return esc(g.name)+': '+esc(g.explain)+(g.quote?' · <b>'+(g.missing?'sin precio de lista':'a cotizar')+'</b>':' = <b>'+money(g.total)+'</b>')}).join('<br>');
 if(ls.length>1)h+='<br>Total del trabajo: <b>'+(q?'parcial ':'')+money(tot)+'</b>';
 box.innerHTML=h+'<div class="posUnit">Cálculo con la lista de precios vigente. El sistema confirma el precio oficial al agregarlo.</div>'}
function cfgAdd(){if(!cfg)return;const {k,o,edit}=cfg;
 if(k==='quote'&&!o.desc.trim())return toast('Describí qué necesita el cliente para poder cotizarlo.',true);
 const ls=buildLines();
 const toPres=ls.some(l=>l.is_quote)&&st.mode==='venta';if(toPres){st.mode='pres';saveState()}
 if(edit){const at=cart.findIndex(l=>l.job===edit.job);cart=cart.filter(l=>l.job!==edit.job);cart.splice(at<0?cart.length:at,0,...ls);toast('Trabajo actualizado: se recalculó con el precio oficial.')}
 else{cart.push(...ls);toast('Agregado: '+ls[0].product_name+(toPres?'. Lo que se cotiza va en un Presupuesto: cambié el modo.':''),toPres)}
 saveCart();verify();render();closeCfg()}

/* ---------- Pedido: renglones agrupados por trabajo ---------- */
// Las terminaciones por copia (un renglón por copia) se muestran juntas; siguen siendo renglones del mismo trabajo.
function groupRows(ls){const out=[];
 ls.forEach(l=>{const last=out[out.length-1];if(last&&l.role==='term'&&last.role==='term'&&last.job===l.job&&last.product_id===l.product_id){last.lines.push(l);last.total+=Number(l.line_total||0);last.quote=last.quote||l.is_quote;return}
  out.push({lines:[l],job:l.job,role:l.role,product_id:l.product_id,name:l.product_name,total:Number(l.line_total||0),quote:!!l.is_quote,missing:false})});
 out.forEach(g=>{const l=g.lines[0],p=prods.find(x=>x.id===l.product_id),v=vars.find(x=>x.id===l.variant_id);g.missing=g.quote&&p?.pricing_type!=='quote';
  g.explain=g.quote?(g.missing?'sin precio de lista para esta combinación':'a cotizar'):g.lines.length>1?g.lines.length+' × '+money(l.line_total)+' ('+Number(l.quantity)+' hojas cada una)':p?priceExplain(p,{variant:v,price:Number(l.unit_price)},Number(l.quantity)):''});
 return out}
function lineDetail(l){const c=l.configuration||{};
 if(c.caras!=null){const a=[c.faz==='doble'?'Doble faz':c.faz==='simple'?'Simple faz':c.faz,c.color,c.formato,c.gramaje].filter(Boolean);
  return a.join(' · ')+' · '+c.archivos+' archivo(s): '+c.paginas_por_archivo+' pág.'+(c.documento_continuo?' (todo seguido)':'')+' · '+c.copias+' copia(s) · '+c.caras+' caras · '+c.hojas_fisicas+' hojas físicas ('+c.hojas_por_copia+' por copia)'}
 if(c.copia)return c.hojas_por_copia+' hojas por copia';if(l.role==='term'&&c.hojas_fisicas)return c.hojas_fisicas+' hojas';
 return Object.entries(c).filter(([k])=>!['trabajo','parte'].includes(k)).map(([k,v])=>(ATTR_LABEL[k]||(k==='stickers_por_plancha'?'Stickers por plancha':k))+': '+(VAL_LABEL[v]||v)).join(' · ')}
function qtyText(g){const l=g.lines[0],p=prods.find(x=>x.id===l.product_id),c=l.configuration||{};
 if(g.lines.length>1)return g.lines.length+' copias';if(c.caras!=null&&p?.metadata?.print_unit==='cara')return Number(l.quantity)+' caras impresas';if(c.caras!=null&&p?.metadata?.print_unit==='hoja')return Number(l.quantity)+' hojas';
 return Number(l.quantity)+' '+plural(l.unit_label||unitLabel(p),Number(l.quantity))}
// Plural de la unidad de cobro: «unidad» → «unidades», «hoja a encuadernar» → «hojas a encuadernar».
function plural(u,q){if(q===1||!u)return u||'';const w=u.split(' ');w[0]=w[0]+(/[aeiouáéíóú]$/i.test(w[0])?'s':'es');return w.join(' ')}
const CHK={pending:['posWait','verificando precio oficial…'],offline:['posWarn','sin conexión: el precio se confirma al enviar'],error:['posBad','no se pudo verificar el precio oficial · <button class="posLnk" type="button" data-retry>Reintentar</button>'],bad:['posBad','']};
function badge(g){const ls=g.lines,b=ls.find(l=>l.chk==='bad');if(b)return '<div class="posBad">✕ '+esc(b.chkMsg||'No válido')+'</div>';
 for(const s of ['error','pending','offline'])if(ls.some(l=>l.chk===s))return '<div class="'+CHK[s][0]+'">'+CHK[s][1]+'</div>';
 if(g.quote)return '<div class="posWarn">'+(g.missing?'Sin precio de lista: a cotizar':'A cotizar: lo carga administración')+'</div>';
 const m=ls.find(l=>l.chkMsg);return '<div class="posOk">✓ precio oficial'+(m?' · '+esc(m.chkMsg):'')+'</div>'}
function render(){if(!built)return;const pres=st.mode==='pres',k=opKind(),t=totals();
 $p('posMV').className=pres?'':'on venta';$p('posMP').className=pres?'on pres':'';$p('posTag').textContent=pres?'PRESUPUESTO':'VENTA';$p('posTag').className='posTag'+(pres?' pres':'');
 const rows=groupRows(cart);
 $p('posCart').innerHTML=rows.length?rows.map(g=>{const l=g.lines[0],child=g.role==='term',direct=!l.job,editable=l.role==='main'&&l._cfg;
  return '<div class="posLine'+(child?' child':'')+'"><div class="posTop1"><span class="posNm">'+(child?'↳ ':'')+esc(g.name)+(g.lines.length>1?' × '+g.lines.length:'')+'</span>'+(child?'':'<span>'+(editable?'<button class="posLnk" type="button" data-ed="'+esc(l.uid)+'">Editar</button>':'')+'<button class="posX" type="button" data-del="'+esc(l.uid)+'" title="Quitar">✕</button></span>')+'</div>'+
   (lineDetail(l)?'<div class="posDet">'+esc(lineDetail(l))+'</div>':'')+(l.notes?'<div class="posDet">'+(p0(l)?.pricing_type==='quote'?'Pedido: ':'Indicaciones: ')+esc(l.notes)+'</div>':'')+
   '<div class="posBot">'+(direct?'<span class="posQty"><button type="button" data-dq="'+esc(l.uid)+'">−</button><input data-q="'+esc(l.uid)+'" value="'+Number(l.quantity)+'" inputmode="numeric"><button type="button" data-iq="'+esc(l.uid)+'">+</button><span class="posUnit">'+esc(plural(unitLabel(p0(l)),Number(l.quantity)))+'</span></span>':'<span class="posUnit">'+esc(qtyText(g))+'</span>')+
   '<span class="posNum">'+(g.quote?'<b>A cotizar</b>':'<span class="posUnit">'+esc(g.explain)+'</span> <b>'+money(g.total)+'</b>')+'</span></div>'+badge(g)+'</div>'}).join('')
  :'<div class="posEmpty">El pedido está vacío.<br>Buscá un producto o escaneá un código.</div>';
 const kd=$p('posKind');kd.className='posKind '+(k||'')+(k?'':' hide');
 kd.innerHTML=k==='dir'?(st.delivery?'<b>Venta directa con envío:</b> se cobra el total; el envío se registra en Entregas.':'<b>Venta directa:</b> artículos con stock. Se cobra el total y se entrega ahora.'):
  k==='prod'?'<b>Pedido con producción:</b> se cobra al menos la seña ('+money(t.dep)+'). Se entrega completo cuando esté listo; no queda como entregado.'+(cart.some(l=>stockOf(l.product_id,l.variant_id))?' Los artículos con stock se reservan y se entregan con el pedido.':''):
  k==='pres'?'<b>Presupuesto:</b> no cobra ni va a producción. Lo enviás por WhatsApp desde Presupuestos.'+(t.quote?' Tiene renglones a cotizar.':''):'';
 if(k==='prod'&&t.quote)kd.innerHTML='<b>Tiene renglones a cotizar:</b> no se puede cobrar. <button class="posLnk" type="button" id="posToPres">Pasar a Presupuesto</button>';
 $p('posToPres')&&($p('posToPres').onclick=()=>setMode('pres'));
 $p('posTot').innerHTML='<div class="r"><span>Subtotal</span><b>'+money(t.sub)+(t.quote?' + a cotizar':'')+'</b></div>'+(t.del?'<div class="r"><span>Envío</span><span>'+money(t.del)+'</span></div>':'')+(t.sur?'<div class="r"><span>Recargo por cuotas</span><span>'+money(t.sur)+'</span></div>':'')+
  (k==='prod'||k==='pres'?'<div class="r posUnit"><span>'+(pres?'Seña para confirmar':'Seña mínima para producir')+'</span><span>'+money(t.dep)+'</span></div>':'')+'<div class="r big"><span>Total</span><span>'+money(t.tot)+(t.quote?' *':'')+'</span></div>'+
  (cart.length?'<div class="posUnit">'+(t.verified?'✓ Totales confirmados por el sistema':navigator.onLine?'Verificando con el sistema…':'Sin conexión: el sistema confirma al enviar')+'</div>':'');
 $p('posCount').textContent=rows.filter(g=>g.role!=='term').length+' producto(s) · '+money(t.tot);
 $p('posName').placeholder=pres?'Cliente *':'Cliente (opcional)';$p('posTel').placeholder=pres?'Teléfono *':'Teléfono';$p('posAddr').classList.toggle('hide',!st.delivery);
 const g=$p('posGo'),bad=cart.some(l=>['bad','error'].includes(l.chk)),wait=cart.some(l=>l.chk==='pending')&&navigator.onLine;
 g.className='btn'+(pres?' posBlue':'');g.disabled=!cart.length||busy||bad||wait||(!pres&&t.quote);
 g.textContent=!cart.length?(pres?'Guardar presupuesto':'Cobrar'):cart.some(l=>l.chk==='error')?'Falta verificar los precios':bad?'Corregí los renglones marcados':wait?'Verificando precios…':pres?'Guardar presupuesto':t.quote?'Tiene renglones a cotizar':k==='dir'?'Cobrar '+money(t.tot)+(st.delivery?'':' y entregar'):'Cobrar y confirmar pedido';
 $p('posCart').querySelectorAll('[data-del]').forEach(b=>b.onclick=()=>{const l=cart.find(x=>x.uid===b.dataset.del);if(!l)return;cart=cart.filter(x=>l.job?x.job!==l.job:x.uid!==l.uid);if(cfg?.edit?.job&&cfg.edit.job===l.job)closeCfg();saveCart();verify();render()});
 $p('posCart').querySelectorAll('[data-ed]').forEach(b=>b.onclick=()=>{const l=cart.find(x=>x.uid===b.dataset.ed);const p=p0(l);if(p)openCfg(p,{job:l.job,cfg:l._cfg})});
 const setQ=(id,q)=>{const l=cart.find(x=>x.uid===id);if(!l)return;l.quantity=Math.max(1,Math.floor(Number(q)||1));reprice(l);saveCart();verify();render()};
 $p('posCart').querySelectorAll('[data-iq]').forEach(b=>b.onclick=()=>{const l=cart.find(x=>x.uid===b.dataset.iq);if(l)setQ(l.uid,Number(l.quantity)+1)});
 $p('posCart').querySelectorAll('[data-dq]').forEach(b=>b.onclick=()=>{const l=cart.find(x=>x.uid===b.dataset.dq);if(l)setQ(l.uid,Number(l.quantity)-1)});
 $p('posCart').querySelectorAll('[data-q]').forEach(i=>i.onchange=()=>setQ(i.dataset.q,i.value));
 $p('posCart').querySelectorAll('[data-retry]').forEach(b=>b.onclick=()=>{cart.forEach(l=>{if(l.chk==='error')l.chk='pending'});render();verify()});
 $p('posNP').textContent=drafts().length}
const p0=l=>prods.find(x=>x.id===l?.product_id);
function opKind(){if(!cart.length)return null;if(st.mode==='pres')return 'pres';return cart.every(l=>stockOf(l.product_id,l.variant_id))?'dir':'prod'}
// Totales: los del servidor cuando todos los renglones están verificados; si no, el mismo cálculo con la política vigente.
function totals(){const sub=r2(cart.reduce((s,l)=>s+Number(l.line_total||0),0)),del=Number(st.delivery)||0,sur=st.installments?r2((sub+del)*.12):0,tot=r2(sub+del+sur);
 const t={sub,del,sur,tot,dep:r2(productionRequired(tot)),quote:cart.some(l=>l.is_quote),verified:false};
 if(server&&server.ok&&cart.length&&cart.every(l=>l.chk==='ok')&&Math.abs(Number(server.subtotal)-sub)<0.01&&Number(server.delivery_amount)===del)Object.assign(t,{sur:Number(server.surcharge),tot:Number(server.total),dep:Number(server.deposit_required),verified:true});
 return t}

/* ---------- Validación con el servidor (forma_price_quote: tramo, paquete, reglas y totales) ---------- */
const sig=l=>JSON.stringify([l.product_id,Number(l.quantity),l.configuration]);
function serverItem(l){return vars.some(v=>v.product_id===l.product_id)?{product_id:l.product_id,attributes:l.configuration||{},quantity:Number(l.quantity)}:{product_id:l.product_id,quantity:Number(l.quantity)}}
function verify(){clearTimeout(vTimer);vTimer=setTimeout(runVerify,180)}
async function runVerify(){const seq=++vSeq;server=null;
 if(!cart.length){render();return}
 if(!navigator.onLine){cart.forEach(l=>{if(l.chk!=='ok')l.chk='offline'});render();return}
 const snap=cart.map(l=>({uid:l.uid,sig:sig(l)}));
 try{await ensureSession();const r=await req('/rest/v1/rpc/forma_price_quote',{method:'POST',body:JSON.stringify({p_items:cart.map(serverItem),p_options:{delivery_amount:Number(st.delivery)||0,installments:!!st.installments}})});
  if(seq!==vSeq)return;
  (r.items||[]).slice(0,snap.length).forEach((x,i)=>{const l=cart.find(c=>c.uid===snap[i].uid);if(!l||sig(l)!==snap[i].sig)return;
   if(!x.ok){l.chk='bad';l.chkMsg=x.error||'No válido';return}
   const before=l.is_quote?null:Number(l.line_total);
   l.is_quote=!!x.quote;l.unit_price=x.quote?null:Number(x.unit_price);l.line_total=x.quote?null:Number(x.line_total);
   if('variant_id' in x)l.variant_id=x.variant_id||null;if(x.code)l.product_code=x.code;if(x.unit_label)l.unit_label=x.unit_label;
   l.chk='ok';l.chkMsg=before!=null&&!l.is_quote&&Math.abs(before-l.line_total)>0.01?'precio actualizado por el sistema':null});
  server=r;if((r.items||[]).length>snap.length&&r.items.slice(snap.length).some(x=>!x.ok))toast('El costo de envío elegido ya no existe: elegí otro.',true);
  STORE.set('forma_cart',cart);renderCart();
 }catch(e){if(seq!==vSeq)return;const off=isNetworkFailure(e);cart.forEach(l=>{if(l.chk==='pending'||off)l.chk=off?'offline':'error'})}
 render()}

/* ---------- Clientes frecuentes ---------- */
const phoneDigits=s=>String(s||'').replace(/\D/g,'').replace(/^(00)?(54)?9?0?/,'').slice(-10);
function findCustomers(q){clearTimeout(custTimer);const box=$p('posCustRes');q=String(q||'').trim();if(q.length<3||st.customer.id||!['admin','seller'].includes(profile?.role)||!navigator.onLine){box.innerHTML='';return}
 custTimer=setTimeout(async()=>{let r=[];try{await ensureSession();r=await req('/rest/v1/rpc/forma_customer_search',{method:'POST',body:JSON.stringify({p_q:q})})}catch{}
  box.innerHTML=(r||[]).slice(0,5).map((c,i)=>'<button type="button" class="posCustRow" data-ci="'+i+'"><b>'+esc(c.full_name)+'</b> <span class="posUnit">'+esc(c.phone||'sin teléfono')+' · '+Number(c.orders_count||0)+' compra(s)</span></button>').join('');
  box.querySelectorAll('[data-ci]').forEach(b=>b.onclick=()=>{const c=r[Number(b.dataset.ci)];st.customer={id:c.id,full_name:c.full_name||'',phone:c.phone||'',phone_saved:c.phone||'',address:c.address||''};saveState();writeForm();box.innerHTML='';toast('Cliente frecuente: '+c.full_name)})},350)}

/* ---------- Trabajos pausados: por usuario, se MUEVEN al retomar (nunca se copian) ---------- */
// Mismo lugar que los borradores anteriores (forma_drafts, filtrados por cuenta): los existentes también se pueden retomar.
function drafts(){return STORE.get('forma_drafts',[]).filter(d=>d.actor_id&&d.actor_id===uid())}
function saveDrafts(own){const others=STORE.get('forma_drafts',[]).filter(d=>d.actor_id!==uid());STORE.set('forma_drafts',[...others,...own])}
function pauseCurrent(){if(!cart.length||!uid())return false;const c=st.customer,list=drafts();
 list.unshift({id:crypto.randomUUID(),actor_id:uid(),saved_at:new Date().toISOString(),cart:cart.map(l=>({...l,chk:'pending'})),pos:JSON.parse(JSON.stringify(st)),
  form:{customerName:c.full_name||'',customerPhone:c.phone||'',customerAddress:c.address||'',notes:st.notes||'',deliverySelect:String(st.delivery||0),paidAmount:'0',newOrderStatus:'presupuesto'},urgent:st.urgent,installments:st.installments,
  customer:c.id?{id:c.id,full_name:c.full_name,phone:c.phone,address:c.address}:null,label:(c.full_name||'Sin cliente')+' · '+money(cart.reduce((s,l)=>s+Number(l.line_total||0),0))});
 saveDrafts(list.slice(0,30));window.formaOnDrafts?.(drafts().length);return true}
function clearWork(){cart=[];st=blankState();saveState();saveCart();server=null;if(built){writeForm();$p('posCustRes').innerHTML='';$p('posQ').value='';cat=null;renderCats();doSearch()}}
function pause(){if(!pauseCurrent())return toast('No hay nada para pausar.');clearWork();closeCfg();render();toast('Trabajo pausado. Lo retomás desde «Trabajos pausados».')}
function showPaused(){closeDrawer();const d=document.createElement('div');d.className='posDrawer';d.id='posDrawer';const ls=drafts();
 d.innerHTML='<div class="posBetween posCfgRow"><h3>Mis trabajos pausados</h3><button class="posX" type="button" id="posDX">✕</button></div><div class="posUnit">Solo los tuyos, guardados en este equipo. Al retomarlo sale de esta lista. Los presupuestos ya guardados están en «Presupuestos».</div>'+
  (ls.length?ls.map(w=>{const items=(w.cart||[]).filter(l=>l.role!=='term');return '<div class="posLine"><div class="posTop1"><span class="posNm">'+esc(w.pos?.customer?.full_name||w.form?.customerName||'Sin cliente')+'</span><b>'+money((w.cart||[]).reduce((t,l)=>t+Number(l.line_total||0),0))+'</b></div>'+
   '<div class="posDet">'+((w.pos?.mode||'venta')==='pres'?'Presupuesto':'Venta')+' · '+items.length+' producto(s) · '+new Date(w.saved_at).toLocaleString('es-AR',{day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit'})+'</div><div class="posBot"><button class="btn bad posSmallBtn" type="button" data-pdel="'+esc(w.id)+'">Eliminar</button><button class="btn y posSmallBtn" type="button" data-prec="'+esc(w.id)+'">Retomar</button></div></div>'}).join(''):'<div class="posEmpty">No tenés trabajos pausados.</div>');
 document.body.appendChild(d);$p('posDX').onclick=closeDrawer;
 d.querySelectorAll('[data-prec]').forEach(b=>b.onclick=()=>recover(b.dataset.prec));
 d.querySelectorAll('[data-pdel]').forEach(b=>b.onclick=()=>{if(!confirm('¿Eliminar este trabajo pausado? No se puede recuperar.'))return;saveDrafts(drafts().filter(x=>x.id!==b.dataset.pdel));window.formaOnDrafts?.(drafts().length);showPaused();render()})}
function closeDrawer(){$p('posDrawer')?.remove()}
function recover(id){const w=drafts().find(x=>x.id===id);if(!w)return;
 saveDrafts(drafts().filter(x=>x.id!==id));const had=pauseCurrent();
 cart=(w.cart||[]).map(l=>({...l,uid:l.uid||crypto.randomUUID(),chk:'pending'}));
 st=w.pos?{...blankState(),...w.pos}:{...blankState(),mode:'pres',customer:{id:w.customer?.id||null,full_name:w.form?.customerName||'',phone:w.form?.customerPhone||'',phone_saved:w.customer?.phone||'',address:w.form?.customerAddress||''},delivery:Number(w.form?.deliverySelect)||0,installments:!!w.installments,urgent:!!w.urgent,notes:w.form?.notes||''};
 saveState();saveCart();closeDrawer();closeCfg();writeForm();verify();render();window.formaOnDrafts?.(drafts().length);
 toast('Trabajo retomado: se recalcula con los precios oficiales vigentes'+(had?' (el que tenías en curso quedó pausado)':'')+'.')}

/* ---------- Cierre: presupuesto (sin cobro), venta directa (total) o pedido con producción (seña mínima o total) ---------- */
function canCollect(){const r=profile?.role;return r==='admin'||r==='representative'||(r==='seller'&&!!profile?.cash_access)}
function payload(status,paid,parts){const t=totals(),c=st.customer,del=Number(st.delivery)||0;
 const multi=[...new Set(cart.map(l=>l.job).filter(j=>j&&cart.filter(x=>x.job===j).length>1))];
 const items=cart.map(l=>{const conf={...(l.configuration||{})};if(l.job&&multi.includes(l.job)){conf.trabajo=multi.indexOf(l.job)+1;conf.parte=l.role==='term'?'terminación':'principal'}
  return{product_id:l.product_id,variant_id:l.variant_id||null,product_name:l.product_name,product_code:l.product_code||null,configuration:conf,quantity:Number(l.quantity),unit_price:l.is_quote?null:l.unit_price,line_total:l.is_quote?null:l.line_total,is_quote:!!l.is_quote,notes:l.notes||null}});
 const p={customer:{id:c.id||null,full_name:(c.full_name||'').trim()||'Consumidor final',phone:(c.phone||'').trim()||null,instagram:null,email:null,address:(c.address||'').trim()||null},
  order:{status,delivery_type:del?'delivery':'retiro',delivery_amount:del,subtotal:t.sub,surcharge_amount:t.sur,installments:!!st.installments,total:t.tot,deposit_required:t.dep,paid_amount:r2(paid),balance_due:r2(t.tot-paid),notes:((st.urgent?'[URGENTE] ':'')+(st.notes||'').trim()).trim()||null},
  items,payment_method_id:parts[0]?.payment_method_id||null};
 if(parts.length>1)p.payments=parts.map(x=>({payment_method_id:x.payment_method_id,amount:r2(x.amount)}));
 return p}
function go(){if(!cart.length||busy)return;const k=opKind(),t=totals();
 if(k==='pres'){if(!(st.customer.full_name||'').trim()||!(st.customer.phone||'').trim()){toast('Para guardar el presupuesto faltan el nombre y el teléfono del cliente.',true);($p('posName').value.trim()?$p('posTel'):$p('posName')).focus();return}
  return send(payload('presupuesto',0,[]),k,{parts:[]})}
 if(t.quote)return;openPay(k,t)}
function openPay(k,t){const cash=methods.find(m=>m.code==='cash')||methods[0],min=k==='dir'?t.tot:t.dep,collect=canCollect();let parts=[{m:cash?.id,a:t.tot}],shift='?',err='',recv='',paying=false;
 const ov=document.createElement('div');ov.className='ov open posOv';ov.id='posPayOv';document.body.appendChild(ov);
 const mname=id=>methods.find(m=>m.id===id)?.name||'Medio',needsVer=id=>['transfer','qr'].includes(methods.find(m=>m.id===id)?.code);
 const draw=()=>{const paid=r2(parts.reduce((s,x)=>s+Number(x.a||0),0)),cashIn=parts.filter(x=>methods.find(m=>m.id===x.m)?.code==='cash').reduce((s,x)=>s+Number(x.a||0),0),ver=parts.some(x=>needsVer(x.m)&&Number(x.a)>0),
   ok=collect&&shift!==false&&paid+0.001>=min&&paid<=t.tot+0.001&&parts.every(x=>Number(x.a)>=0);
  ov.innerHTML='<div class="modal posModal"><div class="posBetween posCfgRow"><div><h2>'+(k==='dir'?'Cobrar venta':'Cobrar pedido')+' · '+money(t.tot)+'</h2><div class="posUnit">'+(k==='dir'?'Venta directa: se cobra el total'+(st.delivery?'.':' y se entrega ahora.'):'Pedido con producción: mínimo la seña '+money(t.dep)+'. El saldo se cobra al entregar.')+(profile?.role==='representative'?'':' Entra en tu caja.')+'</div></div><button class="posX" type="button" id="posPX">✕</button></div>'+
   (!collect?'<div class="notice"><b>No tenés permiso de caja.</b> Podés guardar el pedido sin cobrar; el cobro lo registra quien tiene caja.</div>':
    shift===false?'<div class="notice"><b>Tu caja está cerrada.</b> Para cobrar, abrila primero. <button class="btn y posSmallBtn" type="button" id="posOpenCash">Abrir mi caja</button></div>':'')+
   (collect?(k==='prod'&&t.dep<t.tot?'<div class="posAmt"><button class="btn w" type="button" id="posADep">Cobrar seña '+money(t.dep)+'</button><button class="btn w" type="button" id="posATot">Cobrar total '+money(t.tot)+'</button></div>':'')+
    '<div class="posPayGrid">'+methods.map(m=>'<button type="button" class="posPm'+(parts.length===1&&parts[0].m===m.id?' on':'')+'" data-pm="'+esc(m.id)+'">'+esc(m.name)+'</button>').join('')+'</div>'+
    parts.map((x,i)=>'<div class="posPRow"><select data-pi="'+i+'">'+methods.map(m=>'<option value="'+esc(m.id)+'"'+(m.id===x.m?' selected':'')+'>'+esc(m.name)+'</option>').join('')+'</select><input data-pa="'+i+'" type="number" min="0" step="0.01" value="'+esc(x.a)+'"><button class="posX" type="button" data-pr="'+i+'"'+(parts.length===1?' disabled':'')+'>✕</button></div>').join('')+
    '<button class="btn w posWide" type="button" id="posPAdd">+ Pagar con otro medio (combinado)</button>'+
    (cashIn>0?'<div class="posPRow posTwo"><span>Recibí en efectivo</span><input id="posRecv" type="number" min="0" value="'+esc(recv)+'" placeholder="'+esc(cashIn)+'"></div><div id="posVuelto" class="posUnit"></div>':'')+
    (ver?'<div class="notice"><label><input type="checkbox" id="posVer"> <b>Verifiqué que el dinero está ACREDITADO</b> en la cuenta. Una captura o comprobante del cliente no alcanza.</label></div>':'')+
    (paid>t.tot+0.001?'<div class="err">El cobro supera el total del pedido.</div>':paid+0.001<min?'<div class="err">'+(k==='dir'?'Una venta directa se cobra completa: faltan '+money(min-paid)+'.':'Falta llegar a la seña mínima: '+money(min-paid)+'.')+'</div>':
     '<div class="okmsg">Cobrás '+money(paid)+': '+parts.filter(x=>Number(x.a)>0).map(x=>esc(mname(x.m))+' '+money(x.a)).join(' + ')+(paid<t.tot?' · queda saldo '+money(t.tot-paid):'')+'</div>')
    +'<button class="btn posWide posBig" type="button" id="posPOk"'+(ok&&!busy?'':' disabled')+'>Confirmar cobro</button>':'')+
   (k==='prod'||!collect?'<button class="btn w posWide" type="button" id="posPNo"'+(busy?' disabled':'')+'>Guardar sin cobrar'+(k==='prod'?' (no se produce hasta cobrar la seña)':'')+'</button>':'')+
   (err?'<div class="err">'+esc(err)+'</div>':'')+'</div>';
  $p('posPX').onclick=()=>ov.remove();if($p('posOpenCash'))$p('posOpenCash').onclick=()=>{ov.remove();showSection('cash')};
  if($p('posADep'))$p('posADep').onclick=()=>{parts=[{m:parts[0].m,a:t.dep}];draw()};if($p('posATot'))$p('posATot').onclick=()=>{parts=[{m:parts[0].m,a:t.tot}];draw()};
  ov.querySelectorAll('[data-pm]').forEach(b=>b.onclick=()=>{parts=[{m:b.dataset.pm,a:r2(parts.reduce((s,x)=>s+Number(x.a||0),0))||t.tot}];draw()});
  ov.querySelectorAll('[data-pi]').forEach(s=>s.onchange=()=>{parts[Number(s.dataset.pi)].m=s.value;draw()});
  ov.querySelectorAll('[data-pa]').forEach(i=>i.onchange=()=>{parts[Number(i.dataset.pa)].a=Math.max(0,r2(Number(i.value)||0));draw()});
  ov.querySelectorAll('[data-pr]').forEach(b=>b.onclick=()=>{parts.splice(Number(b.dataset.pr),1);draw()});
  if($p('posPAdd'))$p('posPAdd').onclick=()=>{const paid=r2(parts.reduce((s,x)=>s+Number(x.a||0),0)),target=paid+0.001>=min?paid:t.tot,other=methods.find(m=>m.code==='transfer')||methods[1]||methods[0];
   if(parts.length>=5)return;if(parts.length>1&&paid+0.001>=target)return toast('Ya está todo asignado: bajá un importe para sumar otro medio.');
   if(parts.length===1){parts[0].a=r2(Math.round(parts[0].a/2));parts.push({m:other.id,a:r2(target-parts[0].a)})}else parts.push({m:other.id,a:Math.max(0,r2(target-paid))});draw()};
  const showChange=()=>{const v=Number(recv)||0;if($p('posVuelto'))$p('posVuelto').innerHTML=!recv?'':v+0.001>=cashIn?'Vuelto: <b>'+money(v-cashIn)+'</b>':'Falta '+money(cashIn-v)};
  if($p('posRecv'))$p('posRecv').oninput=e=>{recv=e.target.value;showChange()};showChange();
  // Un solo cobro por clic: mientras se consulta la caja el botón queda bloqueado (un segundo clic generaría otro pedido y otro cobro).
  if($p('posPOk'))$p('posPOk').onclick=async e=>{if(paying)return;if(ver&&!$p('posVer')?.checked)return toast('Marcá que verificaste la acreditación, o elegí otro medio.',true);
   paying=true;e.currentTarget.disabled=true;e.currentTarget.textContent='Registrando…';
   const paid=r2(parts.reduce((s,x)=>s+Number(x.a||0),0)),use=parts.filter(x=>Number(x.a)>0).map(x=>({payment_method_id:x.m,amount:r2(x.a)}));
   const p=payload('confirmado',paid,use),block=await window.formaPrepareCollection(p);if(block){paying=false;err=block;shift=/cerrada/.test(block)?false:shift;return draw()}
   const rv=Number(recv)||0;ov.remove();send(p,k,{parts:use,change:cashIn>0&&rv>cashIn?r2(rv-cashIn):0})};
  if($p('posPNo'))$p('posPNo').onclick=()=>{ov.remove();send(payload('presupuesto',0,[]),k,{parts:[],unpaid:true})}};
 draw();
 if(collect&&['admin','seller'].includes(profile?.role))window.formaEnsureShift?.().then(sh=>{shift=!!sh;if(!sh&&document.body.contains(ov))draw()});else shift=true}
async function send(p,k,info){busy=true;render();const snap={cart:cart.map(l=>({...l})),st:JSON.parse(JSON.stringify(st))};
 try{
  const r=await window.formaSubmitOrder(p,()=>{clearWork();render()},()=>!cart.length);
  if(r.state==='rejected'){cart=snap.cart;st=snap.st;saveState();saveCart();writeForm();verify();return finish('No se guardó',r.text+' El pedido se conserva en pantalla.',[['Volver al pedido',null]],'err')}
  if(r.state!=='sent')return finish(r.state==='queued'?'Pedido guardado en este equipo':'No se pudo guardar',r.text+(r.state==='queued'?' No está cobrado en el sistema ni entregado hasta que se envíe.':''),[['Entendido',null]],r.state==='queued'?'notice':'err');
  const ord=r.ord,paid=Number(ord.paid_amount)||0;let status=p.order.status;
  // Venta directa en el local: el servidor la deja «lista» (todo es reventa) y se entrega en el momento con el mismo permiso de siempre.
  if(k==='dir'&&!info.unpaid&&!Number(p.order.delivery_amount)&&Number(ord.balance_due)<=0.001){
   try{const c=await req('/rest/v1/orders?id=eq.'+encodeURIComponent(ord.id)+'&select=id,status',{method:'PATCH',headers:{Prefer:'return=representation'},body:JSON.stringify({status:'entregado'})});if(c?.[0]?.status)status=c[0].status}catch{}}
  try{const s=await req('/rest/v1/orders?id=eq.'+encodeURIComponent(ord.id)+'&select=status');if(s?.[0]?.status)status=s[0].status}catch{}
  window.formaLoadStock?.(true).then(()=>{if(visible())renderRows()}).catch(()=>{});
  const o={id:ord.id,order_number:ord.order_number,created_at:new Date().toISOString(),customers:{full_name:p.customer.full_name,phone:p.customer.phone,address:p.customer.address},status,total:ord.total,subtotal:p.order.subtotal,delivery_amount:p.order.delivery_amount,surcharge_amount:p.order.surcharge_amount,paid_amount:paid,balance_due:ord.balance_due,notes:p.order.notes,delivery_type:p.order.delivery_type,urgent:String(p.order.notes||'').includes('[URGENTE]')};
  const pays=info.parts.map(x=>({amount:x.amount,method:methods.find(m=>m.id===x.payment_method_id)?.name}));
  const ticket=['Imprimir ticket',()=>window.formaPrintTicket?.(o,p.items,pays)],work=['Orden de producción',()=>window.formaPrintWorkOrder?.(o,p.items)];
  const medios=pays.map(x=>esc(x.method)+' '+money(x.amount)).join(' + ');
  if(k==='pres')return finish('Presupuesto #'+ord.order_number+' guardado','<b>'+esc(p.customer.full_name)+'</b> · '+money(ord.total)+(p.items.some(i=>i.is_quote)?' + renglones a cotizar':'')+'. No cobra ni va a producción. Está en «Presupuestos»: desde ahí copiás el mensaje para WhatsApp.',[['Ir a Presupuestos',()=>{closeFinish();showSection('quotes')}],['Nuevo presupuesto',()=>{closeFinish();setMode('pres')}]]);
  if(info.unpaid)return finish('Pedido #'+ord.order_number+' guardado sin cobrar',money(ord.total)+'. <b>No se produce ni se entrega</b> hasta cobrar '+(k==='dir'?'el total':'la seña de '+money(p.order.deposit_required))+'. Lo encontrás en «Presupuestos».',[ticket,['Nueva venta',null]],'notice');
  if(status==='entregado')return finish('Venta #'+ord.order_number+' cobrada y entregada',money(paid)+' · '+medios+(info.change?' · vuelto <b>'+money(info.change)+'</b>':'')+'. El stock se descontó.',[ticket,['Nueva venta',null]]);
  if(k==='dir')return finish('Venta #'+ord.order_number+' cobrada · '+(status==='listo'?'lista para '+(p.order.delivery_type==='delivery'?'enviar':'entregar'):status.replaceAll('_',' ')),money(paid)+' · '+medios+(info.change?' · vuelto <b>'+money(info.change)+'</b>':'')+'. <b>Todavía no figura como entregada</b>: '+(p.order.delivery_type==='delivery'?'asignala en «Entregas».':'entregala desde «Pedidos».'),[ticket,['Nueva venta',null]],'notice');
  const jobs=p.items.filter(i=>!stockOf(i.product_id,i.variant_id)).length;
  return finish('Pedido #'+ord.order_number+' '+(status==='confirmado'||status==='en_produccion'?'confirmado':'guardado · '+status.replaceAll('_',' ')),'Cobrado '+money(paid)+(paid>0?' ('+medios+')':'')+(info.change?' · vuelto <b>'+money(info.change)+'</b>':'')+(Number(ord.balance_due)>0.001?' · saldo '+money(ord.balance_due)+' a cobrar al retirar':' · sin saldo')+'.<br>'+(status==='confirmado'?'Pasa a <b>Producción</b> ('+jobs+' renglón/es de trabajo). ':'')+'<b>No está entregado:</b> se entrega completo cuando esté listo.',[ticket,work,['Nueva venta',null]]);
 }finally{busy=false;render()}}
function finish(title,body,btns,cls){closeFinish();const ov=document.createElement('div');ov.className='ov open posOv';ov.id='posDoneOv';
 ov.innerHTML='<div class="modal posModal"><h2>'+esc(title)+'</h2><div class="'+(cls==='err'?'err':cls==='notice'?'notice':'okmsg')+' posDoneBody">'+body+'</div><div class="actions">'+btns.map((b,i)=>'<button class="btn '+(i===btns.length-1?'y':'w')+' posGrow" type="button" data-b="'+i+'">'+esc(b[0])+'</button>').join('')+'</div></div>';
 document.body.appendChild(ov);ov.querySelectorAll('[data-b]').forEach(x=>x.onclick=()=>{const f=btns[Number(x.dataset.b)][1];if(f)return f();closeFinish();$p('posQ').value='';doSearch();$p('posQ').focus()});ov.querySelector('.btn.y')?.focus()}
function closeFinish(){$p('posDoneOv')?.remove()}
function toast(t,warn){document.querySelectorAll('.posToast').forEach(x=>x.remove());const n=document.createElement('div');n.className='posToast'+(warn?' warn':'');n.textContent=t;document.body.appendChild(n);setTimeout(()=>n.remove(),warn?5000:2600)}

/* ---------- Integración con el resto del sistema ---------- */
window.formaStart=m=>{showSection('home');setMode(m==='presupuesto'||m==='pres'?'pres':'venta')};
window.formaShowDrafts=()=>{showSection('home');showPaused()};
window.formaSaveDraft=pauseCurrent;window.formaStartNew=()=>{clearWork();render()};window.formaDraftCount=()=>drafts().length;
window.openCart=()=>{showSection('home');if(matchMedia('(max-width:1099px)').matches)$p('posPane')?.classList.add('open')};
const origShow=window.showSection;window.showSection=function(s){origShow.apply(this,arguments);if(s==='home')enter();else{closeDrawer();$p('posPane')?.classList.remove('open')}};
const origAll=window.renderAll;window.renderAll=function(){origAll.apply(this,arguments);if(visible()){writeForm();renderCats();doSearch();verify()}};
function init(){if($('cartBtn'))$('cartBtn').onclick=window.openCart}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init);else init();
window.formaPos={state:()=>st,lines:()=>cart,totals,opKind};
})();
