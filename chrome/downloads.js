// Group downloads by the referring site, even when a CDN hosts the file.
function downloadPath({ url, referrer, startTime, filename }) {
  const source = URL.parse(referrer);
  if (!source?.hostname || !/:\/\/[^/]+\//.test(url)) return;

  const host = source.host.replaceAll(":", "_");
  let name = filename.split(/[\\/]/).pop();
  if (name.includes("%")) {
    try {
      const decoded = decodeURIComponent(name);
      if (!/[\\/\x00-\x1f]/.test(decoded)) name = decoded;
    } catch {
      // A literal percent sign is valid in a filename.
    }
  }
  if (!name || /^\.+$/.test(name) || /^\.+$/.test(host)) return;

  const date = new Date(startTime);
  if (Number.isNaN(date.getTime())) return;
  const month = String(date.getMonth() + 1).padStart(2, "0");
  const day = String(date.getDate()).padStart(2, "0");
  return `web/${date.getFullYear()}-${month}-${day}/${host}/${name.normalize("NFC")}`;
}

chrome.downloads.onDeterminingFilename.addListener((item, suggest) => {
  const filename = downloadPath(item);
  if (filename) suggest({ filename, conflictAction: "uniquify" });
  else suggest();
});
