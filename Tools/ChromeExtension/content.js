// Bridges Safari Web Extension native messaging (App Group) with kards_overlay.js
(async function () {
  const api = typeof browser !== "undefined" ? browser : chrome;
  if (!api || !api.runtime) return;

  try {
    const resp = await api.runtime.sendMessage({ type: "kardsFetchOutgoing" });
    if (resp && resp.data) {
      window.__kardsBridgeData = resp.data;
    }
  } catch (_) {}
})();
