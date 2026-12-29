// A shared worker that opens a WebSocket to a host the lists block.
new WebSocket(`ws://ads.test:${location.search.slice(1)}/socket?from-a-worker`);
