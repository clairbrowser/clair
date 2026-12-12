// Draws the action's icon, a blue square with a white disc, and sets a badge
// in a colour of its own, so compare.sh sees an icon and both kinds of badge.
function draw(size) {
  const canvas = new OffscreenCanvas(size, size);
  const context = canvas.getContext('2d');
  context.fillStyle = '#2f6fd6';
  context.fillRect(0, 0, size, size);
  context.fillStyle = '#ffffff';
  context.beginPath();
  context.arc(size / 2, size / 2, size / 4, 0, 2 * Math.PI);
  context.fill();
  return context.getImageData(0, 0, size, size);
}

function decorate() {
  chrome.action.setIcon({imageData: {16: draw(16), 32: draw(32)}});
  chrome.action.setBadgeText({text: '12'});
  chrome.action.setBadgeBackgroundColor({color: '#1d8a4e'});
}

chrome.runtime.onInstalled.addListener(decorate);
chrome.runtime.onStartup.addListener(decorate);
decorate();
