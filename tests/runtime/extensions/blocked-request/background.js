// Whether a request of the extension's own is answered, though lists block it.
self.loads = (url) => fetch(url).then(() => true, () => false);
