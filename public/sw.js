// Service worker minimal de Backline : rend l'app installable (PWA) et
// met en cache le shell + les fichiers audio signés pour un usage hors-ligne.
const SHELL_CACHE = "backline-shell-v1";
const AUDIO_CACHE = "backline-audio-v1";

const SHELL = [
  "/",
  "/manifest.webmanifest",
  "/icons/icon-192.png",
  "/icons/icon-512.png",
];

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches.open(SHELL_CACHE).then((cache) => cache.addAll(SHELL)).then(() => self.skipWaiting())
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(
          keys
            .filter((k) => k !== SHELL_CACHE && k !== AUDIO_CACHE)
            .map((k) => caches.delete(k))
        )
      )
      .then(() => self.clients.claim())
  );
});

const isAudioGet = (url) =>
  url.method === "GET" &&
  (url.pathname.includes("/storage/v1/object/sign/") ||
    url.pathname.includes("/storage/v1/object/public/"));

self.addEventListener("fetch", (event) => {
  const { request } = event;
  const url = new URL(request.url);

  // Fichiers audio signés Supabase : cache-first (ils sont immuables via leur
  // URL signée), réseau en repli.
  if (isAudioGet(url)) {
    event.respondWith(
      caches.open(AUDIO_CACHE).then(async (cache) => {
        const hit = await cache.match(request);
        if (hit) return hit;
        const res = await fetch(request);
        if (res.ok) cache.put(request, res.clone());
        return res;
      })
    );
    return;
  }

  // Navigations : réseau d'abord, shell en repli hors-ligne.
  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request).catch(() => caches.match("/"))
    );
    return;
  }

  // Statiques same-origin : cache-first.
  if (request.method === "GET" && url.origin === self.location.origin) {
    event.respondWith(
      caches.match(request).then(
        (hit) =>
          hit ||
          fetch(request).then((res) => {
            if (res.ok) {
              const copy = res.clone();
              caches.open(SHELL_CACHE).then((cache) => cache.put(request, copy));
            }
            return res;
          })
      )
    );
  }
});
