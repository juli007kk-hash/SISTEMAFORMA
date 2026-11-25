const SURL=window.FORMA_CONFIG?.supabaseUrl;
const SKEY=window.FORMA_CONFIG?.supabasePublishableKey;
if(!SURL||!SKEY) throw Error('Configurá la base de pruebas en config.js antes de usar esta versión.');
const $=id=>document.getElementById(id), esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c])), money=n=>'$'+Math.round(Number(n||0)).toLocaleString('es-AR');
// El carrito es de cada usuario: en una computadora compartida no se mezcla el pedido en curso de otra persona.
const storeKey=k=>k==='forma_cart'?'forma_cart_'+((typeof session!=='undefined'&&session?.user?.id)||'sin_sesion'):k;
const STORE={get(k,d=null){try{return JSON.parse(localStorage.getItem(storeKey(k))||JSON.stringify(d))}catch{return d}},set(k,v){localStorage.setItem(storeKey(k),JSON.stringify(v))},del(k){localStorage.removeItem(storeKey(k))}};
const PRODUCT_IMAGE={
  'carteles-recibida':'assets/services/service-01.jpg','iman-polaroid-9x4':'assets/services/service-02.jpg',
  'impresiones-a4':'assets/services/service-03.jpg','impresiones-a5':'assets/services/service-03.jpg','impresiones-oficio':'assets/services/service-03.jpg','fotocopias':'assets/services/service-03.jpg',
  'stickers-etiquetas':'assets/services/service-04.jpg','plotter-a3':'assets/services/service-05.jpg','plotter-a2':'assets/services/service-05.jpg','plotter-a1':'assets/services/service-05.jpg','plotter-35x50':'assets/services/service-23.jpg','plotter-medida-personalizada':'assets/services/service-23.jpg',
  'diseno-grafico':'assets/services/service-06.jpg','invitaciones':'assets/services/service-07.jpg','tarjeta-identificacion-9x13':'assets/services/service-08.jpg','tarjetas-7x4':'assets/services/service-09.jpg','tarjetas-13x6':'assets/services/service-09.jpg',
  'folletos-a6':'assets/services/service-10.jpg','folletos-a5':'assets/services/service-10.jpg','folletos-a4':'assets/services/service-10.jpg','talonarios-recetarios':'assets/services/service-11.jpg','calendarios-personalizados':'assets/services/service-12.jpg','certificados-diplomas':'assets/services/service-13.jpg','menus':'assets/services/service-14.jpg',
  'etiquetas-7x4':'assets/services/service-16.jpg','papeles-especiales':'assets/services/service-17.jpg','plastificados':'assets/services/service-19.jpg','laminado-termico':'assets/services/service-19.jpg','bitacoras':'assets/services/service-20.jpg','encuadernado-espiral':'assets/services/service-21.jpg','wire-o':'assets/services/service-21.jpg','agendas-cuadernos-personalizados':'assets/services/service-22.jpg',
  'flashcards-x12-10x14':'assets/services/service-24.jpg','senaletica-carteleria':'assets/services/service-25.jpg','fotos':'assets/services/service-26.jpg','promo-9-polaroids':'assets/services/service-28.jpg','promo-2-fotos-4x4':'assets/services/service-29.jpg','promo-9-imanes':'assets/services/service-02.jpg'
};
function productImage(p){return PRODUCT_IMAGE[p.slug]||'assets/services/service-27.jpg'}
function roleLabel(role){return ({admin:'ADMIN',seller:'VENDEDOR',production:'PRODUCCIÓN',delivery:'REPARTO',representative:'PREVENTISTA',cashier:'CAJA'})[role]||String(role||'USUARIO').toUpperCase()}
function waPhone(raw){let d=String(raw||'').replace(/\D/g,'');if(!d)return'';if(d.startsWith('00'))d=d.slice(2);if(d.startsWith('54'))return d;if(d.startsWith('0'))d=d.slice(1);if(d.length===10)return '549'+d;return d}
// Misma política que el servidor (forma_policy_deposit, seña desde el límite inclusive): el límite se lee de forma_policy_full_payment_limit.
function productionRequired(total){const lim=Number(settings?.__deposit_limit)||50000,t=Number(total)||0;return t>=lim?Math.round(t*50)/100:t}
function productionEligible(order){return Number(order?.paid_amount||0)+0.001>=productionRequired(order?.total||0)}
function isNetworkFailure(e){return !navigator.onLine || e instanceof TypeError || /failed to fetch|network|offline/i.test(String(e?.message||e))}

let session=STORE.get('forma_session'), profile=null, cats=[],prods=[],vars=[],methods=[],settings={},active='mas-vendidos',search='',cart=STORE.get('forma_cart',[]),current=null,attrs={},qty=1,selected=null,orderFilter='todos';

function msg(el,t,c='notice'){el.textContent='';if(!t)return;const d=document.createElement('div');d.className=c;d.textContent=String(t);el.appendChild(d)}
function authHeaders(extra={}){return {apikey:SKEY,Authorization:'Bearer '+(session?.access_token||SKEY),'Content-Type':'application/json',...extra}}
async function req(path,opt={}){const r=await fetch(SURL+path,{...opt,headers:authHeaders(opt.headers||{})});const tx=await r.text();let d=null;try{d=tx?JSON.parse(tx):null}catch{d=tx}if(!r.ok){const e=Error(typeof d==='string'?d:JSON.stringify(d));e.status=r.status;throw e;}return d}
async function login(email,password){const r=await fetch(SURL+'/auth/v1/token?grant_type=password',{method:'POST',headers:{apikey:SKEY,'Content-Type':'application/json'},body:JSON.stringify({email,password})});const d=await r.json();if(!r.ok)throw Error(d.msg||d.error_description||'Error de acceso');session=d;STORE.set('forma_session',d)}
async function refreshSession(){
 if(!session?.refresh_token)return false;
 let r;try{r=await fetch(SURL+'/auth/v1/token?grant_type=refresh_token',{method:'POST',headers:{apikey:SKEY,'Content-Type':'application/json'},body:JSON.stringify({refresh_token:session.refresh_token})});}
 catch(e){throw e}
 if(!r.ok){if(r.status>=500||r.status===429)throw Error('Servicio de acceso temporalmente no disponible');session=null;STORE.del('forma_session');return false}
 const d=await r.json();session=d;STORE.set('forma_session',d);return true;
}
// Recuperación de contraseña (Supabase Auth, flujo oficial /recover + /user). El enlace del correo vuelve con el
// token en el fragmento (#), que nunca llega al servidor: se lee una vez, se borra de la barra de direcciones y queda
// solo en memoria. No se guarda, no se registra en consola y no se incluye en mensajes.
const RECOVERY_EXPIRED='El enlace de recuperación venció o ya se usó. Pedí uno nuevo.';
function readAuthRedirect(){
 const h=new URLSearchParams(location.hash.slice(1)),q=new URLSearchParams(location.search);
 const failed=h.get('error')||h.get('error_code')||q.get('error')||q.get('error_code');
 const anyToken=h.has('access_token')||h.has('refresh_token'),token=h.get('type')==='recovery'?h.get('access_token'):null;
 if(!failed&&!anyToken)return null;
 ['error','error_code','error_description'].forEach(k=>q.delete(k));
 history.replaceState(null,'',location.pathname+(q.toString()?'?'+q:''));
 // Un token que no es de recuperación (alta, invitación) no se usa en esta app: solo se borra de la dirección.
 if(!failed&&!token)return null;
 const expiresAt=Number(h.get('expires_at'))||Date.now()/1000+Number(h.get('expires_in')||0);
 if(failed||!token||expiresAt*1000<=Date.now())return {expired:true};
 return {token,expiresAt};
}
let recovery=readAuthRedirect();
async function requestRecovery(email){
 if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email))throw Error('Ingresá un email válido.');
 let r;try{r=await fetch(SURL+'/auth/v1/recover?redirect_to='+encodeURIComponent(location.origin),{method:'POST',headers:{apikey:SKEY,'Content-Type':'application/json'},body:JSON.stringify({email})})}
 catch{throw Error('Sin conexión. Volvé a intentar cuando tengas internet.')}
 if(r.status===429)throw Error('Se pidieron demasiados enlaces. Esperá unos minutos y volvé a intentar.');
 if(r.status>=500)throw Error('Servicio de acceso temporalmente no disponible. Volvé a intentar más tarde.');
 // Cualquier otra respuesta muestra el mismo aviso: no se revela si el email tiene cuenta.
}
async function saveNewPassword(a,b){
 if(a.length<12)throw Error('La contraseña debe tener al menos 12 caracteres.');
 if(a!==b)throw Error('Las dos contraseñas no coinciden.');
 if(!recovery?.token||recovery.expiresAt*1000<Date.now()){recovery={expired:true};throw Error(RECOVERY_EXPIRED)}
 let r;try{r=await fetch(SURL+'/auth/v1/user',{method:'PUT',headers:{apikey:SKEY,Authorization:'Bearer '+recovery.token,'Content-Type':'application/json'},body:JSON.stringify({password:a})})}
 catch{throw Error('Sin conexión. La contraseña no se cambió; volvé a intentar.')}
 let d={};try{d=await r.json()}catch{}
 if(r.status===401||r.status===403){recovery={expired:true};throw Error(RECOVERY_EXPIRED)}
 if(!r.ok){
  if(d.error_code==='same_password'||/different from the old/i.test(d.msg||''))throw Error('La contraseña nueva debe ser distinta de la anterior.');
  if(r.status===422)throw Error('La contraseña no cumple los requisitos de seguridad. Probá con una más larga.');
  if(r.status===429)throw Error('Demasiados intentos. Esperá unos minutos.');
  throw Error('No se pudo guardar la contraseña. Si el problema continúa, pedí un enlace nuevo.');
 }
 // Cierra la sesión temporal de recuperación: el ingreso se hace con la contraseña nueva.
 const t=recovery.token;recovery=null;
 fetch(SURL+'/auth/v1/logout?scope=local',{method:'POST',headers:{apikey:SKEY,Authorization:'Bearer '+t}}).catch(()=>{});
}
function authView(v){['loginForm','forgotForm','resetForm'].forEach(id=>$(id).classList.toggle('hide',id!==v))}
async function ensureSession(){if(!session)return false;if(session.expires_at && session.expires_at*1000<Date.now()+60000)return refreshSession();return true}
function pendingForUser(){return STORE.get('forma_pending_orders',[]).filter(x=>x.actor_id===session?.user?.id)}
function network(){
 const list=pendingForUser(),p=list.length,errors=list.filter(x=>x.last_error).length;
 $('networkStatus').textContent=(navigator.onLine?'Online':'Offline')+(p?' · '+p+' pendientes':'')+(errors?' · '+errors+' para revisar':'');
 $('networkStatus').className='status '+(navigator.onLine?'ok':'off');
 $('networkStatus').title=errors?'Hay pedidos pendientes que requieren revisión. Usá Sincronizar para ver el detalle.':'Los pedidos pendientes se conservan en este dispositivo.';
}

