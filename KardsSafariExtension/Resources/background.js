const api = typeof browser !== "undefined" ? browser : chrome;

api.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message.type === "kardsFetchOutgoing") {
    if (api.runtime.sendNativeMessage) {
      api.runtime.sendNativeMessage("com.pokevault.ultra", { action: "fetchOutgoing" })
        .then(res => sendResponse({ data: res }))
        .catch(() => sendResponse({ data: null }));
      return true;
    }
    api.storage.local.get(["kardsOutgoing"], res => sendResponse({ data: res.kardsOutgoing || null }));
    return true;
  }

  if (message.type === "kardsEvent") {
    if (api.runtime.sendNativeMessage) {
      api.runtime.sendNativeMessage("com.pokevault.ultra", { action: "incomingEvent", event: message.payload })
        .then(() => sendResponse({ ok: true }))
        .catch(() => sendResponse({ ok: false }));
      return true;
    }
    sendResponse({ ok: true });
    return false;
  }
});
