const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");
require("./stream-capture.js");

async function popup({ url, tabs, streams = [], nativeAvailable = true, nativeResponse = () => ({ ok: true }) }) {
  const elements = new Map();
  const element = (selector) => {
    if (!elements.has(selector)) elements.set(selector, {
      hidden: false, disabled: false, textContent: "", listeners: {},
      classList: { toggle() {} }, children: [], replaceChildren() { this.children = []; }, append(...children) { this.children.push(...children); }, setAttribute(key, value) { this[key] = value; },
      addEventListener(name, callback) { this.listeners[name] = callback; }
    });
    return elements.get(selector);
  };
  const buttons = ["capture", "batch", "tracking"].map(view =>
    Object.assign(element("switch-" + view), { dataset: { view } }));
  const messages = [], nativeMessages = [], openedTabs = [];
  const context = vm.createContext({
    URL, URLSearchParams, console, PullrStreamCapture: globalThis.PullrStreamCapture,
    PullrWebsiteTracker: { activityForTab: () => null }, navigator: { userAgent: "Test" },
    document: { querySelector: element, querySelectorAll: selector => selector === "[data-view]" ? buttons : [], createElement: () => element(Math.random()) },
    chrome: {
      tabs: {
        query: async (options) => !options.active && tabs ? tabs : [{ id: 1, windowId: 2, title: "Test video", url }],
        create: async (tab) => openedTabs.push(tab), captureVisibleTab: async () => ""
      },
      runtime: {
        sendMessage: async (message) => { messages.push(message); return { streams }; },
        sendNativeMessage: async (_host, message) => {
          nativeMessages.push(message);
          if (!nativeAvailable) throw new Error("Native helper unavailable");
          return nativeResponse(message);
        }
      },
      storage: { onChanged: { addListener() {} }, local: { get: async () => ({}), set: async () => {} } }
    }
  });
  vm.runInContext(fs.readFileSync(`${__dirname}/popup.js`, "utf8"), context);
  await new Promise(setImmediate);
  return { elements, messages, nativeMessages, openedTabs };
}

