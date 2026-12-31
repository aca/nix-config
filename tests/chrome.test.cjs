const assert = require("node:assert/strict");
const test = require("node:test");
const fs = require("node:fs");
const vm = require("node:vm");

const script = fs.readFileSync(require.resolve("../chrome/downloads.js"), "utf8");

async function download(overrides = {}, reply = { ok: true }) {
  const calls = [];
  let listener, request;
  const chrome = {
    cookies: {
      async getAll({ url }) {
        assert.equal(url, item.finalUrl || item.url);
        return [{ name: "session", value: "test" }, { name: "lang", value: "ko" }];
      },
    },
    downloads: {
      onDeterminingFilename: { addListener(fn) { listener = fn; } },
      async pause(id) { calls.push(["pause", id]); },
      async cancel(id) { calls.push(["cancel", id]); },
      async resume(id) { calls.push(["resume", id]); },
    },
    runtime: {
      async sendNativeMessage(host, message) {
        calls.push([host]);
        request = message;
        if (reply instanceof Error) throw reply;
        return reply;
      },
    },
  };
  vm.runInNewContext(script, { chrome, URL, navigator: { userAgent: "Test Browser" } });
  const suggestions = [];
  const item = {
    id: 42,
    danger: "safe",
    state: "in_progress",
    referrer: "https://example.org/posts/1",
    url: "https://example.org/redirect",
    finalUrl: "https://cdn.example.net/files/1?token=abc",
    startTime: new Date(2026, 0, 2, 0, 15).toISOString(),
    filename: "report.pdf",
    ...overrides,
  };
  const pending = listener(item, result => { suggestions.push(result); });
  assert.equal(pending, suggestions.length ? undefined : true);
  await new Promise(resolve => setImmediate(resolve));
  assert.equal(suggestions.length, 1);
  return { calls, request, suggestion: suggestions[0] };
}

test("pauses, sends the final URL and local date, then cancels on acceptance", async () => {
  const { calls, request } = await download({ referrer: "" });
  assert.deepEqual(calls, [["pause", 42], ["rok.download"], ["cancel", 42]]);
  assert.equal(request.url, "https://cdn.example.net/files/1?token=abc");
  assert.equal(request.userAgent, "Test Browser");
  assert.equal(request.cookie, "session=test; lang=ko");
  assert.equal(request.filename, "2026-01-02/cdn.example.net/report.pdf");
});

test("resumes in the same folder if the helper is missing or declines", async () => {
  for (const reply of [new Error("host missing"), { ok: false }, null]) {
    const { calls, suggestion } = await download({ finalUrl: "" }, reply);
    assert.deepEqual(calls, [["pause", 42], ["rok.download"], ["resume", 42]]);
    assert.equal(suggestion.filename, "2026-01-02/example.org/report.pdf");
    assert.equal(suggestion.conflictAction, "uniquify");
  }
});

test("leaves unsupported and private downloads alone", async () => {
  for (const item of [
    { finalUrl: "data:text/plain,abc" }, { finalUrl: "blob:https://example.org/id" },
    { finalUrl: "https://user:secret@example.org/" }, { incognito: true },
    { danger: "dangerous" }, { paused: true }, { filename: ".." }, { startTime: "" },
  ]) {
    const { calls, suggestion } = await download(item);
    assert.deepEqual(calls, []);
    assert.equal(suggestion, undefined);
  }
});

test("keeps filenames in the download host directory", async () => {
  const filename = encodeURIComponent("한글.txt".normalize("NFD"));
  for (const [input, name] of [[filename, "한글.txt"], ["../100%.txt", "100%.txt"], ["..%2Ffile", "..%2Ffile"]]) {
    const { request } = await download({ filename: input });
    assert.equal(request.filename, "2026-01-02/cdn.example.net/" + name);
  }
});
