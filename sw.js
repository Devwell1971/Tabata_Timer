const CACHE="workout-timer-pro-web-1-01";
const FILES=["./","./index.html","./styles.css","./screens.js","./core.js","./icon.svg",
 "./manifest.webmanifest","./banner.webp","./icon-192.png","./icon-512.png",
 "./inter-latin-wght-normal.woff2","./inter-latin-wght-italic.woff2"];
self.addEventListener("install",event=>{
 event.waitUntil(caches.open(CACHE).then(cache=>cache.addAll(FILES.map(file=>new Request(file,{cache:"reload"})))).then(()=>self.skipWaiting()));
});
self.addEventListener("activate",event=>{
 event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k==="tempo-fit-web-v1"||
  (k.startsWith("workout-timer-pro-")&&k!==CACHE)).map(k=>caches.delete(k)))).then(()=>self.clients.claim()));
});
self.addEventListener("fetch",event=>{
 const request=event.request;
 if(request.method!=="GET"||!request.url.startsWith(self.registration.scope))return;
 event.respondWith(fetch(request).catch(async()=>{
  const cache=await caches.open(CACHE);
  return await cache.match(request,{ignoreSearch:true})||Response.error();
 }));
});
