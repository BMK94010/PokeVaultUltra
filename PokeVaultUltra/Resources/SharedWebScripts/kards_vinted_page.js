// Only loaded in the app's isolated WKContentWorld. No access to the stock database.
(() => {
  "use strict";
  if (self !== top || !/^https:\/\/(www\.)?vinted\.fr$/.test(location.origin) ||
      location.username || location.password || window.__kardsPage) return;

  const fields = {
    title: 'input[name="title"],input#title,input[data-testid*="title"],input[placeholder*="Titre" i]',
    description: 'textarea[name="description"],textarea#description,textarea[data-testid*="description"],textarea[placeholder*="décris" i]',
    price: 'input[name="price"],input#price,input[data-testid*="price"],input[placeholder*="prix" i]',
    photos: 'input[type="file"][accept*="image"],input[type="file"][name*="photo"]',
    reply: 'textarea[name="message"],textarea[data-testid*="message"],textarea[placeholder*="message" i],[contenteditable="true"][role="textbox"]'
  };
  const field = key => [...document.querySelectorAll(fields[key])].find(el =>
    !el.disabled && !el.readOnly && (key === "photos" || (el.type !== "hidden" && el.getClientRects().length)));
  let context, timer, installed = new Map();
  const active = () => context && context.path === location.pathname && context.page !== "other";
  const panel = () => {
    const bar = document.createElement("div");
    bar.setAttribute("role", "group");
    bar.setAttribute("aria-label", "Outils KARDS");
    bar.style.cssText = "display:flex;gap:6px;flex-wrap:wrap;align-items:center;margin:8px 0;max-width:100%;font: -apple-system-body;font-family:system-ui,sans-serif;color-scheme:light dark;box-sizing:border-box";
    return bar;
  };
  function add(bar, action, label, primary = false) {
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = label;
    button.setAttribute("aria-label", `KARDS · ${label.replace(/^K · /, "Remplir : ")}`);
    button.style.cssText = `appearance:none;min-height:44px;min-width:44px;max-width:100%;padding:6px 12px;
      font:inherit;font-weight:600;line-height:1.2;white-space:normal;overflow-wrap:anywhere;cursor:pointer;
      border-radius:16px;border:1px solid color-mix(in srgb, CanvasText 20%, Canvas);background:${primary ? "CanvasText" : "color-mix(in srgb, CanvasText 6%, Canvas)"};
      color:${primary ? "Canvas" : "CanvasText"}`;
    if (primary) {
      button.style.background = context.accent;
      button.style.color = context.onAccent;
    }
    button.addEventListener("click", event => {
      event.preventDefault();
      event.stopPropagation();
      if (!event.isTrusted || !active() || !bar.isConnected) return;
      window.webkit.messageHandlers.kardsPage.postMessage({ action, path: context.path, revision: context.revision });
    });
    bar.append(button);
  }

  function render() {
    const desired = new Map();
    const mount = (key, anchor, build, inside = false) => {
      if (!anchor || !anchor.isConnected) return;
      const old = installed.get(key);
      if (old && old.anchor === anchor && old.bar.isConnected) {
        desired.set(key, old);
        return;
      }
      const bar = panel();
      bar.dataset.kardsTools = key;
      build(bar);
      if (inside) anchor.prepend(bar);
      else anchor.before(bar);
      desired.set(key, {bar, anchor});
    };
    if (active() && document.body) {
      const {page, hasItem, count, remaining, inSeries} = context;
      const form = page === "create" || page === "edit";
      const main = document.querySelector('main,[role="main"]') || document.body;
      const anchor = form ? field("title")?.closest("form") : null;
      const conversation = page === "messages" ? field("reply") : null;
      const target = conversation?.closest("form") || anchor || main;
      mount("main", target, bar => {
        bar.style.cssText += ";padding:8px;border-radius:20px;background:Canvas;color:CanvasText;border:1px solid color-mix(in srgb, CanvasText 20%, Canvas)";
        const badge = document.createElement("strong");
        badge.textContent = "KARDS";
        badge.style.cssText = "font: -apple-system-caption1;font-weight:bold;letter-spacing:1px;padding:4px";
        bar.append(badge);
        if (form && hasItem) {
          add(bar, "all", page === "edit" ? "Champs vides" : context.autoDraft ? "Remplir + brouillon" : "Tout remplir", true);
          add(bar, "options", "Réglages");
          if (page === "create" && inSeries && remaining > 1) add(bar, "skip", "Passer");
        }
        if (page === "listing" && hasItem) {
          add(bar, "link", "Lier au stock", true);
          add(bar, "metrics", "Vues et favoris");
        }
        if (page === "messages") add(bar, "reply", "Réponses rapides", true);
        if (page === "orders") add(bar, "sales", "Vérifier les ventes", true);
        if (page === "search" || page === "dressing") add(bar, "compare", "Comparer au stock", true);
        if (form || page === "listing" || page === "home" || page === "search" || page === "dressing") {
          add(bar, "pick", hasItem ? "Changer de fiche" : "Choisir une fiche", !hasItem && form);
        }
        if (page === "home" || page === "dressing") add(bar, "new", "Nouvelle annonce", page === "home");
        if (remaining > 0 && !inSeries && (!form || !hasItem)) add(bar, "resume", `Reprendre (${remaining})`);
      }, target === main);

      if (form && hasItem) {
        const labels = {title: "Titre", description: "Description", price: "Prix", photos: `Photos (${count})`};
        for (const [key, label] of Object.entries(labels)) {
          const input = field(key);
          if (!input || (key === "photos" && !count)) continue;
          const group = input.closest('fieldset,[data-testid$="-field"],[data-testid$="-input-wrapper"]');
          const parent = input.closest("label,button") || input.parentElement;
          const before = group || (parent && !["FORM", "MAIN", "BODY"].includes(parent.tagName) && parent.getClientRects().length ? parent : input);
          mount(key, before, bar => add(bar, key, `K · ${label}`));
        }
      }
    }
    for (const [key, old] of installed) if (desired.get(key) !== old) old.bar.remove();
    installed = desired;
  }

  function setValue(el, value) {
    if (el.isContentEditable) el.textContent = value;
    else {
      const proto = el.tagName === "SELECT" ? HTMLSelectElement.prototype :
        el.tagName === "TEXTAREA" ? HTMLTextAreaElement.prototype : HTMLInputElement.prototype;
      Object.getOwnPropertyDescriptor(proto, "value").set.call(el, value);
    }
    el.dispatchEvent(new Event("input", { bubbles: true }));
    el.dispatchEvent(new Event("change", { bubbles: true }));
    return (el.isContentEditable ? el.textContent : el.value) === value;
  }

  function fill(action, data) {
    const labels = {title: "titre", description: "description", price: "prix"};
    const missing = [], kept = [], done = [];
    for (const [key, label] of Object.entries(labels)) {
      if (action !== "all" && action !== key) continue;
      const input = field(key);
      if (!input || !data[key]) { missing.push(label); continue; }
      if (action === "all" && input.value.trim()) { kept.push(label); continue; }
      const value = key === "price" && input.type === "number" ? data[key].replace(",", ".") : data[key];
      (setValue(input, value) ? done : missing).push(label);
    }
    if (action === "all") {
      for (const [name, label] of [["category","catégorie"],["brand","marque"],["package_size","colis"]]) {
        const expected = data[name]?.trim();
        if (!expected) continue;
        const select = document.querySelector(`select[name="${name}"],select#${name},select[name="${name}_id"]`);
        if (select?.value) { kept.push(label); continue; }
        const match = select && [...select.options].find(o => !o.disabled && o.text.trim().toLowerCase() === expected.toLowerCase());
        (match && !select.disabled && setValue(select, match.value) ? done : missing).push(match ? label : `${label} : ${expected}`);
      }
    }
    return [done.length && `Rempli : ${done.join(", ")}.`, kept.length && `Conservé : ${kept.join(", ")}.`,
      missing.length && `À vérifier : ${missing.join(", ")}.`].filter(Boolean).join(" ");
  }

  function readRows(orders) {
    const result = new Map();
    const selector = orders ? 'a[href*="/transaction/"],a[href*="/orders/"],a[href*="/order/"],a[href*="/transactions/"]' : 'a[href*="/items/"]';
    for (const a of document.querySelectorAll(selector)) {
      if (result.size >= 100) break;
      if (!a.getClientRects().length || a.origin !== location.origin) continue;
      const id = a.pathname.match(orders ? /^\/(?:transactions?|orders?)\/(\d+)\/?$/ : /^\/items\/(\d+)(?:-|\/?$)/)?.[1];
      if (!id || result.has(id)) continue;
      const card = a.closest('article,li,[data-testid="grid-item"],[data-testid="order-item"]') || a;
      const text = (card.innerText || a.title || "").trim();
      const price = text.match(/(\d+(?:[ \u00a0\u202f]\d{3})*(?:[.,]\d{1,2})?)\s*€/);
      const title = (card.querySelector('h2,h3,[data-testid$="--title"]')?.innerText ||
        text.split("\n")[0] || a.title).slice(0, 120);
      if (title && price) result.set(id, {id, title, price: Number(price[1].replace(/\s/g, "").replace(",", "."))});
    }
    return [...result.values()];
  }

  const visible = el => el.getClientRects().length > 0 && getComputedStyle(el).visibility === "visible" &&
    !el.closest('[hidden],[inert],[aria-hidden="true"]');
  const normalized = text => text.trim().replace(/\s+/g, " ").toLowerCase();
  const draftLabel = /^(?:enregistrer|sauvegarder)(?: (?:comme|en)(?: tant que)?| le| dans (?:mes|les)) brouillons?$|^save (?:as )?draft$/;
  const savedLabel = /^(?:(?:ton |votre |le )?brouillon (?:a (?:bien )?été )?(?:enregistré|sauvegardé)|(?:annonce )?(?:enregistrée?|sauvegardée?) (?:en|comme) brouillon|draft saved)\s*[.!]?$/;
  const savedNotice = () => [...document.querySelectorAll('[role="status"],[role="alert"],[aria-live],[data-testid*="toast"],[data-testid*="notification"]')]
    .some(el => visible(el) && savedLabel.test(normalized(el.innerText)));
  const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
  let attemptedDraft = false;

  async function saveDraft(revision, data) {
    if (!context.autoDraft || context.page !== "create" || attemptedDraft) return "unavailable";
    const title = field("title");
    const root = title?.form || title?.closest('main,[role="main"]');
    if (!root || !data.title?.trim() || !data.description?.trim() || !data.price) return "incomplete";
    const current = () => active() && context.revision === revision && title === field("title") &&
      title.value.trim() === data.title.trim() && root.contains(field("description")) && root.contains(field("price")) &&
      field("description").value.trim() && Number(field("price").value.replace(",", ".").replace(/[€\s]/g, "")) > 0;
    for (let i = 0; i < 32; i++) {
      await delay(250);
      if (!current() || attemptedDraft || savedNotice()) return "incomplete";
      const buttons = [...root.querySelectorAll('button[type="button"]')].filter(el =>
        visible(el) && draftLabel.test(normalized(el.innerText)) && !el.closest("[data-kards-tools],a") &&
        (!el.form || el.form === title.form) && !el.hasAttribute("formaction") &&
        (!el.ariaLabel || draftLabel.test(normalized(el.ariaLabel))) &&
        !/publish|submit|publier/i.test([el.name, el.id, el.title, el.dataset.testid].join(" ")));
      if (buttons.length !== 1) return "unavailable";
      const button = buttons[0];
      if (button.matches(':disabled,[aria-disabled="true"]') ||
          root.querySelector('[aria-busy="true"],[role="progressbar"],[data-testid*="uploading"]')) continue;
      if (root.querySelector('[aria-invalid="true"]')) return "incomplete";
      if (Number(data.photos) > 0) {
        const previews = root.querySelectorAll('[data-testid*="photo"] img[src],img[data-testid*="photo"][src],[data-testid*="upload"] img[src]');
        if ([...previews].filter(img => visible(img) && img.complete && img.naturalWidth).length < Number(data.photos)) continue;
      }
      attemptedDraft = true;
      button.click();
      for (let j = 0; j < 40; j++) {
        if (!active() || context.revision !== revision) break;
        if (savedNotice()) return "saved";
        await delay(150);
      }
      return "unconfirmed";
    }
    return "notReady";
  }

  window.__kardsPage = {
    update(next) {
      if (next.path !== location.pathname) return;
      context = next;
      for (const old of installed.values()) old.bar.remove();
      installed.clear();
      render();
    },
    run(revision, action, data) {
      if (!active() || revision !== context.revision) return null;
      const page = context.page;
      if (page === "messages" && action === "reply") {
        const input = field("reply");
        if (!input || (input.value || input.textContent || "").trim()) return false;
        return setValue(input, data.text);
      }
      if (action === "sales" && page === "orders") return JSON.stringify(readRows(true));
      if (action === "compare" && ["dressing","search"].includes(page)) return JSON.stringify(readRows(false));
      if (action === "metrics" && page === "listing") {
        const text = (document.querySelector("main") || document.body).innerText;
        const count = match => match ? Number(match[1].replace(/\s/g, "")) : null;
        return JSON.stringify({
          views: count(text.match(/(\d+(?:[ \u00a0\u202f]\d{3})*)\s*vues?\b/i)),
          favorites: count(text.match(/(\d+(?:[ \u00a0\u202f]\d{3})*)\s*favoris?\b/i))
        });
      }
      if (!["create","edit"].includes(page) || !context.hasItem) return null;
      if (action === "draft") return saveDraft(revision, data);
      if (action === "photoCheck") {
        const title = field("title")?.value.trim();
        return !!title && title === data.title.trim() && !document.querySelector('[data-testid*="photo"] img[src]');
      }
      if (action === "photoInput") {
        const input = field("photos");
        if (!input || input.files?.length || input === context.lastUpload) return null;
        context.lastUpload = input;
        return input;
      }
      return fill(action, data);
    }
  };
  new MutationObserver(() => {
    if (!timer) timer = setTimeout(() => { timer = null; render(); }, 120);
  }).observe(document.documentElement, {subtree:true, childList:true});
  window.webkit.messageHandlers.kardsPage.postMessage({action:"ready"});
})();