async function loadProfile(){
 const userId=session?.user?.id;if(!userId)throw Error('Iniciá sesión');
 const key='forma_profile_'+userId;
 try{
  if(!await ensureSession())throw Error('Iniciá sesión');
  const p=await req('/rest/v1/profiles?id=eq.'+encodeURIComponent(userId)+'&select=*');
  if(!p?.[0]?.active){STORE.del(key);throw Error('Tu perfil no está habilitado');}
  profile=p[0];
  // Permiso combinado vendedor + caja: lo decide el servidor (sin la función publicada, queda sin caja).
  if(profile.role==='seller'){try{profile.cash_access=await req('/rest/v1/rpc/forma_can_operate_cash',{method:'POST',body:'{}'})===true}catch(e){if(isNetworkFailure(e))throw e;profile.cash_access=false}}
  STORE.set(key,profile);
 }catch(e){
  const cached=STORE.get(key);
  if(!isNetworkFailure(e)||!cached?.active||cached.id!==userId)throw e;
  profile=cached;
 }
$('roleBadge').textContent=roleLabel(profile.role)+(profile.cash_access?' + CAJA':'');$('adminBtn').classList.toggle('hide',profile.role!=='admin');$('ordersBtn').classList.toggle('hide',profile.role==='production');{const sell=['admin','seller','representative'].includes(profile.role);$('homeBtn').classList.toggle('hide',!sell);$('cartBtn').classList.toggle('hide',!sell)}$('quotesBtn').classList.toggle('hide',!['admin','seller'].includes(profile.role));$('cashBtn').classList.toggle('hide',!(['admin','cashier'].includes(profile.role)||profile.cash_access));$('productionBtn').classList.toggle('hide',!['admin','seller','production'].includes(profile.role));$('deliveryBtn').classList.toggle('hide',!['admin','seller','delivery'].includes(profile.role));$('repsBtn').classList.toggle('hide',!['admin','representative'].includes(profile.role));$('brandSub').textContent=(profile.display_name||session.user.email)+' · '+(({admin:'Administrador',seller:'Vendedor interno',production:'Producción',delivery:'Repartidor',representative:'Preventista',cashier:'Caja'})[profile.role]||profile.role)+(profile.cash_access?' y caja':'')}
async function loadData(){try{[cats,prods,vars,methods]=await Promise.all([req('/rest/v1/categories?select=*&active=eq.true&order=sort_order.asc'),req('/rest/v1/products?select=*&active=eq.true&order=sort_order.asc'),req('/rest/v1/product_variants?select=*&active=eq.true&order=sort_order.asc'),req('/rest/v1/payment_methods?select=*&active=eq.true&order=sort_order.asc')]);const s=await req('/rest/v1/app_settings?select=*');settings=Object.fromEntries(s.map(x=>[x.key,x.value]));try{const lim=Number(await req('/rest/v1/rpc/forma_policy_full_payment_limit',{method:'POST',body:'{}'}));if(lim>0)settings.__deposit_limit=lim}catch{}STORE.set('forma_catalog_cache',{cats,prods,vars,methods,settings})}catch(e){const c=STORE.get('forma_catalog_cache');if(!c)throw e;({cats,prods,vars,methods,settings}=c)}renderAll();network();if(navigator.serviceWorker&&navigator.onLine)navigator.serviceWorker.ready.then(reg=>reg.active?.postMessage({type:'CACHE_CATALOG_IMAGES',urls:[...new Set(prods.map(productImage))]})).catch(()=>{});}
function renderAll(){renderChips();renderGrid();renderCart();renderDelivery()}

function renderChips(){const list=[{name:'Más vendidos',slug:'mas-vendidos'},...cats.filter(c=>c.slug!=='mas-vendidos')];$('chips').innerHTML=list.map(c=>`<button class="chip ${active===c.slug?'on':''}" data-c="${esc(c.slug)}">${esc(c.name)}</button>`).join('');$('chips').querySelectorAll('[data-c]').forEach(b=>b.onclick=()=>{active=b.dataset.c;$('sectionTitle').textContent=b.textContent;renderChips();renderGrid()})}
// Búsqueda en todo el catálogo: nombre, descripción, categoría, códigos internos y de variantes, códigos de barras y sinónimos
// (metadata.tags que carga administración). Sin acentos ni mayúsculas, tolera plurales; primero coincidencias exactas de código.
const normTxt=s=>String(s||'').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'');
function searchText(p){const vv=vars.filter(v=>v.product_id===p.id),bc=(window.formaCodes?.()||[]).filter(c=>c.product_id===p.id).map(c=>c.code);
 return normTxt([p.name,p.description,cats.find(c=>c.id===p.category_id)?.name,p.master_code,...vv.map(v=>v.code+' '+v.name),...bc,...(p.metadata?.tags||[]),p.metadata?.unit_label].join(' '))}
function searchScore(p,q){const words=normTxt(q).split(/\s+/).filter(Boolean);if(!words.length)return 1;const t=searchText(p),codes=[p.master_code,...vars.filter(v=>v.product_id===p.id).map(v=>v.code),...(window.formaCodes?.()||[]).filter(c=>c.product_id===p.id).map(c=>c.code)].map(normTxt);
 if(words.length===1&&codes.includes(words[0]))return 100;let s=0;const nm=normTxt(p.name),nw=nm.split(/[^a-z0-9]+/).map(x=>x.length>3?x.replace(/(es|s)$/,''):x);
 // Palabra completa del nombre (singular o plural) antes que un prefijo: «fotos» → Fotos antes que Fotocopias.
 for(const w of words){const stem=w.length>3?w.replace(/(es|s)$/,''):w;if(!t.includes(stem))return 0;s+=(nm.startsWith(stem)?3:nm.includes(stem)?2:1)+(nw.includes(stem)?2:0)}return s}
function listProducts(){let a=prods;if(search){return a.map(p=>[p,searchScore(p,search)]).filter(x=>x[1]>0).sort((x,y)=>y[1]-x[1]||x[0].name.localeCompare(y[0].name)).map(x=>x[0])}if(active==='mas-vendidos')a=a.filter(p=>p.metadata?.featured===true);else{const c=cats.find(x=>x.slug===active);a=a.filter(p=>p.category_id===c?.id)}return a}
// Unidad de cobro visible: cómo se cuenta y se cobra cada producto.
function unitLabel(p){return p?.metadata?.unit_label||(p?.metadata?.print_unit==='cara'?'cara impresa':isMeasure(p)?'trabajo':'unidad')}
function startPrice(p){if(p.pricing_type==='quote')return null;if(p.base_price!=null)return Number(p.base_price);const v=vars.filter(x=>x.product_id===p.id&&x.price!=null);return v.length?Math.min(...v.map(x=>Number(x.price))):null}
function renderGrid(){const a=listProducts();$('countText').textContent=a.length+' producto(s)'+(search?' para «'+search+'»':'');$('grid').innerHTML=a.map(p=>`<div class="card"><div class="pic"><img src="${esc(productImage(p))}" alt="${esc(p.name)}" loading="lazy"><span class="tag">${esc(cats.find(c=>c.id===p.category_id)?.name||'SOMOS FORMA')}</span></div><h3>${esc(p.name)}</h3><p>${esc(p.description||'')}</p><div class="row"><span class="price">${p.pricing_type==='quote'?'Cotizar':(vars.some(v=>v.product_id===p.id)?'desde '+money(startPrice(p)):money(startPrice(p)))}<small class="muted" style="display:block;font-weight:600">${p.pricing_type==='quote'?'precio según pedido':'por '+esc(unitLabel(p))}</small></span><button class="btn" data-p="${esc(p.id)}">Configurar</button></div></div>`).join('')||'<div class="notice">Sin resultados.</div>';$('grid').querySelectorAll('[data-p]').forEach(b=>b.onclick=()=>openProduct(b.dataset.p))}
const ATTR_LABEL={faz:'Faz',color:'Color',tamano:'Tamaño',tipo:'Tipo',formato:'Formato',gramaje:'Gramaje',distancia:'Distancia',cantidad:'Unidades',hojas:'Hojas'};
// "cantidad" y "hojas" son paquetes cerrados (se eligen como opción); "tramo" sale de la cantidad.
function attrKeys(vv){const s=new Set;vv.forEach(v=>Object.keys(v.attributes||{}).forEach(k=>{if(k!=='tramo')s.add(k)}));return [...s]}
// Opciones encadenadas: cada característica muestra solo los valores de las variantes compatibles con lo ya elegido.
function attrOptions(pid,chosen){let pool=vars.filter(v=>v.product_id===pid);const out=[];for(const k of attrKeys(pool)){const vals=[...new Set(pool.map(v=>v.attributes?.[k]).filter(x=>x!==undefined&&x!==null).map(String))];if(!vals.length)continue;const val=vals.includes(String(chosen?.[k]))?String(chosen[k]):vals[0];out.push([k,vals,val]);pool=pool.filter(v=>v.attributes?.[k]===undefined||String(v.attributes[k])===val)}return out}
function packQty(a){return a?.cantidad!=null?Number(a.cantidad):a?.hojas!=null?Number(a.hojas):null}
// Precio de un renglón con los precios oficiales del catálogo (mismo cálculo que forma_create_order).
// Reglas especiales de precio: se leen de los datos del producto (metadata), igual que el servidor (forma_price_line).
// El nombre del producto solo se usa como respaldo mientras la base no tenga cargadas esas reglas (transición).
function ruleAddon(p){return p?.metadata?.addon||(p?.slug==='stickers-etiquetas'?{attr:'tipo',value:'adicional agua',base:'base',match:['tamano']}:null)}
function isMeasure(p){return p?.metadata?.qty_mode?p.metadata.qty_mode==='measure':['encuadernado-espiral','wire-o'].includes(p?.slug)}
function isPack(v){const a=v?.attributes||{};return a.cantidad!=null||a.hojas!=null}
function addonBaseVariant(p,v,list){const a=ruleAddon(p);if(!a||v?.attributes?.[a.attr]!==a.value)return null;
 return list.find(x=>x.product_id===p.id&&x.active!==false&&x.attributes?.[a.attr]===a.base&&(a.match||[]).every(k=>x.attributes?.[k]===v.attributes?.[k]))||'missing'}
