// The runtime suite calls this over DevTools (refine-tab-close-and-launch
// D7): it removes the active tab of the window, as an extension would, and
// returns that tab's URL at once. A page that asks before leaving keeps the
// removal waiting for the user's answer, so it isn't awaited.
async function removeActiveTab() {
  const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
  if (!tab) {
    return '';
  }
  chrome.tabs.remove(tab.id).catch(() => {});
  return tab.url || tab.pendingUrl || '';
}
