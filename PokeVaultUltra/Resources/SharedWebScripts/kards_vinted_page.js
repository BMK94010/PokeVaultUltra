// Only loaded in the app's isolated WKContentWorld. No access to the stock database.
(() => {
  "use strict";
  if (self !== top || !/^https:\/\/(www\.)?vinted\.fr$/.test(location.origin) ||
      location.username || location.password || window.__kardsPage) return;

  const fields = {
    title: 'input[name="title"],input#title,input[data-testid*="title"],input[placeholder*="Titre" i],input[placeholder*="ce que tu vends" i]',
    description: 'textarea[name="description"],textarea#description,textarea[data-testid*="description"],textarea[placeholder*="décris" i],textarea[placeholder*="détails aux membres"]',
    photos: 'input[type="file"][accept*="image"],input[type="file"][accept*="jpg" i],input[type="file"][accept*="png" i],input[type="file"][name*="photo"]',
    reply: 'textarea[name="message"],textarea[data-testid*="message"],textarea[placeholder*="message" i],[contenteditable="true"][role="textbox"]'
  };
  const price = window.__kardsPrice;
  const priceInput = () => price.find(formRoot() || document);
  const field = key => key === "price" ? priceInput() : [...document.querySelectorAll(fields[key])].find(el =>
    !el.disabled && !el.readOnly && (key === "photos" || (el.type !== "hidden" && el.getClientRects().length)));
  let context, timer, installed;
  const formRoot = () => field("title")?.form || field("title")?.closest('main,[role="main"],[data-testid="item-upload-form"]');
  const active = () => context && context.path === location.pathname && context.page !== "other";
  function render() {
    if (!active() || !document.body) {
      installed?.bar.remove();
      installed = null;
      return;
    }
    const {page, hasItem, count, revision} = context;
    const form = page === "create" || page === "edit";
    const main = document.querySelector('main,[role="main"]') || document.body;
    const heading = [...main.querySelectorAll('h1,h2,[role="heading"]')].find(el => visible(el) &&
      !el.closest('a,button,label,[role="button"]') &&
      (!form || /vends ton article|vendre un article|modifier .*article|modifier .*annonce/i.test(el.innerText)));
    const conversation = page === "messages" ? field("reply")?.closest("form") : null;
    const target = conversation || heading || (form && field("title")?.form) || main;
    const details = [];
    if (form && hasItem) {
      for (const [key, label] of Object.entries({title:"Titre", description:"Description", price:"Prix", photos:`Photos (${count})`})) {
        if (field(key) && (key !== "photos" || count)) details.push([key, label]);
      }
      for (const [key, label] of Object.entries(shared)) {
        if (choice(key)) details.push([key, label[0].toUpperCase() + label.slice(1)]);
      }
    }
    const signature = JSON.stringify(details);
    if (installed?.bar.isConnected && installed.target === target && installed.signature === signature) return;
    installed?.bar.remove();
    const bar = window.__kardsTools.create(context, details, action => {
      if (!active() || context.revision !== revision || installed?.bar !== bar) return;
      window.webkit.messageHandlers.kardsPage.postMessage({action, path: context.path, revision});
    });
    window.__kardsTools.tint(bar, context.theme);
    if (target === main) main.prepend(bar);
    else target.before(bar);
    installed = {bar, target, signature};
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

  async function fill(action, data, revision) {
    const labels = {title: "titre", description: "description"};
    const missing = [], kept = [], done = [];
    for (const [key, label] of Object.entries(labels)) {
      if (action !== "all" && action !== key) continue;
      const input = field(key);
      if (!input || !data[key]) { missing.push(label); continue; }
      if (action === "all" && input.value.trim()) { kept.push(label); continue; }
      (setValue(input, data[key]) ? done : missing).push(label);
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
    if (action === "all" || action === "price") {
      const input = priceInput();
      const current = () => active() && context.revision === revision;
      if (!input || !data.price) missing.push("prix");
      else if (action === "all" && !price.empty(input)) kept.push("prix");
      else if (await price.fill(priceInput, data.price, current)) {
        context.filledPrice = data.price;
        done.push("prix");
      } else missing.push("prix");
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
  function savedLabel(text) {
    const label = normalized(text).replace(/\s+(?:fermer|voir (?:mes |le )?brouillons?)$/, "")
      .replace(/(?: avec succès)?\s*[.!]?$/, "");
    return label === "draft saved" ||
      /^(?:ton |votre |le )?brouillon (?:a (?:bien )?été |est )?(?:bien )?(?:enregistré|sauvegardé|créé)$/.test(label) ||
      /^(?:(?:ton |votre |l['’])?(?:article|annonce) (?:a (?:bien )?été |est )?)?(?:bien )?(?:enregistrée?|sauvegardée?) (?:(?:en|comme|en tant que) brouillon|dans (?:tes|vos|les) brouillons)$/.test(label);
  }
  const savedNotice = () => [...document.querySelectorAll('[role="status"],[role="alert"],[aria-live],[data-testid*="toast"],[data-testid*="notification"],[data-testid*="snackbar"],[role="dialog"] h2')]
    .some(el => visible(el) && el.checkVisibility?.({opacityProperty:true}) !== false &&
      !el.closest("[data-kards-tools]") && savedLabel(el.innerText));
  const privateButton = el => visible(el) && draftLabel.test(normalized(el.innerText)) &&
    !el.closest("[data-kards-tools],a") && !el.hasAttribute("formaction") &&
    (!el.ariaLabel || draftLabel.test(normalized(el.ariaLabel))) &&
    !/publish|submit|publier|mettre en ligne/i.test([el.name, el.id, el.title, el.dataset.testid].join(" "));
  function trackManualDraft(button) {
    if (!active() || context.page !== "create" || !context.hasItem || attemptedDraft ||
        !button || !privateButton(button) || savedNotice()) return;
    const title = field("title");
    if (!title || (button.form && button.form !== title.form)) return;
    window.webkit.messageHandlers.kardsPage.postMessage({
      action:"manualDraft", revision:context.revision, title:title.value.trim().slice(0, 200)
    });
  }
  document.addEventListener("click", event => {
    if (event.isTrusted) trackManualDraft(event.target.closest?.('button,[role="button"]'));
  }, true);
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
      if (key === "price" ? !price.empty(input) :
        input.value.trim() || [...document.querySelectorAll(fields[key])].filter(visible).length !== 1) return "occupied";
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
      field("description").value.trim() &&
      (data.series !== "1" || field("description").value.trim() === data.description.trim());
    let restored = false;
    for (let i = 0; i < 32; i++) {
      await delay(250);
      if (!current() || attemptedDraft || savedNotice()) return "incomplete";
      const amount = priceInput();
      if (!price.matches(amount, data.price)) {
        if (restored || !amount || !price.empty(amount) || !context.filledPrice ||
            !await price.fill(priceInput, data.price, current)) return "incomplete";
        restored = true;
        continue;
      }
      const buttons = [...root.querySelectorAll('button')].filter(el =>
        (el.type === "button" || (!el.form && !el.hasAttribute("type") && !el.hasAttribute("form"))) &&
        privateButton(el) && (!el.form || el.form === title.form));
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
      window.webkit.messageHandlers.kardsPage.postMessage({action:"autoDraft", revision});
      button.click();
      return "clicked";
    }
    return "notReady";
  }

  window.__kardsPage = {
    savedNotice,
    trackManualDraft,
    tint(theme) {
      if (!active()) return;
      context.theme = theme;
      if (installed) window.__kardsTools.tint(installed.bar, theme);
    },
    update(next) {
      if (next.path !== location.pathname) return;
      context = next;
      installed?.bar.remove();
      installed = null;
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
      return fill(action, data, revision);
    }
  };
  new MutationObserver(() => {
    if (!timer) timer = setTimeout(() => { timer = null; render(); }, 120);
  }).observe(document.documentElement, {subtree:true, childList:true});
  window.webkit.messageHandlers.kardsPage.postMessage({action:"ready"});
})();
