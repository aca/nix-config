// Home Manager installs this as the Vivaldi worker under a build-specific name.
importScripts("background.js");

async function checkUpdate() {
  const response = await fetch(chrome.runtime.getURL("reload.json"), { cache: "no-store" });
  const worker = await response.json();
  if (worker && chrome.runtime.getURL(worker) !== self.location.href) chrome.runtime.reload();
}

chrome.alarms.onAlarm.addListener(alarm => {
  if (alarm.name === "rok-update") checkUpdate().catch(console.warn);
});
// Each alarm wakes the worker and writes to disk. Alarms outlive reloads, so
// also replace one left with an older period.
const periodInMinutes = 60;
chrome.alarms.get("rok-update").then(alarm => {
  if (alarm?.periodInMinutes !== periodInMinutes) chrome.alarms.create("rok-update", { periodInMinutes });
});