function isDeliveryProduct(p){return p?.metadata?.delivery_fee===true||(p?.metadata?.delivery_fee==null&&p?.slug==='envios')}
// Explicación del precio: cantidad × precio por unidad de cobro, paquete o trabajo, y tramo aplicado.
function priceExplain(p,s,q){const v=s.variant,u=unitLabel(p),tr=v&&(v.min_qty!=null||v.max_qty!=null)&&!isPack(v)?' (tramo '+(v.min_qty??1)+(v.max_qty!=null?'–'+v.max_qty:' o más')+')':'';
 if(v&&isPack(v))return 'paquete de '+Number(v.attributes.cantidad??v.attributes.hojas)+' a '+money(s.price);if(isMeasure(p))return 'para '+q+tr+': un trabajo de '+money(s.price);return q+' × '+money(s.price)+' por '+u+tr}
function priceLine(p,chosen,q){
 if(p.pricing_type==='quote')return{quote:true,total:null,code:p.master_code,reason:'quote'};
 if(!vars.some(v=>v.product_id===p.id))return p.base_price==null?{quote:true,total:null,code:p.master_code,reason:'missing'}:{quote:false,price:Number(p.base_price),total:Number(p.base_price)*q,code:p.master_code};
 const vv=vars.filter(v=>v.product_id===p.id&&Object.entries(chosen).every(([k,val])=>v.attributes?.[k]===undefined||String(v.attributes[k])===String(val))&&Object.keys(v.attributes||{}).filter(k=>k!=='tramo').every(k=>chosen[k]!==undefined));
 let e=vv.filter(v=>(v.min_qty==null||q>=v.min_qty)&&(v.max_qty==null||q<=v.max_qty));if(!e.length)e=vv.filter(v=>v.min_qty==null&&v.max_qty==null);e.sort((a,b)=>Number(b.min_qty||0)-Number(a.min_qty||0));
 let v=e[0];if(!v||v.price==null)return{quote:true,total:null,code:null,reason:'missing'};
 let price=Number(v.price),mult=q;if(isMeasure(p)||isPack(v))mult=1;
 const b=addonBaseVariant(p,v,vars);if(b==='missing')return{quote:true,total:null,code:null,reason:'missing'};if(b){price+=Number(b.price);v={...v,code:b.code+'+'+v.code}}
 return{quote:false,total:Math.round(price*mult*100)/100,price,code:v.code,variant:v};
}
// Impresiones: se cobra por cara impresa; las hojas físicas indican el consumo de papel.
// Doble faz: archivos separados redondean cada uno (ceil(páginas/2)); un documento continuo redondea el total.
function printCalc(files,pages,sets,faz,continuous){files=Math.max(0,Math.floor(files||0));pages=Math.max(0,Math.floor(pages||0));sets=Math.max(0,Math.floor(sets||0));const doble=faz==='doble';const sheetsPerSet=doble?(continuous?Math.ceil(files*pages/2):files*Math.ceil(pages/2)):files*pages;return{paginas:files*pages,caras:files*pages*sets,hojas:sheetsPerSet*sets,hojasPorJuego:sheetsPerSet,juegos:sets}}
window.formaPrintCalc=printCalc;
function isPrint(p){return vars.some(v=>v.product_id===p.id&&v.attributes?.faz!==undefined)&&!vars.some(v=>v.product_id===p.id&&v.attributes?.cantidad!=null)}
function printSize(p,a){const s=a?.formato||a?.tamano||({"impresiones-a4":'A4',"impresiones-a5":'A5'})[p.slug];return ['A4','A5'].includes(s)?s:null}
let printInfo=null;
function openProduct(id,preset={},presetQty=null){current=prods.find(p=>p.id===id);attrs={...preset};qty=presetQty||1;selected=null;printInfo=null;$('productName').textContent=current.name;$('productMsg').textContent='';renderProductBody();$('productOverlay').classList.add('open');setTimeout(()=>$('qtyInput')?.focus(),50)}
function renderProductBody(){const vv=vars.filter(v=>v.product_id===current.id);let h=current.description?`<div class="box">${esc(current.description)}</div>`:'';const opts=current.pricing_type==='quote'?[]:attrOptions(current.id,attrs);attrs={};opts.forEach(([k,,val])=>attrs[k]=val);const pack=packQty(attrs);if(pack)qty=pack;
 if(current.pricing_type==='quote')h+='<div class="notice"><b>A COTIZAR</b>. Nunca se cobra $0.</div>';
 opts.forEach(([k,vals,val])=>{if(vals.length<2&&!['cantidad','hojas'].includes(k)){h+=`<div class="muted" style="margin:6px 0">${esc(ATTR_LABEL[k]||k)}: <b>${esc(val)}</b></div>`;return}h+=`<div class="box"><b>${esc(ATTR_LABEL[k]||k)}</b><div class="opts">${vals.map(v=>`<button class="opt ${v===val?'on':''}" data-a="${esc(k)}" data-v="${esc(v)}">${esc(k==='cantidad'?v+' unidades':k==='hojas'?v+' hojas':v)}</button>`).join('')}</div></div>`});
 const print=current.pricing_type!=='quote'&&isPrint(current),unit=current.metadata?.print_unit;
 if(print){const pi=printInfo||{};h+=`<div class="box printCalc"><b>Calculadora de impresión</b><div class="three"><div class="field"><label>Archivos</label><input id="pcFiles" type="number" min="1" value="${esc(pi.files||'')}"></div><div class="field"><label>Páginas por archivo</label><input id="pcPages" type="number" min="1" value="${esc(pi.pages||'')}"></div><div class="field"><label>Juegos</label><input id="pcSets" type="number" min="1" value="${esc(pi.sets||1)}"></div></div><label class="muted"><input type="checkbox" id="pcCont" ${pi.continuous?'checked':''}> Se imprime como un único documento continuo</label><div id="pcResult" class="muted"></div>${unit?'':'<div class="notice">Configuración pendiente: Administración debe indicar si este servicio se cobra <b>por cara</b> o <b>por hoja</b>. Mientras tanto la cantidad se carga a mano.</div>'}${printSize(current,attrs)?`<label class="muted"><input type="checkbox" id="pcBind" ${pi.bind?'checked':''}> Encuadernar cada juego con espiral (${esc(printSize(current,attrs))})</label>`:''}</div>`}
 if(current.pricing_type!=='quote'&&!pack){const lbl=['encuadernado-espiral','wire-o'].includes(current.slug)?'Hojas a encuadernar':print?(unit==='cara'?'Caras impresas (se cobra por cara)':unit==='hoja'?'Hojas a cobrar':'Cantidad'):current.slug==='stickers-etiquetas'?'Planchas':current.slug==='fotos'?'Fotografías':'Cantidad';h+=`<div class="field"><label>${lbl}</label><input id="qtyInput" type="number" min="1" value="${qty}"></div>`}
 if(current.slug==='stickers-etiquetas')h+='<div class="field"><label>Stickers por plancha (dato de producción, no se cobra aparte)</label><input id="stickersPerSheet" type="number" min="1"></div>';
 h+=`<div class="field"><label>Indicaciones para producción (opcional)</label><input id="itemNotes" maxlength="300" placeholder="Archivo, papel, terminación..."></div>`;
 $('productBody').innerHTML=h;
 $('productBody').querySelectorAll('[data-a]').forEach(b=>b.onclick=()=>{const keep=$('itemNotes').value;attrs[b.dataset.a]=b.dataset.v;const k=Object.keys(attrs);attrs=Object.fromEntries(k.slice(0,k.indexOf(b.dataset.a)+1).map(x=>[x,attrs[x]]));readPrint();renderProductBody();$('itemNotes').value=keep});
 if($('qtyInput'))$('qtyInput').oninput=()=>{qty=Math.max(1,Number($('qtyInput').value||1));calc()};
 if(print)['pcFiles','pcPages','pcSets','pcBind','pcCont'].forEach(x=>{if($(x))$(x).oninput=$(x).onchange=()=>{readPrint();applyPrint();calc()}});
 applyPrint();calc()}
