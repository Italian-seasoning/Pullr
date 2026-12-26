window.addEventListener("message", function onPageMessage(event) {
  if (event.source !== window) return;
  if (event.data?.source !== "pullr-page-capture") return;

  const runtime = globalThis.chrome?.runtime;
  // Open pages can retain this listener after the extension is reloaded or disabled.
  if (!runtime?.id || typeof runtime.sendMessage !== "function") {
    window.removeEventListener("message", onPageMessage);
    return;
  }

  let url;
  try {
    url = new URL(event.data.url);
    if (!["http:", "https:"].includes(url.protocol)) return;
  } catch {
    return;
  }

  let posterURL = "";
  try {
    const poster = new URL(event.data.posterURL);
    if (["http:", "https:"].includes(poster.protocol)) posterURL = poster.href;
  } catch {}

  try {
    void runtime.sendMessage({
      action: "recordPageStream",
      url: url.href,
      posterURL,
      manifestRole: ["master", "media"].includes(event.data.manifestRole) ? event.data.manifestRole : "",
      contentType: String(event.data.contentType || "").slice(0, 200),
      frameURL: location.href,
      origin: location.origin,
      userAgent: navigator.userAgent
    }).catch(() => {});
  } catch {
    // The extension context can also be invalidated between the check and the send.
    window.removeEventListener("message", onPageMessage);
  }
});
