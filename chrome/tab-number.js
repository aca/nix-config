(() => {
  if (window !== window.top) return;
  let prefix = "";

  function updateTitle() {
    if (!prefix || !document.head || document.title.startsWith(prefix)) return;
    const title = document.title.replace(/^\[\d+\]\u2009/, "");
    document.title = prefix + (title || location.hostname);
  }

  function setNumber(number) {
    prefix = `[${number}]\u2009`;
    updateTitle();
  }

  chrome.runtime.onMessage.addListener(({ number }) => {
    if (Number.isInteger(number)) setNumber(number);
  });
  async function refresh() {
    setNumber(await chrome.runtime.sendMessage("tabNumber"));
  }
  window.addEventListener("pageshow", event => {
    if (event.persisted) refresh();
  });
  document.addEventListener("DOMContentLoaded", () => {
    if (!document.head) return;
    refresh();
    new MutationObserver(updateTitle).observe(document.head, {
      childList: true, characterData: true, subtree: true,
    });
  });
})();
