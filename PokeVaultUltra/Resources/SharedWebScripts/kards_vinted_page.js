// Only loaded in the app's isolated WKContentWorld. No access to the stock database.
(() => {
  "use strict";
  if (self !== top || !/^https:\/\/(www\.)?vinted\.fr$/.test(location.origin) ||
      location.username || location.password || window.__kardsPage) return;

  const fields = {
    title: 'input[name="title"],input#title,input[data-testid*="title"],input[placeholder*="Titre" i],input[placeholder*="ce que tu vends" i]',
    description: 'textarea[name="description"],textarea#description,textarea[data-testid*="description"],textarea[placeholder*="décris" i],textarea[placeholder*="détails aux membres"]',
    price: 'input[name="price"],input#price,input[data-testid*="price"],input[placeholder*="prix" i],input[placeholder^="0,00"]',
    photos: 'input[type="file"][accept*="image"],input[type="file"][accept*="jpg" i],input[type="file"][accept*="png" i],input[type="file"][name*="photo"]',
    reply: 'textarea[name="message"],textarea[data-testid*="message"],textarea[placeholder*="message" i],[contenteditable="true"][role="textbox"]'
  };
  const field = key => [...document.querySelectorAll(fields[key])].find(el =>
    !el.disabled && !el.readOnly && (key === "photos" || (el.type !== "hidden" && el.getClientRects().length)));
  let context, timer, installed = new Map();
  const formRoot = () => field("title")?.form || field("title")?.closest('main,[role="main"],[data-testid="item-upload-form"]');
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
      const heading = [...main.querySelectorAll('h1,h2,[role="heading"]')].find(el => visible(el) &&
        (!form || /vends ton article|vendre un article|modifier .*article|modifier .*annonce/i.test(el.innerText)));
      const anchor = form ? field("title")?.closest("form") : null;
      const conversation = page === "messages" ? field("reply") : null;
      const target = conversation?.closest("form") || heading || anchor || main;
      mount("main", target, bar => {
        bar.style.cssText += ";padding:8px;border-radius:20px;background:Canvas;color:CanvasText;border:1px solid color-mix(in srgb, CanvasText 20%, Canvas)";
        const badge = document.createElement("strong");
        badge.textContent = "KARDS";
        badge.style.cssText = "font: -apple-system-caption1;font-weight:bold;letter-spacing:1px;padding:4px";
        bar.append(badge);
        if (form && hasItem) {
          add(bar, "all", page === "edit" ? "Champs vides" : context.autoDraft ? "Remplir + brouillon" : "Tout remplir", true);
          add(bar, "options", "Profils");
          if (page === "create" && inSeries && remaining > 1) add(bar, "skip", "Passer");
        }
        if (page === "listing" && hasItem) {
          add(bar, "link", "Lier au stock", true);
          add(bar, "metrics", "Vues et favoris");
        }
        if (page === "listing") add(bar, "copyLink", "Copier le lien");
        if (page === "messages") {
          add(bar, "reply", "Réponses rapides", true);
          add(bar, "offer", "Étudier l’offre");
        }
        if (page === "orders") add(bar, "sales", "Ventes et colis", true);
        if (page === "search" || page === "dressing") add(bar, "compare", page === "search" ? "Comparer les prix" : "Relier au stock", true);
        if (hasItem && ["home","listing","dressing"].includes(page)) add(bar, "searchItem", "Prix similaires");
        if (page === "home") { add(bar, "inbox", "Messages"); add(bar, "orders", "Commandes"); }
        add(bar, "pick", hasItem ? "Changer de fiche" : "Choisir une fiche", !hasItem && form);
        if (page === "home" || page === "dressing") add(bar, "new", "Nouvelle annonce", page === "home");
        if (remaining > 0 || page === "create" || page === "home") add(bar, "series", remaining ? `Série (${remaining})` : "Ma série");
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
        for (const [key, label] of Object.entries(shared)) {
          const input = choice(key)?.input;
          if (input) mount(key, input.closest("fieldset,label") || input, bar => add(bar, key, `K · ${label}`));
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

  const shared = { category: "catégorie", brand: "marque", status: "état", package_size: "colis" };
  function choice(name) {
    const root = formRoot();
    if (!root) return null;
    const names = name === "status" ? ["status","condition"] : [name];
    const keys = names.flatMap(k => [k, k + "_id"]);
    const selects = [...root.querySelectorAll("select")].filter(el => visible(el) && (keys.includes(el.name) || keys.includes(el.id)));
    const radios = [...root.querySelectorAll('input[type="radio"]')].filter(el => keys.includes(el.name) && visible(el));
    if (selects.length === 1 && !radios.length) {
      const input = selects[0];
      const options = [...input.options].filter(o => o.value && !o.disabled && !o.closest("optgroup[disabled]"));
      return {input, label: input.value ? input.selectedOptions[0]?.text.trim() : "", apply(expected) {
        const matches = options.filter(o => normalized(o.text) === normalized(expected));
        return !input.disabled && matches.length === 1 && setValue(input, matches[0].value);
      }};
    }
    if (!selects.length && !radios.length) {
      const custom = [...root.querySelectorAll('[role="combobox"],input[readonly]')].filter(el =>
        visible(el) && (keys.includes(el.name) || keys.includes(el.id)));
      if (custom.length !== 1) return null;
      const input = custom[0];
      const label = (input.ariaValueText || (input.readOnly && input.value) || "").trim();
      return {input, label, apply: () => false};
    }
    if (selects.length || !radios.length || new Set(radios.map(r => r.name)).size !== 1) return null;
    const label = el => (el?.labels?.[0]?.innerText || el?.ariaLabel || "").trim();
    return {input: radios[0], label: label(radios.find(r => r.checked)), apply(expected) {
      const matches = radios.filter(r => !r.disabled && normalized(label(r)) === normalized(expected));
      if (matches.length !== 1) return false;
      const radio = matches[0];
      Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "checked").set.call(radio, true);
      radio.dispatchEvent(new Event("input", {bubbles:true}));
      radio.dispatchEvent(new Event("change", {bubbles:true}));
      return radio.checked;
    }};
  }
  const sharedMatches = data => Object.keys(shared).every(key => {
    const control = choice(key);
    return data[key]?.trim() ? normalized(control?.label || "") === normalized(data[key]) :
      !control || !!control.label || key === "brand";
  });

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
    if (action === "all" || Object.hasOwn(shared, action)) {
      for (const [name, label] of Object.entries(shared)) {
        if (action !== "all" && action !== name) continue;
        const expected = data[name]?.trim();
        if (!expected && action === name) return `Choisis ${label} sur Vinted ou renseigne le profil KARDS.`;
        if (!expected) continue;
        const control = choice(name);
        if (control?.label) { kept.push(label); continue; }
        if (control?.apply(expected)) done.push(label);
        else missing.push(`${label} : ${expected}`);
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
      if (!visible(a) || a.origin !== location.origin || a.username || a.password) continue;
      const id = a.pathname.match(orders ? /^\/(?:transactions?|orders?)\/([1-9]\d*)\/?$/ : /^\/items\/([1-9]\d*)(?:-[^/]+)?\/?$/)?.[1];
      if (!id || result.has(id)) continue;
      const card = a.closest('article,li,[data-testid="grid-item"],[data-testid="order-item"]') || a;
      const text = (card.innerText || a.title || "").trim();
      const priceText = card.querySelector('[data-testid$="--price-text"],[data-testid="item-price"]')?.innerText || text;
      const price = priceText.match(/(\d+(?:[ \u00a0\u202f]\d{3})*(?:[.,]\d{1,2})?)\s*€/);
      const title = (card.querySelector('h2,h3,[data-testid$="--title"]')?.innerText ||
        text.split("\n")[0] || a.title).slice(0, 120);
      if (title && price && Number(id) > 0) result.set(id, {id, title, price: Number(price[1].replace(/\s/g, "").replace(",", "."))});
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
  const previewSelector = '[data-testid*="photo"] img[src],img[data-testid*="photo"][src],[data-testid*="upload"] img[src]';
  function blankForm() {
    if (context.page !== "create" || !context.autoDraft || attemptedDraft || savedNotice()) return "occupied";
    const root = formRoot();
    if (!root || !root.contains(field("photos"))) return "waiting";
    for (const key of ["title","description","price"]) {
      const input = field(key);
      if (!input || !root.contains(input) || !visible(input)) return "waiting";
      if (input.value.trim() || [...document.querySelectorAll(fields[key])].filter(visible).length !== 1) return "occupied";
    }
    if (field("photos").files?.length || root.querySelector(previewSelector)) return "occupied";
    return "ready";
  }

  async function saveDraft(revision, data) {
    if (!context.autoDraft || context.page !== "create" || attemptedDraft) return "unavailable";
    const title = field("title");
    const root = formRoot();
    if (!root || !data.title?.trim() || !data.description?.trim() || !data.price) return "incomplete";
    const current = () => active() && context.revision === revision && title === field("title") &&
      title.value.trim() === data.title.trim() && root.contains(field("description")) && root.contains(field("price")) &&
      field("description").value.trim() && Number(field("price").value.replace(",", ".").replace(/[€\s]/g, "")) > 0 &&
      (data.series !== "1" || (field("description").value.trim() === data.description.trim() &&
        Number(field("price").value.replace(",", ".").replace(/[€\s]/g, "")) === Number(data.price)));
    for (let i = 0; i < 32; i++) {
      await delay(250);
      if (!current() || attemptedDraft || savedNotice()) return "incomplete";
      const buttons = [...root.querySelectorAll('button')].filter(el =>
        (el.type === "button" || (!el.form && !el.hasAttribute("type") && !el.hasAttribute("form"))) &&
        visible(el) && draftLabel.test(normalized(el.innerText)) && !el.closest("[data-kards-tools],a") &&
        (!el.form || el.form === title.form) && !el.hasAttribute("formaction") &&
        (!el.ariaLabel || draftLabel.test(normalized(el.ariaLabel))) &&
        !/publish|submit|publier|mettre en ligne/i.test([el.name, el.id, el.title, el.dataset.testid].join(" ")));
      if (buttons.length !== 1) return "unavailable";
      const button = buttons[0];
      if (button.matches(':disabled,[aria-disabled="true"]') ||
          root.querySelector('[aria-busy="true"],[role="progressbar"],[data-testid*="uploading"]')) continue;
      if (!sharedMatches(data) || root.querySelector('[aria-invalid="true"],:required:invalid')) return "incomplete";
      if (Number(data.photos) > 0) {
        const previews = root.querySelectorAll(previewSelector);
        if ([...previews].filter(img => visible(img) && img.complete && img.naturalWidth).length !== Number(data.photos)) continue;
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
      if (page === "messages" && action === "offer") {
        const elements = [...document.querySelectorAll('[data-testid*="offer-price"],[data-testid*="offer-amount"]')].filter(visible);
        if (elements.length !== 1) return "";
        const match = elements[0].innerText.trim().match(/^(\d{1,7}(?:[.,]\d{1,2})?)\s*€$/);
        return match ? match[1].replace(".", ",") : "";
      }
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
      if (!["create","edit"].includes(page)) return null;
      if (action === "readDefaults") {
        const values = {};
        for (const name of Object.keys(shared)) {
          const value = choice(name)?.label;
          if (value && value.length <= 100) values[name] = value;
        }
        return JSON.stringify(values);
      }
      if (!context.hasItem) return null;
      if (action === "blank") return blankForm();
      if (action === "all" && data.series === "1" && blankForm() !== "ready") return null;
      if (action === "draft") return saveDraft(revision, data);
      if (action === "photoCheck") {
        const title = field("title")?.value.trim();
        return !!title && title === data.title.trim() && !document.querySelector(previewSelector);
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
