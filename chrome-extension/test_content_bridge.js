const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

const source = fs.readFileSync(`${__dirname}/content-bridge.js`, "utf8");
const streamURL = "https://cdn.example.com/video.m3u8";

function makeBridge() {
  const listeners = new Set();
  const messages = [];
  const runtime = {
    id: "pullr-test",
    sendMessage: (message) => {
      messages.push(message);
      return Promise.resolve();
    }
  };
  const context = vm.createContext({
    URL,
    chrome: { runtime },
    location: { href: "https://player.example.com/watch", origin: "https://player.example.com" },
    navigator: { userAgent: "Pullr test" },
    addEventListener: (type, listener) => { if (type === "message") listeners.add(listener); },
    removeEventListener: (type, listener) => { if (type === "message") listeners.delete(listener); }
  });
  vm.runInContext("window = globalThis", context);
  vm.runInContext(source, context);

  return {
    context, runtime, messages, listeners,
    emit() {
      context.testEvent = { data: { source: "pullr-page-capture", url: streamURL } };
      vm.runInContext("testEvent.source = window", context);
      for (const listener of listeners) listener(context.testEvent);
    }
  };
}

async function run() {
  const missingRuntime = makeBridge();
  delete missingRuntime.context.chrome.runtime;
  assert.doesNotThrow(() => missingRuntime.emit(), "A stale bridge must tolerate a missing chrome.runtime");
  assert.equal(missingRuntime.listeners.size, 0, "A stale bridge must detach its page listener");
  assert.equal(missingRuntime.messages.length, 0);

  for (const invalidate of [
    bridge => { delete bridge.context.chrome; },
    bridge => { delete bridge.runtime.id; },
    bridge => { delete bridge.runtime.sendMessage; }
  ]) {
    const bridge = makeBridge();
    bridge.emit();
    assert.equal(bridge.messages.length, 1, "A valid extension must forward captured streams");
    assert.equal(bridge.messages[0].action, "recordPageStream");
    assert.equal(bridge.messages[0].url, streamURL);
    invalidate(bridge);
    assert.doesNotThrow(() => bridge.emit(), "Invalidation after a successful send must not crash");
    assert.equal(bridge.listeners.size, 0);
    bridge.emit();
    assert.equal(bridge.messages.length, 1, "A detached listener must stop forwarding");
  }

  const invalidatedDuringSend = makeBridge();
  invalidatedDuringSend.runtime.sendMessage = () => { throw new Error("Extension context invalidated."); };
  assert.doesNotThrow(() => invalidatedDuringSend.emit(), "Invalidation during sendMessage must not escape");
  assert.equal(invalidatedDuringSend.listeners.size, 0);

  const rejectedSend = makeBridge();
  rejectedSend.runtime.sendMessage = () => Promise.reject(new Error("Could not establish connection. Receiving end does not exist."));
  rejectedSend.emit();
  await new Promise(setImmediate); // An unhandled send rejection must fail this test.
  assert.equal(rejectedSend.listeners.size, 1, "A temporary receiver failure must allow later captures");
  rejectedSend.runtime.sendMessage = message => {
    rejectedSend.messages.push(message);
    return Promise.resolve();
  };
  rejectedSend.emit();
  assert.equal(rejectedSend.messages.length, 1, "The bridge must recover after a temporary send failure");
  console.log("Content bridge checks passed.");
}

run().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