function readPrint(){if(!$('pcFiles'))return;printInfo={files:Number($('pcFiles').value||0),pages:Number($('pcPages').value||0),sets:Number($('pcSets').value||1),bind:!!$('pcBind')?.checked,continuous:!!$('pcCont')?.checked}}
function applyPrint(){if(!$('pcResult'))return;readPrint();const pi=printInfo;if(!pi.files||!pi.pages){$('pcResult').textContent='Ej.: 3 archivos de 20 páginas, 1 juego.';printInfo.result=null;return}
 const r=printCalc(pi.files,pi.pages,pi.sets,attrs.faz,pi.continuous);printInfo.result=r;const unit=current.metadata?.print_unit;
 $('pcResult').innerHTML=`${r.paginas} páginas por juego · <b>${r.caras}</b> caras impresas · <b>${r.hojas}</b> hojas físicas (${r.hojasPorJuego} por juego × ${r.juegos})`;
 if(unit&&$('qtyInput')){qty=Math.max(1,unit==='cara'?r.caras:r.hojas);$('qtyInput').value=qty}}
function choose(){return priceLine(current,attrs,qty).variant||null}
function calc(){selected=priceLine(current,attrs,qty);$('productCode').textContent=(selected.code||'—')+(selected.quote?'':' · '+priceExplain(current,selected,qty));$('productTotal').textContent=selected.quote?(selected.reason==='missing'?'Sin precio oficial':'A cotizar'):money(selected.total);msg($('productMsg'),selected.reason==='missing'?'No hay precio oficial para esta combinación o cantidad: se agrega como «a cotizar» (configuración de precios pendiente).':'','notice')}
function cartLine(p,sel,a,q,notes){return{uid:crypto.randomUUID(),product_id:p.id,variant_id:sel.variant?.id||null,product_name:p.name,product_code:sel.code,configuration:{...a},quantity:q,unit_price:sel.quote?null:sel.price,line_total:sel.quote?null:sel.total,is_quote:!!sel.quote,notes:notes||null}}
$('addBtn').onclick=()=>{const notes=$('itemNotes')?.value.trim()||'',pr=printInfo?.result,conf={...attrs};if(pr)Object.assign(conf,{archivos:printInfo.files,paginas_por_archivo:printInfo.pages,juegos:pr.juegos,caras:pr.caras,hojas_fisicas:pr.hojas},printInfo.continuous?{documento_continuo:'sí'}:{});const spp=Number($('stickersPerSheet')?.value||0);if(spp>0)conf.stickers_por_plancha=spp;
 cart.push(cartLine(current,selected,conf,qty,notes));
 // Espiral por juego: un renglón por juego con sus hojas físicas (precio por tramo de hojas).
 if(pr&&printInfo.bind){const sp=prods.find(p=>p.slug==='encuadernado-espiral'),size=printSize(current,attrs);if(sp){const s=priceLine(sp,{tamano:size},pr.hojasPorJuego);for(let k=0;k<pr.juegos;k++)cart.push(cartLine(sp,s,{tamano:size},pr.hojasPorJuego,'Juego '+(k+1)+' de '+pr.juegos))}}
 STORE.set('forma_cart',cart);renderCart();closeOv('productOverlay');window.formaAfterAdd?window.formaAfterAdd():openCart()}
function renderCart(){$('cartTotal').textContent=money(cart.reduce((s,i)=>s+Number(i.line_total||0),0));$('cartItems').innerHTML=cart.length?cart.map(i=>`<div class="box"><div class="row"><div><b>${esc(i.product_name)}</b><div class="muted">${esc(i.product_code||'')}</div></div><button class="x" data-r="${esc(i.uid)}">×</button></div><div class="row"><span>${i.is_quote?'A cotizar':'Importe'}</span><b>${i.is_quote?'Pendiente':money(i.line_total)}</b></div></div>`).join(''):'<div class="notice">Pedido vacío.</div>';$('cartItems').querySelectorAll('[data-r]').forEach(b=>b.onclick=()=>{cart=cart.filter(i=>i.uid!==b.dataset.r);STORE.set('forma_cart',cart);renderCart();checkout()});checkout()}
function renderDelivery(){const p=prods.find(x=>isDeliveryProduct(x)),vv=vars.filter(v=>v.product_id===p?.id);$('deliverySelect').innerHTML='<option value="0">Retiro · $0</option>'+vv.map(v=>`<option value="${esc(v.price)}">${esc(v.name)} · ${money(v.price)}</option>`).join('');$('paymentSelect').innerHTML=methods.map(m=>`<option value="${esc(m.id)}">${esc(m.name)}</option>`).join('');$('deliverySelect').onchange=checkout;$('installmentsCheck').onchange=checkout;$('paidAmount').oninput=checkout}
function nums(){const sub=cart.reduce((s,i)=>s+Number(i.line_total||0),0),del=Number($('deliverySelect').value||0),sur=$('installmentsCheck').checked?(sub+del)*.12:0,tot=sub+del+sur;return{sub,del,sur,tot,dep:productionRequired(tot),paid:Number($('paidAmount').value||0)}}
function checkout(){const n=nums();$('subtotal').textContent=money(n.sub);$('deliveryValue').textContent=money(n.del);$('surcharge').textContent=money(n.sur);$('grandTotal').textContent=money(n.tot);$('deposit').textContent=money(n.dep);$('quoteWarning').classList.toggle('hide',!cart.some(i=>i.is_quote))}
function openCart(){renderCart();$('cartOverlay').classList.add('open')}function closeOv(id){$(id).classList.remove('open')}window.closeOv=closeOv;$('cartBtn').onclick=openCart;

function orderPayload(){const n=nums();return{customer:{id:window.formaCustomer?.id||null,full_name:$('customerName').value.trim(),phone:$('customerPhone').value.trim()||null,instagram:$('customerInstagram').value.trim()||null,email:$('customerEmail').value.trim()||null,address:$('customerAddress').value.trim()||null},order:{status:$('newOrderStatus').value,delivery_type:n.del?'delivery':'retiro',delivery_amount:n.del,subtotal:n.sub,surcharge_amount:n.sur,installments:!!$('installmentsCheck').checked,total:n.tot,deposit_required:n.dep,paid_amount:n.paid,balance_due:Math.max(0,n.tot-n.paid),notes:(($('urgentCheck')?.checked?'[URGENTE] ':'')+$('notes').value.trim()).trim()||null},items:cart.map(({uid,...i})=>i),payment_method_id:$('paymentSelect').value||null}}
async function submitPayload(p,requestId,actorId=session?.user?.id){
 if(!actorId||session?.user?.id!==actorId)throw Error('El pedido pertenece a otra cuenta');
 if(!await ensureSession()||!session?.access_token||session.user.id!==actorId)throw Error('Iniciá sesión con la cuenta que creó el pedido');
 return req('/rest/v1/rpc/forma_create_order',{method:'POST',body:JSON.stringify({p_payload:p,p_request_id:requestId})});
}
function removePending(id){STORE.set('forma_pending_orders',STORE.get('forma_pending_orders',[]).filter(x=>x.id!==id))}
function pendingError(e){
 const raw=String(e?.message||e);
 if(/PRICE_CHANGED|DELIVERY_PRICE_CHANGED/.test(raw))return 'Cambió un precio. El pedido sigue guardado y requiere revisión.';
 if(/PREVENTISTA_NO_HABILITADO|FORBIDDEN/.test(raw))return 'La cuenta no está habilitada para enviar pedidos.';
 if(/sesión|cuenta/.test(raw))return 'Iniciá sesión con la cuenta que creó el pedido.';
 return 'No se pudo enviar. El pedido sigue guardado para reintentar.';
}
// Cobro al crear un pedido: permiso de caja y turno abierto de quien cobra (se guarda el turno para que una venta sin
// conexión nunca caiga en otro). Devuelve el texto del impedimento, o null si se puede cobrar. Lo usan el carrito y el puesto de venta.
async function prepareCollection(p){
 if(!(Number(p.order.paid_amount)>0)||!['admin','seller'].includes(profile?.role))return null;
 if(profile.role==='seller'&&!profile.cash_access)return 'No tenés permiso de caja: guardá el pedido sin cobrar (pagado $0). El cobro lo registra quien tiene caja.';
 const sh=await window.formaEnsureShift?.();if(!sh)return 'Tu caja está cerrada: abrí tu caja (Caja → Abrir mi caja) para cobrar, o guardá el pedido sin cobrar.';
 p.cash_shift_id=sh;return null}
