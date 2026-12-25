// The runtime suite calls these over DevTools, as an extension would act.

// Removes the active tab of the window and returns that tab's URL at once. A
// page that asks before leaving keeps the removal waiting for the user's
// answer, so it isn't awaited.
async function removeActiveTab() {
  const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
  return remove(tab);
}

// The same for the window that isn't the last one focused.
async function removeOtherWindowsActiveTab() {
  const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: false});
  return remove(tab);
}

// Loads `url` in the active tab of the window.
async function openInActiveTab(url) {
  const [tab] = await chrome.tabs.query({active: true, lastFocusedWindow: true});
  await chrome.tabs.update(tab.id, {url});
}

function remove(tab) {
  if (!tab) {
    return '';
  }
  chrome.tabs.remove(tab.id).catch(() => {});
  return tab.url || tab.pendingUrl || '';
}
