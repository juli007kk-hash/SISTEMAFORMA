// FORMA PWA — cache exclusivo de recursos públicos. Nunca cachear API, sesiones ni pagos.
const CACHE='forma-staging-v3-3-20261018';
const STATIC=['./','./index.html','./app.js','./inventory.js','./config.js','./cliente.html','./cliente.js','./manifest.json','./icon.svg','./logo.png'];
self.addEventListener('install',event=>{
 event.waitUntil(caches.open(CACHE).then(cache=>cache.addAll(STATIC)).then(()=>self.skipWaiting()));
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
  event.respondWith(fetch(req).catch(()=>caches.match('./index.html')));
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