// Guardado de un pedido: primero en la cola del dispositivo (sin conexión no se pierde), luego al servidor con la misma clave
// de idempotencia. onQueued vacía la pantalla apenas queda guardado, para que no se pueda cargar dos veces; canRestore dice si
// la pantalla sigue libre para devolverle el pedido rechazado (si no, queda en la cola para revisión, como antes).
// Resultado: sent (con ord), queued (se enviará; no cargarlo otra vez), rejected (el servidor no lo aceptó: se restaura) o error.
async function submitOrder(p,onQueued,canRestore=()=>true){
 const actorId=session?.user?.id,requestId=crypto.randomUUID();
 if(!actorId)return{state:'error',text:'Iniciá sesión para guardar el pedido.'};
 try{const queue=STORE.get('forma_pending_orders',[]);queue.push({id:requestId,actor_id:actorId,created_at:new Date().toISOString(),payload:p});STORE.set('forma_pending_orders',queue)}
 catch{return{state:'error',text:'No se pudo guardar en este dispositivo. El pedido se conserva; liberá espacio antes de continuar.'}}
 onQueued?.();
 try{
  if(!navigator.onLine)return{state:'queued',text:'Pedido guardado en este dispositivo. Se enviará con tu cuenta al recuperar conexión.'};
  const ord=await submitPayload(p,requestId,actorId);
  removePending(requestId);return{state:'sent',ord};
 }catch(e){
  const raw=String(e?.message||e);
  if(e.status>=400&&e.status<500&&session?.user?.id===actorId&&canRestore()){
   removePending(requestId);
   return{state:'rejected',code:(raw.match(/\b[A-Z][A-Z_]{3,}\b/)||[])[0]||null,text:/CAJA_(NO_ABIERTA|CERRADA|INVALIDA)/.test(raw)?serverText(e)+'.':/STOCK_INSUFICIENTE/.test(raw)?'No hay stock suficiente: '+serverText(e)+'.':/PRICE_CHANGED|DELIVERY_PRICE_CHANGED/.test(raw)?'Cambió un precio oficial. Revisá los renglones antes de enviarlo nuevamente.':'El servidor no aceptó el pedido: revisá los datos y los precios antes de enviarlo nuevamente.'}}
  const queue=STORE.get('forma_pending_orders',[]),entry=queue.find(x=>x.id===requestId);
  if(entry){entry.last_error=isNetworkFailure(e)?null:pendingError(e);try{STORE.set('forma_pending_orders',queue)}catch{}}
  return{state:'queued',text:isNetworkFailure(e)?'Pedido guardado localmente. Reintentá sincronizar; no lo cargues otra vez.':pendingError(e)};
 }finally{network()}
}
window.formaPrepareCollection=prepareCollection;window.formaSubmitOrder=submitOrder;
$('createOrderBtn').onclick=async()=>{
 if(!cart.length)return msg($('checkoutMsg'),'Agregá productos.','err');
 if(!$('customerName').value.trim())return msg($('checkoutMsg'),'Ingresá el nombre del cliente.','err');
 const p=orderPayload(),submittedCart=cart.slice();
 if(!session?.user?.id)return msg($('checkoutMsg'),'Iniciá sesión para guardar el pedido.','err');
 if(Number(p.order.paid_amount)>Number(p.order.total)+0.001)return msg($('checkoutMsg'),'El pago ingresado no puede superar el total del pedido.','err');
 // Cobro combinado (Venta rápida): cada medio con su importe; la suma es lo pagado.
 const parts=window.formaPayParts?.();if(Number(p.order.paid_amount)>0&&parts&&parts.length>1)p.payments=parts;
 if(Number(p.order.paid_amount)>0&&!(p.payments||[{payment_method_id:p.payment_method_id,amount:Number(p.order.paid_amount)}]).every(x=>confirmVerified(x.payment_method_id,Number(x.amount))))return msg($('checkoutMsg'),'Cobro no registrado. Si la transferencia no se acreditó, guardá el pedido sin cobrar y cobralo al verificarla.','err');
 // El botón se bloquea ANTES de consultar la caja: un segundo clic durante la consulta generaría otro pedido y otro cobro.
 $('createOrderBtn').disabled=true;
 const block=await prepareCollection(p);if(block){$('createOrderBtn').disabled=false;return msg($('checkoutMsg'),block,'err')}
 try{
  const r=await submitOrder(p,()=>{cart=[];STORE.set('forma_cart',cart);renderCart();if($('urgentCheck'))$('urgentCheck').checked=false},()=>!cart.length);
  if(r.state==='sent'){msg($('checkoutMsg'),'Pedido #'+r.ord.order_number+' creado correctamente.','okmsg');
   if(window.formaOrderDone)window.formaOrderDone(r.ord,p);else setTimeout(()=>{closeOv('cartOverlay');showSection('orders')},900)}
  else if(r.state==='rejected'){cart=submittedCart;STORE.set('forma_cart',cart);renderCart();msg($('checkoutMsg'),r.text+' El carrito se conserva.','err')}
  else msg($('checkoutMsg'),r.text,r.state==='queued'?'notice':'err');
 }finally{$('createOrderBtn').disabled=false}
}
let syncingPending=false;
async function syncPending(){
 if(!navigator.onLine||syncingPending||!session?.user?.id)return;
 syncingPending=true;
 const actorId=session.user.id,queue=pendingForUser();
 try{
  for(const entry of queue){
   if(session?.user?.id!==actorId)break;
   try{await submitPendingEntry(entry);removePending(entry.id)}
   catch(e){
    const latest=STORE.get('forma_pending_orders',[]),saved=latest.find(x=>x.id===entry.id&&x.actor_id===actorId);
    if(saved){saved.last_error=isNetworkFailure(e)?null:pendingError(e);STORE.set('forma_pending_orders',latest);}
    if(isNetworkFailure(e))break;
   }
  }
 }finally{syncingPending=false;network()}
 if(!pendingForUser().length&&$('ordersSection')&&!$('ordersSection').classList.contains('hide'))loadOrders();
}
$('syncBtn').onclick=async()=>{
 await syncPending();
 const pending=pendingForUser(),unowned=STORE.get('forma_pending_orders',[]).filter(x=>!x.actor_id);
 alert(pending.length?pending.length+' pedido(s) siguen guardados. '+(pending.find(x=>x.last_error)?.last_error||'Se enviarán al recuperar conexión.'):'No tenés pedidos pendientes de envío.');
 if(unowned.length)alert('Hay '+unowned.length+' pedido(s) de una versión anterior sin cuenta identificada. Se conservan sin enviar para evitar atribuirlos a otro usuario.');
};


function pendingRequestConflict(e){return /REQUEST_ID_REUSED/.test(String(e?.message||e))}
async function submitPendingEntry(entry){
 try{return await submitPayload(entry.payload,entry.id,entry.actor_id)}
 catch(e){
  if(!pendingRequestConflict(e))throw e;
  // A different tab may already have accepted a previously confirmed version.
  for(const previous of entry.payload_history||[]){
   try{return await submitPayload(previous,entry.id,entry.actor_id)}
   catch(prior){if(!pendingRequestConflict(prior))throw prior}
  }
  throw e;
 }
}
function repricePendingPayload(original,products,variants,deliveryFee){
 const p=JSON.parse(JSON.stringify(original)),round=n=>Math.round((n+Number.EPSILON)*100)/100;
 let subtotal=0,quoted=false;
 p.items=p.items.map(item=>{
  const product=products.find(x=>x.id===item.product_id&&x.active!==false);
  if(!product)throw Error('Un producto ya no está disponible. Conservamos el pedido para revisión administrativa.');
  const variant=item.variant_id?variants.find(x=>x.id===item.variant_id&&x.product_id===product.id&&x.active!==false):null;
  if(item.variant_id&&!variant)throw Error('Una variante ya no está disponible. Conservamos el pedido para revisión administrativa.');
  const quantity=Number(item.quantity);
  if(!Number.isFinite(quantity)||quantity<=0)throw Error('Revisá la cantidad del producto.');
  let price=variant?variant.price:product.base_price;
  if(price!==null&&price!==undefined){
   price=Number(price);
   const base=variant?addonBaseVariant(product,variant,variants):null;
   if(base==='missing'||(base&&base.price==null))throw Error('No está disponible el precio base del adicional.');
   if(base)price+=Number(base.price);
   if(!Number.isFinite(price)||price<0)throw Error('Hay un precio inválido en el catálogo.');
  }else{price=null;quoted=true;}
  const a=variant?.attributes||{};
  const multiplier=variant&&(isMeasure(product)||isPack(variant))?1:quantity;
  const total=price===null?null:round(price*multiplier);
  subtotal+=total||0;
  return {...item,product_name:product.name,product_code:variant?.code||product.master_code,unit_price:price,line_total:total,is_quote:price===null};
 });
 subtotal=round(subtotal);
 const fee=Number(deliveryFee);
 if(!Number.isFinite(fee)||fee<0||fee!==round(fee))throw Error('Seleccioná una tarifa de entrega válida.');
 if(p.order.delivery_type==='retiro'&&fee!==0)throw Error('El retiro no lleva tarifa de entrega.');
 const surcharge=(original.order.installments===true||Number(original.order.surcharge_amount)>0)?round((subtotal+fee)*.12):0;
 const total=round(subtotal+fee+surcharge),paid=Number(original.order.paid_amount||0),deposit=round(productionRequired(total));
 if(paid>total)throw Error('El nuevo total es menor al pago registrado. Se necesita revisión administrativa; el pago se conserva.');
 if(quoted&&paid>0)throw Error('Un producto requiere cotización y tiene un pago registrado. Se necesita revisión administrativa.');
 const status=quoted?'presupuesto':p.order.status==='confirmado'&&paid<deposit?'esperando_confirmacion':p.order.status;
 p.order={...p.order,status,subtotal,delivery_amount:fee,surcharge_amount:surcharge,total,deposit_required:deposit,paid_amount:paid,balance_due:round(total-paid)};
 return p;
}
async function preparePendingReview(id){
 if(!navigator.onLine)throw Error('Conectate a internet para consultar los precios actuales.');
 if(syncingPending)throw Error('Esperá a que termine la sincronización y volvé a intentar.');
 const entry=pendingForUser().find(x=>x.id===id);
 if(!entry)throw Error('El pedido ya no está pendiente para esta cuenta.');
 syncingPending=true;
 try{
  try{
   const result=await submitPendingEntry(entry);removePending(id);
   return {sent:true,order_number:result.order_number};
  }catch(e){if(!/\b(?:PRICE_CHANGED|DELIVERY_PRICE_CHANGED)\b/.test(String(e?.message||e)))throw e;}
  const [products,variants]=await Promise.all([
   req('/rest/v1/products?select=*&active=eq.true'),
   req('/rest/v1/product_variants?select=*&active=eq.true')
  ]);
  if(session?.user?.id!==entry.actor_id)throw Error('Volvé a la cuenta que creó el pedido.');
  const deliveryProducts=new Set(products.filter(p=>isDeliveryProduct(p)).map(p=>p.id));
  const fees=variants.filter(v=>deliveryProducts.has(v.product_id)&&v.price!=null);
  return {entry,products,variants,fees};
 }finally{syncingPending=false;network()}
}
async function confirmPendingReview(review,payload){
 if(!navigator.onLine||syncingPending)throw Error('Esperá a tener conexión y a que termine la sincronización.');
 const queue=STORE.get('forma_pending_orders',[]),entry=queue.find(x=>x.id===review.entry.id&&x.actor_id===session?.user?.id);
 if(!entry||entry.actor_id!==review.entry.actor_id||JSON.stringify(entry.payload)!==JSON.stringify(review.entry.payload))throw Error('El pedido cambió en otra pantalla. Actualizá y volvé a revisarlo.');
 const changed={...entry,payload,payload_history:[entry.payload,...(entry.payload_history||[])],last_error:null};
 // Persist the confirmed version before sending. Keep the same server idempotency key.
 queue[queue.indexOf(entry)]=changed;STORE.set('forma_pending_orders',queue);
 syncingPending=true;
 try{const result=await submitPendingEntry(changed);removePending(entry.id);return result}
 catch(e){
  const latest=STORE.get('forma_pending_orders',[]),saved=latest.find(x=>x.id===entry.id&&x.actor_id===entry.actor_id);
  if(saved){saved.last_error=isNetworkFailure(e)?null:pendingError(e);STORE.set('forma_pending_orders',latest);}
  throw e;
 }finally{syncingPending=false;network()}
}

