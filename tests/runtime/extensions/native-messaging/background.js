// What the native messaging host `name` answers `text`, or Chromium's reason
// why it couldn't be asked.
self.ask = (name, text) =>
  new Promise((resolve) =>
    chrome.runtime.sendNativeMessage(name, { text }, (answer) =>
      resolve(chrome.runtime.lastError ? chrome.runtime.lastError.message : answer.text)));
