const assert = require("node:assert/strict");
const test = require("node:test");
const fs = require("node:fs");
const vm = require("node:vm");

let listener;
const onDeterminingFilename = { addListener(fn) { listener = fn; } };
vm.runInNewContext(fs.readFileSync(require.resolve("../chrome/downloads.js"), "utf8"), {
  chrome: { downloads: { onDeterminingFilename } }, URL,
});

function suggest(overrides = {}) {
  const calls = [];
  listener({
    referrer: "https://example.org/posts/1",
    url: "https://cdn.example.net/files/report.pdf",
    startTime: new Date(2026, 0, 2, 0, 15).toISOString(),
    filename: "report.pdf",
    ...overrides,
  }, result => calls.push(result));
  assert.equal(calls.length, 1);
  return calls[0];
}

test("uses local date, referring site and unique names", () => {
  const result = suggest();
  assert.equal(result.filename, "web/2026-01-02/example.org/report.pdf");
  assert.equal(result.conflictAction, "uniquify");
});

test("keeps browser defaults when the rule does not match", () => {
  for (const item of [{ referrer: "" }, { url: "data:text/plain,abc" }, { referrer: "file:///a" }]) {
    assert.equal(suggest(item), undefined);
  }
});

test("keeps filenames in the site directory", () => {
  const filename = encodeURIComponent("한글.txt".normalize("NFD"));
  assert.equal(suggest({ filename }).filename, "web/2026-01-02/example.org/한글.txt");
  assert.equal(suggest({ filename: "../100%.txt" }).filename, "web/2026-01-02/example.org/100%.txt");
  assert.equal(suggest({ filename: "..%2Ffile" }).filename, "web/2026-01-02/example.org/..%2Ffile");
  assert.equal(suggest({ filename: ".." }), undefined);
});