const statuses=['todos','presupuesto','esperando_confirmacion','confirmado','en_produccion','listo','enviado','entregado','cancelado'];
function renderOrderFilters(){const labels={todos:'Todos',presupuesto:'Presupuesto',esperando_confirmacion:'Esperando',confirmado:'Confirmado',en_produccion:'Producción',listo:'Listos',enviado:'Enviados',entregado:'Entregados',cancelado:'Cancelados'};$('orderFilters').innerHTML=statuses.map(s=>`<button class="tab ${orderFilter===s?'on':''}" data-of="${s}">${labels[s]}</button>`).join('');$('orderFilters').querySelectorAll('[data-of]').forEach(b=>b.onclick=()=>{orderFilter=b.dataset.of;renderOrderFilters();loadOrders()})}
async function loadOrders(){renderOrderFilters();$('ordersList').innerHTML='<div class="notice">Cargando…</div>';try{const filter=orderFilter==='todos'?'':`&status=eq.${orderFilter}`;const a=await req('/rest/v1/orders?select=*,customers(*)&order=created_at.desc&limit=100'+filter);$('ordersList').innerHTML=a.length?a.map(o=>`<div class="order" data-order="${esc(o.id)}"><div class="row"><div><b>Pedido #${esc(o.order_number)}</b><div>${esc(o.customers?.full_name||'Cliente')} ${String(o.notes||'').includes('[URGENTE]')?'<span class="urgentBadge">URGENTE</span>':''}</div><div class="muted">${new Date(o.created_at).toLocaleString('es-AR')} · Saldo ${money(o.balance_due)}</div>${window.formaNextStepHTML?window.formaNextStepHTML(o):''}</div><div style="text-align:right"><b>${money(o.total)}</b><div><span class="orderStatus">${esc(o.status.replaceAll('_',' '))}</span></div></div></div></div>`).join(''):'<div class="notice">Sin pedidos en este estado.</div>';$('ordersList').querySelectorAll('[data-order]').forEach(x=>x.onclick=()=>openOrder(x.dataset.order))}catch(e){$('ordersList').innerHTML='<div class="err">No se pudieron cargar los pedidos.</div>'}}
async function openOrder(id){$('orderDetail').innerHTML='<div class="notice">Cargando detalle…</div>';$('orderOverlay').classList.add('open');try{const a=await req(`/rest/v1/orders?id=eq.${id}&select=*,customers(*),order_items(*),payments(*,payment_methods(*))`),o=a[0];$('detailTitle').textContent='Pedido #'+o.order_number;const items=o.order_items||[],pays=o.payments||[];const phone=waPhone(o.customers?.phone||'');const urgent=String(o.notes||'').includes('[URGENTE]');const gate=productionEligible(o);const required=productionRequired(o.total);const text=encodeURIComponent(`SOMOS FORMA · Pedido #${o.order_number}\nCliente: ${o.customers?.full_name||''}\nTotal: ${money(o.total)}\nPagado: ${money(o.paid_amount)}\nSaldo: ${money(o.balance_due)}\nEstado: ${o.status.replaceAll('_',' ')}`);$('orderDetail').innerHTML=`<div class="two"><div class="box"><b>${esc(o.customers?.full_name||'Cliente')} ${urgent?'<span class="urgentBadge">URGENTE</span>':''}</b><div>${esc(o.customers?.phone||'')}</div><div class="muted">${esc(o.customers?.email||'')}</div></div><div class="box"><div class="row"><span>Total</span><b>${money(o.total)}</b></div><div class="row"><span>Pagado</span><b>${money(o.paid_amount)}</b></div><div class="row"><span>Saldo</span><b>${money(o.balance_due)}</b></div></div></div><div class="gate ${gate?'ok':'block'}">${gate?'HABILITADO PARA PRODUCIR':'BLOQUEADO POR PAGO'} · requerido ${money(required)}</div><div class="box"><b>Productos</b>${items.map(i=>`<div class="row" style="margin-top:8px"><span>${esc(i.product_name)}<br><small>${esc(i.product_code||'')}</small></span><b>${i.is_quote?'A cotizar':money(i.line_total)}</b></div>`).join('')}</div><div class="two"><div class="field"><label>Estado</label><select id="detailStatus">${statuses.filter(s=>s!=='todos'&&s!=='cancelado').map(s=>`<option value="${esc(s)}" ${s===o.status?'selected':''}>${esc(s.replaceAll('_',' '))}</option>`).join('')}</select></div><div class="field"><label>Registrar pago</label><input id="detailPayment" type="number" min="0" max="${Number(o.balance_due||0)}" placeholder="Máximo ${money(o.balance_due)}"></div></div><div class="field"><label>Medio de pago</label><select id="detailPaymentMethod">${methods.map(m=>`<option value="${esc(m.id)}">${esc(m.name)}</option>`).join('')}</select></div><div class="two"><div class="field"><label>Segundo medio (pago combinado, opcional)</label><input id="detailPayment2" type="number" min="0" placeholder="Importe"></div><div class="field"><label>Medio</label><select id="detailPaymentMethod2">${methods.map(m=>`<option value="${esc(m.id)}">${esc(m.name)}</option>`).join('')}</select></div></div><div class="actions"><button class="btn" id="saveStatusBtn">Guardar estado</button><button class="btn y" id="registerPaymentBtn">Registrar pago</button>${phone?`<button class="btn w" id="waBtn">WhatsApp</button>`:''}<button class="btn w" id="ticketBtn">Ticket</button><button class="btn w" id="workOrderBtn">Orden de producción</button><button class="btn w" id="printBtn">Comprobante / PDF</button>${['cancelado','entregado','enviado'].includes(o.status)?'':'<button class="btn bad" id="cancelBtn">Anular pedido</button>'}${profile?.role==='admin'&&['confirmado','en_produccion','listo','enviado','entregado'].includes(o.status)?'<button class="btn w" id="stockReturnBtn">Devolución de artículos</button>':''}</div><div class="box"><b>Pagos</b>${pays.length?pays.map(p=>`<div class="row" style="margin-top:8px"><span>${esc(new Date(p.paid_at).toLocaleString('es-AR'))} · ${esc(p.payment_methods?.name||'')}</span><b>${money(p.amount)}</b></div>`).join(''):'<div class="muted">Sin pagos registrados.</div>'}</div><div id="orderExtras"></div><div id="detailMsg"></div>`;$('saveStatusBtn').onclick=()=>updateOrderStatus(o.id,$('detailStatus').value,o);$('registerPaymentBtn').onclick=()=>registerPayment(o);if($('waBtn'))$('waBtn').onclick=()=>window.open(`https://wa.me/${phone}?text=${text}`,'_blank');$('printBtn').onclick=()=>printReceipt(o,items,pays);$('ticketBtn').onclick=()=>window.formaPrintTicket?.(o,items,pays);$('workOrderBtn').onclick=()=>window.formaPrintWorkOrder?.(o,items);if($('cancelBtn'))$('cancelBtn').onclick=()=>window.formaCancelOrder?.(o);window.formaOrderExtras?.(o,items);if($('stockReturnBtn'))$('stockReturnBtn').onclick=()=>window.formaStockReturn?.(o,items);
// Refleja en pantalla los permisos del servidor: forma_register_payment y los cambios directos de estado solo aceptan admin y vendedor.
if(!['admin','seller'].includes(profile?.role)){['registerPaymentBtn','saveStatusBtn','cancelBtn'].forEach(x=>$(x)?.remove());['detailPayment','detailPaymentMethod','detailPayment2','detailPaymentMethod2','detailStatus'].forEach(x=>$(x)?.closest('.field')?.remove());msg($('detailMsg'),'Consulta del pedido. Cobros y cambios de estado los registra administración o ventas.','notice')}}catch(e){$('orderDetail').innerHTML='<div class="err">No se pudo cargar el pedido.</div>'}}
async function updateOrderStatus(id,status,o=null){
  if(['en_produccion','listo','enviado','entregado'].includes(status)&&o&&!productionEligible(o))
    return msg($('detailMsg'),'No se puede avanzar a producción: falta completar el pago mínimo requerido.','err');
  const button=$('saveStatusBtn');
  if(button)button.disabled=true;
  try{
    await ensureSession();
    const changed=await req('/rest/v1/orders?id=eq.'+encodeURIComponent(id)+'&select=id,status',{
      method:'PATCH',headers:{Prefer:'return=representation'},body:JSON.stringify({status})
    });
    if(!Array.isArray(changed)||changed.length!==1||changed[0].status!==status)
      throw Error('No se modificó ningún pedido. Revisar permisos o sesión.');
    msg($('detailMsg'),'Estado actualizado.','okmsg');
    setTimeout(()=>{closeOv('orderOverlay');loadOrders()},600);
  }catch(e){
    msg($('detailMsg'),'No se pudo guardar el estado: '+String(e.message||e).replace(/[<>]/g,''),'err');
  }finally{if(button)button.disabled=false}
}
// Transferencia y QR: se registran solo con el dinero acreditado (un comprobante del cliente no alcanza).
// Sin acreditación no se carga el cobro: el pedido queda con saldo o como presupuesto. La política de pagos no cambia.
function confirmVerified(methodId,amount){const m=methods.find(x=>x.id===methodId);if(!['transfer','qr'].includes(m?.code))return true;
  return confirm('VERIFICAR ACREDITACIÓN · '+(m.name||'Transferencia')+' por '+money(amount)+'\n\n¿Ya comprobaste en la cuenta que el dinero está ACREDITADO?\n\nUna captura o comprobante del cliente no alcanza. Si todavía no se acreditó, cancelá: el cobro se registra recién cuando se verifique.')}
