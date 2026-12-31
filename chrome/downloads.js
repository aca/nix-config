// Chrome already knows the final URL and Content-Disposition filename here.
function downloadRequest(item) {
  const url = URL.parse(item.finalUrl || item.url);
  if (!url || !["https:", "http:"].includes(url.protocol) || url.username || url.password) return;
  if (item.incognito || item.paused || item.state !== "in_progress" || item.danger !== "safe") return;

  const host = url.hostname.replaceAll(":", "_");
  let name = item.filename.split(/[\\/]/).pop();
  if (name.includes("%")) {
    try {
      const decoded = decodeURIComponent(name);
      if (!/[\\/\x00-\x1f\x7f]/.test(decoded)) name = decoded;
    } catch {
      // A literal percent sign is valid in a filename.
    }
  }
  if (!name || /^\.+$/.test(name) || /^\.+$/.test(host)) return;

  const date = new Date(item.startTime);
  if (Number.isNaN(date.getTime())) return;
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  const filename = `${date.getFullYear()}-${month}-${day}/${host}/${name.normalize("NFC")}`;
  return { url: url.href, filename };
}

async function handOffDownload(id, request) {
  await chrome.downloads.pause(id);
  try {
    const cookies = await chrome.cookies.getAll({ url: request.url });
    const reply = await chrome.runtime.sendNativeMessage("rok.download", {
      ...request,
      userAgent: navigator.userAgent,
      cookie: cookies.map(({ name, value }) => name ? `${name}=${value}` : value).join("; "),
    });
    if (reply?.ok) {
      await chrome.downloads.cancel(id);
      return;
    }
  } catch (error) {
    console.warn("Could not hand download to tmux", error);
  }
  await chrome.downloads.resume(id);
}

chrome.downloads.onDeterminingFilename.addListener((item, suggest) => {
  const request = downloadRequest(item);
  if (!request) return suggest();

  handOffDownload(item.id, request)
    .catch(error => console.warn("Download unavailable", error))
    .finally(() => suggest({ filename: request.filename, conflictAction: "uniquify" }));
  return true;
});
