// KARDS Unified Web Copilot Overlay — Vinted & Cardmarket
// Runs identically inside KARDS VintedBridgeView (WKWebView), Safari iOS Web Extension, and Chrome Desktop MV3.
// Human-in-the-loop 1-tap assistant only: never stores credentials, never runs autonomous background loops.

(function () {
  if (window.__kardsOverlayInstalled) return;
  window.__kardsOverlayInstalled = true;

  const host = (location.hostname || "").toLowerCase();
  const platform = host.includes("cardmarket") ? "cardmarket" : "vinted";

  function getPayload() {
    return window.__kardsBridgeData || { publishQueue: [], quickReplies: [], dailyCap: 15, todayActions: 0 };
  }

  function setNativeValue(el, value) {
    if (!el) return false;
    const proto = el.tagName === "TEXTAREA" ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
    const desc = Object.getOwnPropertyDescriptor(proto, "value");
    if (desc && desc.set) desc.set.call(el, value);
    else el.value = value;
    el.dispatchEvent(new Event("input", { bubbles: true }));
    el.dispatchEvent(new Event("change", { bubbles: true }));
    return true;
  }

  function postToKards(event) {
    if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.kardsBridge) {
      window.webkit.messageHandlers.kardsBridge.postMessage(event);
      return;
    }
    if (typeof browser !== "undefined" && browser.runtime && browser.runtime.sendMessage) {
      browser.runtime.sendMessage({ type: "kardsEvent", payload: event });
      return;
    }
    if (typeof chrome !== "undefined" && chrome.runtime && chrome.runtime.sendMessage) {
      chrome.runtime.sendMessage({ type: "kardsEvent", payload: event });
    }
  }

  function fillListing(item) {
    if (!item) return 0;
    let filled = 0;
    if (platform === "vinted") {
      const titleEl = document.querySelector('input[name="title"], input[id*="title"], input[placeholder*="Titre"]');
      const descEl = document.querySelector('textarea[name="description"], textarea[id*="description"], textarea');
      const priceEl = document.querySelector('input[name="price"], input[id*="price"], input[inputmode="decimal"]');
      if (setNativeValue(titleEl, item.title)) filled++;
      if (setNativeValue(descEl, item.description)) filled++;
      if (setNativeValue(priceEl, String(item.priceEUR.toFixed(2)).replace(".", ","))) filled++;
    } else {
      const commentEl = document.querySelector('input[name="comments"], textarea[name="comments"], input[placeholder*="Comment"]');
      const priceEl = document.querySelector('input[name="price"], input[id*="price"]');
      if (setNativeValue(commentEl, item.description)) filled++;
      if (setNativeValue(priceEl, String(item.priceEUR.toFixed(2)))) filled++;
    }
    return filled;
  }

  function insertReply(text) {
    const box = document.querySelector('textarea, input[type="text"][placeholder*="message"], [contenteditable="true"]');
    if (!box) {
      navigator.clipboard && navigator.clipboard.writeText(text);
      return false;
    }
    if (box.isContentEditable) {
      box.focus();
      box.textContent = text;
      box.dispatchEvent(new Event("input", { bubbles: true }));
      return true;
    }
    return setNativeValue(box, text);
  }

  function captureCurrentPage(stockItemId) {
    const text = document.body ? document.body.innerText : "";
    const viewsMatch = text.match(/(\d+)\s*vues?/i);
    const favMatch = text.match(/(\d+)\s*favoris?/i);
    postToKards({
      kind: "capturedListingURL",
      platform: platform,
      stockItemId: stockItemId || null,
      url: location.href,
      title: document.title,
      viewsCount: viewsMatch ? parseInt(viewsMatch[1], 10) : null,
      favoritesCount: favMatch ? parseInt(favMatch[1], 10) : null
    });
  }

  function createUI() {
    const fab = document.createElement("button");
    fab.id = "kards-fab";
    fab.textContent = "K";
    fab.setAttribute("aria-label", "Ouvrir le copilote KARDS");
    Object.assign(fab.style, {
      position: "fixed", right: "14px", bottom: "84px", zIndex: "2147483646",
      width: "48px", height: "48px", borderRadius: "24px", border: "1px solid rgba(255,255,255,0.22)",
      background: "#12151C", color: "#F5F7FA", fontWeight: "800", fontSize: "18px",
      boxShadow: "0 8px 24px rgba(0,0,0,0.45)", cursor: "pointer"
    });

    const drawer = document.createElement("div");
    drawer.id = "kards-drawer";
    Object.assign(drawer.style, {
      position: "fixed", left: "10px", right: "10px", bottom: "14px", zIndex: "2147483647",
      maxHeight: "55vh", overflowY: "auto", display: "none", padding: "14px",
      borderRadius: "16px", background: "#11141B", color: "#F5F7FA",
      border: "1px solid rgba(255,255,255,0.14)", fontFamily: "-apple-system, sans-serif", fontSize: "13px",
      boxShadow: "0 16px 40px rgba(0,0,0,0.6)"
    });

    function renderDrawer() {
      const data = getPayload();
      const items = (data.publishQueue || []).filter(i => i.platform === platform).slice(0, 12);
      const replies = (data.quickReplies || []).slice(0, 8);
      drawer.innerHTML = "";

      const header = document.createElement("div");
      header.style.cssText = "display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;";
      header.innerHTML = `<strong>KARDS · ${platform === "vinted" ? "Vinted" : "Cardmarket"}</strong><span style="opacity:.7">${data.todayActions || 0}/${data.dailyCap || 15} ajd</span>`;
      const closeBtn = document.createElement("button");
      closeBtn.textContent = "Fermer";
      closeBtn.style.cssText = "background:#222836;color:#fff;border:none;border-radius:8px;padding:4px 10px;";
      closeBtn.onclick = () => { drawer.style.display = "none"; };
      header.appendChild(closeBtn);
      drawer.appendChild(header);

      const listTitle = document.createElement("div");
      listTitle.textContent = "Pré-remplir une annonce (1-tap)";
      listTitle.style.cssText = "font-weight:600;margin:6px 0;opacity:.85;";
      drawer.appendChild(listTitle);

      items.forEach(item => {
        const row = document.createElement("div");
        row.style.cssText = "display:flex;justify-content:space-between;align-items:center;gap:8px;padding:8px;margin-bottom:6px;background:#1A1F2B;border-radius:10px;";
        const meta = document.createElement("div");
        meta.innerHTML = `<div style="font-weight:600">${item.name}</div><div style="opacity:.7;font-size:11px">${item.priceEUR.toFixed(2)} € · Plancher ${item.floorEUR.toFixed(2)} € · ${item.sku}</div>`;
        const actions = document.createElement("div");
        actions.style.cssText = "display:flex;gap:6px;";
        const fillBtn = document.createElement("button");
        fillBtn.textContent = "Remplir";
        fillBtn.style.cssText = "background:#2E7CF6;color:#fff;border:none;border-radius:8px;padding:6px 9px;font-weight:600;";
        fillBtn.onclick = () => {
          const n = fillListing(item);
          fillBtn.textContent = n > 0 ? `OK (${n})` : "Copié";
          if (n === 0 && navigator.clipboard) navigator.clipboard.writeText(item.title + "\n\n" + item.description);
        };
        const linkBtn = document.createElement("button");
        linkBtn.textContent = "Lier";
        linkBtn.style.cssText = "background:#263042;color:#fff;border:none;border-radius:8px;padding:6px 8px;";
        linkBtn.onclick = () => { captureCurrentPage(item.id); linkBtn.textContent = "Lié !"; };
        actions.appendChild(fillBtn);
        actions.appendChild(linkBtn);
        row.appendChild(meta);
        row.appendChild(actions);
        drawer.appendChild(row);
      });

      if (replies.length) {
        const rTitle = document.createElement("div");
        rTitle.textContent = "Réponses rapides";
        rTitle.style.cssText = "font-weight:600;margin:10px 0 6px;opacity:.85;";
        drawer.appendChild(rTitle);
        replies.forEach(r => {
          const b = document.createElement("button");
          b.textContent = r.title;
          b.style.cssText = "margin:0 6px 6px 0;background:#232A38;color:#fff;border:none;border-radius:8px;padding:6px 10px;";
          b.onclick = () => { insertReply(r.body); b.textContent = "Inséré ✓"; };
          drawer.appendChild(b);
        });
      }
    }

    fab.onclick = () => {
      if (drawer.style.display === "none") {
        renderDrawer();
        drawer.style.display = "block";
      } else {
        drawer.style.display = "none";
      }
    };

    document.body.appendChild(fab);
    document.body.appendChild(drawer);
  }

  window.__kardsRefreshOverlay = function (jsonData) {
    window.__kardsBridgeData = jsonData;
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", createUI);
  } else {
    createUI();
  }
})();