window.formaConfirmVerified=confirmVerified;
function serverText(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}return m.replace(/^[A-Z_]+:\s*/,'')}
async function registerPayment(o){
  const amount=Number($('detailPayment').value||0);
  const method=$('detailPaymentMethod').value;
  if(!Number.isFinite(amount)||amount<=0||Math.round(amount*100)!==amount*100)
    return msg($('detailMsg'),'Ingresá un importe válido con hasta dos decimales.','err');
  const amount2=Number($('detailPayment2')?.value||0),method2=$('detailPaymentMethod2')?.value;
  if(!Number.isFinite(amount2)||amount2<0||Math.round(amount2*100)!==amount2*100)
    return msg($('detailMsg'),'Revisá el importe del segundo medio.','err');
  if(amount+amount2>Number(o.balance_due||0)+0.001)
    return msg($('detailMsg'),'El pago no puede superar el saldo pendiente.','err');
  if(!confirmVerified(method,amount)||(amount2>0&&!confirmVerified(method2,amount2)))return;
  const parts=amount2>0?[{payment_method_id:method,amount},{payment_method_id:method2,amount:amount2}]:null;
  const button=$('registerPaymentBtn');
  const key='forma_payment_retry_'+o.id+'_'+method+'_'+amount+(parts?'_'+method2+'_'+amount2:'');
  let requestId=STORE.get(key);
  if(!requestId){requestId=crypto.randomUUID();STORE.set(key,requestId)}
  button.disabled=true;
  try{
    await ensureSession();
    // Un medio: misma función de siempre. Combinado: una sola operación (todo o nada) que reparte cada importe en su medio.
    if(parts)await req('/rest/v1/rpc/forma_register_payments',{method:'POST',body:JSON.stringify({p_order_id:o.id,p_parts:parts,p_request_id:requestId})});
    else await req('/rest/v1/rpc/forma_register_payment',{
      method:'POST',body:JSON.stringify({p_order_id:o.id,p_method_id:method,p_amount:amount,p_request_id:requestId})
    });
    STORE.del(key);
    msg($('detailMsg'),'Cobro registrado en tu caja. Saldo actualizado.','okmsg');
    setTimeout(()=>openOrder(o.id),500);
  }catch(e){
    if(/CAJA_(NO_ABIERTA|CERRADA)/.test(String(e?.message||e))){STORE.del(key);return msg($('detailMsg'),serverText(e)+' (Caja → Abrir mi caja).','err')}
    msg($('detailMsg'),'No se pudo confirmar el cobro. No lo cargues de nuevo: reintentá para comprobarlo.','err');
  }finally{button.disabled=false}
}
function printReceipt(o,items,pays){const w=window.open('','_blank');if(!w){alert('El navegador bloqueó la ventana del comprobante. Usá «Imprimir ticket».');return}w.document.write(`<html><head><title>Pedido ${esc(o.order_number)}</title><style>body{font-family:Arial;padding:32px}h1{margin:0}.row{display:flex;justify-content:space-between;border-bottom:1px solid #ddd;padding:8px 0}</style></head><body><h1>SOMOS FORMA</h1><h2>Pedido #${esc(o.order_number)}</h2><p>Cliente: ${esc(o.customers?.full_name||'')}</p><p>Estado: ${esc(o.status)}</p>${items.map(i=>`<div class="row"><span>${esc(i.product_name)} ${esc(i.product_code||'')}</span><b>${i.is_quote?'A cotizar':money(i.line_total)}</b></div>`).join('')}<h3>Total: ${money(o.total)}</h3><p>Pagado: ${money(o.paid_amount)} · Saldo: ${money(o.balance_due)}</p><script>window.onload=()=>window.print()<\/script></body></html>`);w.document.close()}

function showSection(s){['dash','home','quotes','orders','admin','cash','production','delivery','reps'].forEach(x=>{$(x+'Section').classList.toggle('hide',x!==s);$(x+'Btn').classList.toggle('on',x===s)});window.scrollTo?.(0,0);if(s==='dash')window.loadDashboard?.();if(s==='orders')loadOrders();if(s==='quotes')window.loadQuotes?.();if(s==='admin')loadAdminPrices();if(s==='cash')window.loadCash?.();if(s==='production')window.loadProduction?.();if(s==='delivery')window.loadDelivery?.();if(s==='reps')window.loadRepresentatives?.()}
$('dashBtn').onclick=()=>showSection('dash');$('homeBtn').onclick=()=>showSection('home');$('quotesBtn').onclick=()=>showSection('quotes');$('ordersBtn').onclick=()=>showSection('orders');$('adminBtn').onclick=()=>showSection('admin');$('cashBtn').onclick=()=>showSection('cash');$('productionBtn').onclick=()=>showSection('production');$('deliveryBtn').onclick=()=>showSection('delivery');$('repsBtn').onclick=()=>showSection('reps');$('refreshOrdersBtn').onclick=loadOrders;$('searchInput').oninput=e=>{search=e.target.value.toLowerCase();renderGrid()};

