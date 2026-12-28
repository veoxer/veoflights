// Flight Scanner is no longer an installable web app. Browsers that installed it still ask for this file,
// so it stays here to delete the old caches and remove itself.
self.addEventListener("install", () => self.skipWaiting());
self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    await Promise.all((await caches.keys()).map(key => caches.delete(key)));
    await self.registration.unregister();
  })());
});
