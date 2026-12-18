// Service worker do Hub (app instalável).
// Regra principal: sempre buscar a versão mais nova na internet primeiro.
// A cópia guardada só é usada quando não há conexão, para não travar versões novas.
// Chamadas ao Supabase e a outros sites nunca passam por aqui.
var CACHE = "hub-v2";

self.addEventListener("install", function () { self.skipWaiting(); });

self.addEventListener("activate", function (e) {
  e.waitUntil(
    caches.keys()
      .then(function (nomes) {
        return Promise.all(nomes.filter(function (n) { return n !== CACHE; }).map(function (n) { return caches.delete(n); }));
      })
      .then(function () { return self.clients.claim(); })
  );
});

self.addEventListener("fetch", function (e) {
  var req = e.request;
  if (req.method !== "GET") return;
  var url = new URL(req.url);
  if (url.origin !== self.location.origin) return; // Supabase, CDN, fontes: direto na internet

  e.respondWith(
    fetch(req, { cache: "no-cache" })
      .then(function (resp) {
        if (resp && resp.ok && resp.type === "basic") {
          var copia = resp.clone();
          caches.open(CACHE).then(function (c) { c.put(req, copia); });
        }
        return resp;
      })
      .catch(function () {
        return caches.match(req, { ignoreSearch: req.mode === "navigate" }).then(function (r) {
          return r || new Response("Sem conexão com a internet. Tente de novo em instantes.", {
            status: 503, headers: { "Content-Type": "text/plain; charset=utf-8" }
          });
        });
      })
  );
});
