// NexLoot-Webapp: nur für Mitteilungen. Speichert nichts zwischen - die Seite kommt immer frisch vom Server.
self.addEventListener("install", function () { self.skipWaiting(); });
self.addEventListener("activate", function (ev) { ev.waitUntil(self.clients.claim()); });

// Mitteilung anzeigen. Der Inhalt ist so aufgebaut, dass neuere iPhones sie auch ohne dieses Skript anzeigen (web_push 8030).
self.addEventListener("push", function (ev) {
  var d = {}, n;
  try { d = ev.data ? ev.data.json() : {}; } catch (e) { d = {}; }
  n = (d && d.notification) || {};
  var base = self.registration.scope;
  ev.waitUntil(self.registration.showNotification(String(n.title || "NexLoot"), {
    body: String(n.body || ""), lang: n.lang || "de", dir: "ltr", tag: n.tag || undefined, renotify: !!n.tag,
    icon: new URL("icon-192.png", base).href, badge: new URL("badge.png", base).href, data: { url: String(n.navigate || base) }
  }));
});

// Antippen: das offene Fenster nach vorne holen (oder eines aufmachen) und zur richtigen Stelle gehen
self.addEventListener("notificationclick", function (ev) {
  ev.notification.close();
  var base = self.registration.scope, url = (ev.notification.data && ev.notification.data.url) || base;
  if (url.indexOf(base) !== 0) url = base;
  ev.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then(function (l) {
    for (var i = 0; i < l.length; i++) {
      if (l[i].url.indexOf(base) !== 0) continue;
      l[i].postMessage({ nex: "open", hash: url.split("#")[1] || "" });
      return l[i].focus ? l[i].focus().catch(function () { return self.clients.openWindow(url); }) : null;
    }
    return self.clients.openWindow(url);
  }));
});