async function loadAdminPrices(){if(profile?.role!=='admin')return;document.querySelectorAll('[data-admin-tab]').forEach(b=>b.onclick=()=>{document.querySelectorAll('[data-admin-tab]').forEach(x=>x.classList.remove('on'));b.classList.add('on');const tab=b.dataset.adminTab;const users=tab==='users',inventory=tab==='inventory',recipes=tab==='recipes',reports=tab==='reports';$('adminPrices').classList.toggle('hide',tab!=='prices');$('adminUsers').classList.toggle('hide',!users);$('adminInventory').classList.toggle('hide',!inventory);$('adminRecipes').classList.toggle('hide',!recipes);$('adminReports').classList.toggle('hide',!reports);if(users)loadAdminUsers();else if(inventory)window.loadInventory?.();else if(recipes)window.loadRecipes?.();else if(reports){if(typeof window.loadReports==='function')window.loadReports();else $('adminReports').innerHTML='<div class="err"><b>No se pudo iniciar Informes.</b><br>El archivo del módulo no está disponible en esta publicación. Actualizá la página; si el problema continúa, hay que publicar reports.js en el sitio de pruebas.</div>'}else loadAdminPrices()});$('adminPrices').innerHTML=`<div class="field"><label>Buscar producto/código</label><input id="priceSearch" placeholder="Ej. A1, stickers, 710302"></div><div id="priceList" class="adminList"></div><div id="basePriceList" class="adminList"></div>`;window.formaBasePrices?.();const render=()=>{const q=($('priceSearch').value||'').toLowerCase();const vv=vars.filter(v=>!q||(v.name+' '+v.code).toLowerCase().includes(q)).slice(0,160);$('priceList').innerHTML=vv.map(v=>`<div class="adminRow"><div class="adminGrid"><div><b>${esc(v.name)}</b><div class="muted">Código ${esc(v.code)}</div></div><input data-price="${esc(v.id)}" type="number" value="${Number(v.price||0)}"><button class="btn" data-save-price="${esc(v.id)}">Guardar</button></div></div>`).join('');$('priceList').querySelectorAll('[data-save-price]').forEach(b=>b.onclick=async()=>{const id=b.dataset.savePrice,val=Number($('priceList').querySelector(`[data-price="${id}"]`).value);try{if(!Number.isFinite(val)||val<0)throw Error('Ingresá un precio válido.');await ensureSession();await req('/rest/v1/product_variants?id=eq.'+encodeURIComponent(id),{method:'PATCH',headers:{Prefer:'return=representation'},body:JSON.stringify({price:val})}).then(rows=>{if(!Array.isArray(rows)||rows.length!==1)throw Error('La base de datos no confirmó la modificación. Verificá tu sesión y permisos.');});const v=vars.find(x=>x.id===id);if(v)v.price=val;b.textContent='Guardado ✓';setTimeout(()=>b.textContent='Guardar',1000)}catch(e){console.error('FORMA: error al guardar precio',e);alert('No se pudo guardar el precio. Detalle: '+(e?.message||'Error desconocido'))}})};$('priceSearch').oninput=render;render()}
async function adminUserApi(method,body){await ensureSession();const r=await fetch(SURL+'/functions/v1/forma-admin-users',{method,headers:{apikey:SKEY,Authorization:'Bearer '+session.access_token,'Content-Type':'application/json'},body:body?JSON.stringify(body):undefined});const d=await r.json();if(!r.ok)throw Error(d.error||'Error');return d}
async function loadAdminUsers(){if(profile?.role!=='admin')return;$('adminUsers').innerHTML=`<div class="box"><h3>Crear usuario</h3><div class="two"><div class="field"><label>Nombre</label><input id="newUserName"></div><div class="field"><label>Rol</label><select id="newUserRole"><option value="seller">Vendedor interno</option><option value="admin">Admin</option><option value="production">Producción</option><option value="delivery">Repartidor</option><option value="cashier">Caja</option><option value="representative">Preventista</option></select></div></div><div class="two"><div class="field"><label>Email</label><input id="newUserEmail" type="email"></div><div class="field"><label>Contraseña temporal</label><input id="newUserPass" type="password"></div></div><button class="btn y" id="createUserBtn">Crear usuario</button><div id="userMsg"></div></div><div id="usersList" class="adminList"><div class="notice">Cargando usuarios…</div></div>`;$('createUserBtn').onclick=createUser;try{const us=await adminUserApi('GET');let caps=null;try{caps=new Set((await req('/rest/v1/rpc/forma_admin_staff_capabilities',{method:'POST',body:'{}'})).filter(x=>x.capability==='cash').map(x=>x.user_id))}catch{}const cashBtn=u=>caps&&u.role==='seller'&&u.active!==false?`<button class="btn w" data-cash-user="${esc(u.id)}" data-cash-on="${caps.has(u.id)?'1':''}">${caps.has(u.id)?'Quitar caja':'Habilitar caja'}</button>`:'';$('usersList').innerHTML=us.map(u=>`<div class="adminRow"><div class="row"><div><b>${esc(u.display_name||u.email)}</b><div class="muted">${esc(u.email)}${u.active===false?' · <b>Desactivada</b>':''}</div></div><div class="actions"><select data-role-user="${esc(u.id)}" ${u.id===session.user.id?'disabled title="Tu rol Admin está protegido"':''}><option value="seller" ${u.role==='seller'?'selected':''}>Vendedor interno</option><option value="admin" ${u.role==='admin'?'selected':''}>Admin</option><option value="production" ${u.role==='production'?'selected':''}>Producción</option><option value="delivery" ${u.role==='delivery'?'selected':''}>Repartidor</option><option value="cashier" ${u.role==='cashier'?'selected':''}>Caja</option><option value="representative" ${u.role==='representative'?'selected':''}>Preventista</option></select>${u.id===session.user.id?'<span class="muted">Tu rol está protegido</span>':`<button class="btn w" data-save-role="${esc(u.id)}">Guardar rol</button>`}<button class="btn w" data-name-user="${esc(u.id)}" data-name-current="${esc(u.display_name||'')}">Cambiar nombre</button>${cashBtn(u)}${u.id!==session.user.id&&u.active!==false?`<button class="btn bad" data-del-user="${esc(u.id)}">Desactivar</button>`:''}</div></div>${caps?.has(u.id)&&u.role==='seller'?'<div class="muted">Vendedor con permiso de caja</div>':''}</div>`).join('');$('usersList').querySelectorAll('[data-cash-user]').forEach(b=>b.onclick=()=>setCashAccess(b.dataset.cashUser,!b.dataset.cashOn));$('usersList').querySelectorAll('[data-name-user]').forEach(b=>b.onclick=()=>renameUser(b.dataset.nameUser,b.dataset.nameCurrent));$('usersList').querySelectorAll('[data-save-role]').forEach(b=>b.onclick=()=>saveRole(b.dataset.saveRole));$('usersList').querySelectorAll('[data-del-user]').forEach(b=>b.onclick=()=>deleteUser(b.dataset.delUser))}catch(e){$('usersList').innerHTML=`<div class="err"><b>No se pudo cargar Usuarios.</b><br>${esc(String(e.message||e))}</div>`}}
async function createUser(){try{await adminUserApi('POST',{email:$('newUserEmail').value.trim(),password:$('newUserPass').value,display_name:$('newUserName').value.trim(),role:$('newUserRole').value});msg($('userMsg'),'Usuario creado.','okmsg');loadAdminUsers()}catch(e){msg($('userMsg'),e.message,'err')}}
async function saveRole(id){if(id===session.user.id)return alert('Tu rol administrador está protegido.');const sel=$('usersList').querySelector(`[data-role-user="${id}"]`);try{await adminUserApi('PATCH',{user_id:id,role:sel.value});alert('Rol actualizado');await loadAdminUsers()}catch(e){alert('No se pudo actualizar el rol: '+e.message)}}
async function renameUser(id,current){const name=prompt('Nombre visible (por ejemplo, Julián):',current||'');if(name===null)return;const clean=name.trim();if(clean.length<2||clean.length>120)return alert('Ingresá un nombre de 2 a 120 caracteres.');try{await adminUserApi('PATCH',{user_id:id,display_name:clean});if(id===session.user.id&&profile){profile.display_name=clean;$('brandSub').textContent=clean+' · Administrador'}await loadAdminUsers()}catch(e){alert('No se pudo cambiar el nombre: '+(e.message||e))}}
async function setCashAccess(id,enabled){if(!confirm(enabled?'¿Habilitar a este vendedor para abrir, operar y cerrar la caja? Queda registrado quién lo habilitó.':'¿Quitar el permiso de caja a este vendedor? Se conserva el historial.'))return;try{await ensureSession();await req('/rest/v1/rpc/forma_admin_set_staff_capability',{method:'POST',body:JSON.stringify({p_user_id:id,p_capability:'cash',p_enabled:enabled})});await loadAdminUsers()}catch(e){let m=String(e?.message||e);try{m=JSON.parse(m).message||m}catch{}alert('No se pudo actualizar el permiso de caja: '+m)}}
async function deleteUser(id){if(!confirm('¿Desactivar este usuario? Se conserva su historial de pedidos.'))return;try{await adminUserApi('DELETE',{user_id:id});loadAdminUsers()}catch(e){alert(e.message)}}

$('loginBtn').onclick=async()=>{msg($('loginMsg'),'');$('loginBtn').disabled=true;$('loginBtn').textContent='Ingresando…';try{await login($('email').value.trim(),$('password').value);await start()}catch(e){msg($('loginMsg'),e.message,'err')}finally{$('loginBtn').disabled=false;$('loginBtn').textContent='Ingresar'}};$('logoutBtn').onclick=()=>{STORE.del('forma_session');try{Object.keys(localStorage).filter(k=>k.startsWith('forma_profile_')).forEach(k=>localStorage.removeItem(k))}catch{}location.reload()};document.querySelectorAll('[data-close]').forEach(b=>b.onclick=()=>closeOv(b.dataset.close));document.querySelectorAll('.ov').forEach(o=>o.addEventListener('click',e=>{if(e.target===o)closeOv(o.id)}));
$('forgotBtn').onclick=()=>{msg($('loginMsg'),'');$('forgotEmail').value=$('email').value.trim();authView('forgotForm')};
$('forgotBackBtn').onclick=()=>{msg($('loginMsg'),'');authView('loginForm')};
$('forgotSendBtn').onclick=async()=>{const b=$('forgotSendBtn');msg($('loginMsg'),'');b.disabled=true;let wait=0;
 try{await requestRecovery($('forgotEmail').value.trim());wait=60;msg($('loginMsg'),'Si el email corresponde a una cuenta, vas a recibir un enlace para crear una contraseña nueva. Revisá también Spam. El enlace sirve una sola vez y vence en poco tiempo.','okmsg')}
 catch(e){msg($('loginMsg'),e.message,'err')}
 finally{if(!wait){b.disabled=false;return}const tick=()=>{if(wait<=0){b.disabled=false;b.textContent='Enviar enlace';return}b.textContent='Reenviar en '+wait+' s';wait--;setTimeout(tick,1000)};tick()}};
$('resetSaveBtn').onclick=async()=>{const b=$('resetSaveBtn');msg($('loginMsg'),'');b.disabled=true;
 try{await saveNewPassword($('newPass').value,$('newPass2').value);$('newPass').value=$('newPass2').value='';authView('loginForm');msg($('loginMsg'),'Contraseña actualizada. Ingresá con tu email y la contraseña nueva.','okmsg')}
 catch(e){if(recovery?.expired){$('newPass').value=$('newPass2').value='';authView('forgotForm')}msg($('loginMsg'),e.message,'err')}
 finally{b.disabled=false}};
async function start(){$('loginView').classList.add('hide');$('appView').classList.remove('hide');$('nav').classList.remove('hide');document.body.classList.add('inapp');cart=STORE.get('forma_cart',[]);renderCart();await loadProfile();showSection('dash');await loadData();await syncPending();window.loadDashboard?.()}
window.addEventListener('online',()=>{network();syncPending()});window.addEventListener('offline',network);network();
if(recovery?.token)authView('resetForm');else if(recovery?.expired){authView('forgotForm');msg($('loginMsg'),RECOVERY_EXPIRED,'err')}
if(session&&!recovery)start().catch(e=>{
 $('appView').classList.add('hide');$('nav').classList.add('hide');document.body.classList.remove('inapp');$('loginView').classList.remove('hide');
 msg($('loginMsg'),isNetworkFailure(e)?'Para preparar el uso sin internet, iniciá sesión una vez con conexión.':'No se pudo abrir la cuenta. Verificá tu conexión o volvé a iniciar sesión.','err');
});if('serviceWorker'in navigator)navigator.serviceWorker.register('sw.js').catch(()=>{});