(async () => {
  {
    const view = await popup({ url: "https://www.youtube.com/watch?v=abc&list=RDabc&start_radio=1" });
    assert.equal(view.elements.get("#send-page").disabled, false, "YouTube does not require a captured stream");
    assert.match(view.elements.get("#send-page").textContent, /Download video/);
    assert.equal(view.messages.some((message) => message.action === "streamsForTab"), false);
    await view.elements.get("#send-page").listeners.click();
    const message = view.nativeMessages[0];
    assert.equal(message.url, "https://www.youtube.com/watch?v=abc");
    assert.equal(message.presetID, "B2C3D4E5-F6A7-48B9-8C20-222222222222");
    assert.equal(message.start, true);
    assert.equal(message.captureKind, undefined, "YouTube must bypass anime stream probing");
  }
  const fallback = await popup({ url: "https://youtu.be/abc", nativeAvailable: false });
  await fallback.elements.get("#send-page").listeners.click();
  const link = new URL(fallback.openedTabs[0].url);
  assert.equal(link.searchParams.get("presetID"), "B2C3D4E5-F6A7-48B9-8C20-222222222222");
  assert.equal(link.searchParams.get("start"), "1");
  assert.equal(link.searchParams.has("captureKind"), false);

  const tabs = [
    { url: "https://youtu.be/abc?list=123", title: "First" },
    { url: "https://music.youtube.com/watch?v=abc", title: "Duplicate" },
    { url: "https://youtu.be/private", title: "Private window", incognito: true },
    { url: "https://www.youtube.com/shorts/def", title: "Second - YouTube" },
    { url: "https://www.youtube.com/playlist?list=123" },
    { url: "https://example.com/watch?v=other" }
  ];
  const batch = await popup({ url: "chrome://newtab/", tabs });
  assert.equal(batch.elements.get("switch-batch")["aria-pressed"], "true");
  assert.equal(batch.elements.get("#quality-row").hidden, false);
  batch.elements.get("switch-tracking").listeners.click();
  assert.equal(batch.elements.get("#quality-row").hidden, true);
  batch.elements.get("switch-batch").listeners.click();
  assert.equal(batch.elements.get("#tracking-view").hidden, true);
  const list = batch.elements.get("#video-list").children;
  assert.equal(list.length, 2);
  assert.equal(list[1].children[1].textContent, "Second");
  assert.equal(batch.nativeMessages.length, 0);
  batch.elements.get("#quality").value = "compact";
  await batch.elements.get("#send-batch").listeners.click();
  assert.equal(batch.nativeMessages.length, 1);
  assert.equal(batch.nativeMessages[0].action, "batch");
  assert.deepEqual([...batch.nativeMessages[0].ids], ["abc", "def"]);
  assert.equal(batch.nativeMessages[0].presetID, "C3D4E5F6-A7B8-49C0-8D30-333333333333");
  const first = list[0].children[0];
  first.checked = false;
  first.listeners.change();
  await batch.elements.get("#review-batch").listeners.click();
  assert.equal(batch.nativeMessages[1].action, "reviewBatch");
  assert.deepEqual([...batch.nativeMessages[1].ids], ["def"]);
  batch.elements.get("#select-all").listeners.click();
  batch.elements.get("#select-all").listeners.click();
  assert.equal(batch.elements.get("#send-batch").disabled, true);
  const many = await popup({ url: "chrome://newtab/", tabs: Array.from({length: 201}, (_, i) => ({url: "https://youtu.be/v" + i})) });
  await many.elements.get("#send-batch").listeners.click();
  assert.equal(many.nativeMessages[0].ids.length, 200);
  many.elements.get("#select-all").listeners.click();
  assert.equal(many.elements.get("#select-all").textContent, "Select first 200");
  const noHost = await popup({ url: "https://example.com", tabs, nativeAvailable: false });
  await noHost.elements.get("#send-batch").listeners.click();
  const batchURL = new URL(noHost.openedTabs[0].url);
  assert.equal(batchURL.host, "batch");
  assert.equal(batchURL.searchParams.get("ids"), "abc,def");
  for (const url of ["https://www.pinterest.ca/pin/123/", "https://pin.it/Abc", "https://v1.pinimg.com/path/test.mp4"]) {
    const pin = await popup({ url });
    assert.equal(pin.elements.get("#send-page").disabled, false);
    await pin.elements.get("#send-page").listeners.click();
    assert.equal(pin.nativeMessages[0].url, url);
    assert.equal(pin.nativeMessages[0].start, true);
  }
  assert.equal(globalThis.PullrStreamCapture.isPin("https://www.pinterest.com.evil.example/pin/123"), false);
  assert.equal(globalThis.PullrStreamCapture.isPin("https://pinterest.com/ideas/travel"), false);

  const embedded = await popup({ url: "https://anime.example/watch/1", streams: [{ url: "https://cdn.example/master.m3u8", kind: "hls", label: "HLS" }] });
  await embedded.elements.get("#send-page").listeners.click();
  assert.equal(embedded.nativeMessages[0].captureKind, "hls");
  const empty = await popup({ url: "https://anime.example/watch/1" });
  assert.equal(empty.elements.get("#send-page").disabled, true);
  const music = await popup({ url: "https://www.youtube.com/watch?v=abc", nativeResponse: (message) => message.action === "findAppleMusic"
    ? { ok: false, error: "confirm_match", title: "Song", artist: "Artist", url: "https://music.apple.com/ca/album/1" }
    : { ok: true } });
  await music.elements.get("#apple-music").listeners.click();
  assert.equal(music.elements.get("#confirm-apple-music").hidden, false);
  assert.match(music.elements.get("#confirm-apple-music").textContent, /Song.*Artist/);
  assert.equal(music.nativeMessages.length, 1, "An uncertain match must not open without confirmation");
  await music.elements.get("#confirm-apple-music").listeners.click();
  assert.equal(music.nativeMessages[1].action, "openAppleMusicMatch");
  assert.equal(music.nativeMessages[1].url, "https://music.apple.com/ca/album/1");
  console.log("Popup YouTube, native fallback, and embedded stream checks passed.");
})().catch((error) => { console.error(error); process.exitCode = 1; });
