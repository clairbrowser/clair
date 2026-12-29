// A shared worker that opens a WebSocket to a host the lists block, and says
// what became of it. The suite's server has no WebSockets, so it fails anyway:
// the server knows whether it was asked.
const outcome = new Promise((resolve) => {
  const socket = new WebSocket(`ws://ads.test:${location.search.slice(1)}/socket?from-a-worker`);
  socket.onopen = () => resolve('opened');
  socket.onerror = () => resolve('failed');
});
self.onconnect = (event) => outcome.then((text) => event.ports[0].postMessage(text));
