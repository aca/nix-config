importScripts("downloads.js");

async function switchTab(tab, delta) {
  const tabs = await chrome.tabs.query({ windowId: tab.windowId });
  const index = (tab.index + delta + tabs.length) % tabs.length;
  const next = tabs.find(candidate => candidate.index === index);
  if (next) await chrome.tabs.update(next.id, { active: true });
}

async function closeOtherTabs(tab) {
  const tabs = await chrome.tabs.query({ windowId: tab.windowId });
  if (!tabs.some(candidate => candidate.id === tab.id && candidate.active)) return;
  const others = tabs.filter(candidate => candidate.id !== tab.id).map(candidate => candidate.id);
  if (others.length) await chrome.tabs.remove(others);
}

chrome.runtime.onMessage.addListener((message, { tab, frameId }, respond) => {
  if (!tab) return;
  if (message === "tabNumber") respond(tab.index + 1);
  if (message === "commandMode") {
    chrome.tabs.sendMessage(tab.id, message, { frameId: 0 }).catch(() => {});
  }
  if (message === "only" && frameId === 0) {
    closeOtherTabs(tab).then(() => respond(true), () => respond(false));
    return true;
  }
  if (message === "getShortcuts" || message === "toggleShortcuts") {
    chrome.tabs.sendMessage(tab.id, message, { frameId: 0 }).then(respond, () => respond());
    return true;
  }
  if (message?.type === "setShortcuts") {
    chrome.tabs.sendMessage(tab.id, message).catch(() => {});
  }
  if (message === "previousTab") switchTab(tab, -1);
  if (message === "nextTab") switchTab(tab, 1);
  if (message?.type === "openLink" && /^https?:\/\//.test(message.url)) {
    chrome.tabs.create({
      windowId: tab.windowId,
      openerTabId: tab.id,
      index: tab.index + 1,
      url: message.url,
      active: message.active,
    });
  }
  // Chrome rejects navigation at either end of the tab's history.
  if (message === "back") chrome.tabs.goBack(tab.id).catch(() => {});
  if (message === "forward") chrome.tabs.goForward(tab.id).catch(() => {});
});

async function renumber(windowId, start) {
  const tabs = await chrome.tabs.query({ windowId });
  for (const tab of tabs) {
    if (tab.index < start || tab.discarded) continue;
    // Internal pages and tabs still loading may have no content script.
    chrome.tabs.sendMessage(tab.id, { number: tab.index + 1 }).catch(() => {});
  }
}

chrome.tabs.onCreated.addListener(tab => renumber(tab.windowId, tab.index + 1));
chrome.tabs.onRemoved.addListener((_, info) => {
  if (!info.isWindowClosing) renumber(info.windowId, 0);
});
chrome.tabs.onMoved.addListener((_, info) => renumber(info.windowId, Math.min(info.fromIndex, info.toIndex)));
chrome.tabs.onDetached.addListener((_, info) => renumber(info.oldWindowId, info.oldPosition));
chrome.tabs.onAttached.addListener((_, info) => renumber(info.newWindowId, info.newPosition));
