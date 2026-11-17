// FORMA PWA — cache exclusivo de recursos públicos. Nunca cachear API, sesiones ni pagos.
const CACHE='forma-staging-v14-20261118-ux2';
const STATIC=['./','./index.html','./app.js','./dashboard.js','./inventory.js','./config.js','./cliente.html','./cliente.js','./manifest.json','./icon.svg','./icon-192.png','./icon-512.png','./logo.png'];
self.addEventListener('install',event=>{
 event.waitUntil((async()=>{
  const cache=await caches.open(CACHE);
  await cache.addAll(STATIC);
  const page=await cache.match('./index.html'),html=await page.text();
  const scripts=[...html.matchAll(/<script\b[^>]*\bsrc=["']([^"']+)["']/gi)]
    .map(m=>new URL(m[1],self.location.href)).filter(u=>u.origin===self.location.origin).map(u=>u.href);
  await cache.addAll([...new Set(scripts)]);
  await self.skipWaiting();
 })());
});
self.addEventListener('activate',event=>{
 event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));
});
self.addEventListener('fetch',event=>{
 const req=event.request;
 if(req.method!=='GET')return;
 const url=new URL(req.url);
 if(url.origin!==self.location.origin)return;
 if(url.pathname.startsWith('/.netlify/')||url.pathname.startsWith('/api/')||url.pathname.startsWith('/rest/')||url.pathname.startsWith('/auth/'))return;
 if(req.mode==='navigate'){
  event.respondWith(fetch(req).then(response=>{
   if(response.ok){
    const copy=response.clone();
    event.waitUntil(caches.open(CACHE).then(cache=>cache.put(url.pathname.endsWith('cliente.html')?'./cliente.html':'./index.html',copy)));
   }
   return response;
  }).catch(()=>caches.match(url.pathname.endsWith('cliente.html')?'./cliente.html':'./index.html')));
  return;
 }
 const isStatic=/\.(?:js|css|png|jpe?g|svg|webp|ico|json)$/i.test(url.pathname);
 if(!isStatic)return;
 // Los scripts y configuraciones se consultan primero en red para no mantener
 // una versión vieja de la lógica cuando se publica una nueva actualización.
 if(/\.(?:js|css|json)$/i.test(url.pathname)){
  event.respondWith(fetch(req).then(response=>{
   if(response.ok&&response.type==='basic'){
    const copy=response.clone();
    event.waitUntil(caches.open(CACHE).then(cache=>cache.put(req,copy)));
   }
   return response;
  }).catch(()=>caches.match(req)));
  return;
 }
 event.respondWith(caches.match(req).then(cached=>cached||fetch(req).then(response=>{
  if(response.ok&&response.type==='basic'){
   const copy=response.clone();
   event.waitUntil(caches.open(CACHE).then(cache=>cache.put(req,copy)));
  }
  return response;
 })));
});

self.addEventListener('message',event=>{
 if(event.data?.type!=='CACHE_CATALOG_IMAGES'||!Array.isArray(event.data.urls))return;
 const urls=[...new Set(event.data.urls)].map(u=>new URL(u,self.location.href))
  .filter(u=>u.origin===self.location.origin&&u.pathname.startsWith('/assets/services/')&&/\.(png|jpe?g|webp)$/i.test(u.pathname));
 event.waitUntil((async()=>{
  const cache=await caches.open(CACHE);
  await Promise.allSettled(urls.map(async url=>{
   if(await cache.match(url.href))return;
   const response=await fetch(url.href);
   if(response.ok&&(response.headers.get('content-type')||'').startsWith('image/'))await cache.put(url.href,response);
  }));
 })());
});
