// Runs only in the app's isolated WebKit world.
(() => {
  "use strict";
  if (self !== top || !/^https:\/\/(www\.)?vinted\.fr$/.test(location.origin) ||
      location.username || location.password || window.__kardsTools) return;

  const paths = {
    spark: "M10 5Q11 12 18 13Q11 14 10 21Q9 14 2 13Q9 12 10 5ZM18 2V8M15 5H21",
    cards: "M3 15L2 6Q2 4 4 4L13 3M9 7L18 6Q20 6 20 8L21 18Q21 20 19 20L10 21Q8 21 8 19L7 9Q7 7 9 7Z",
    sliders: "M3 7H7M12 7H21M3 17H12M17 17H21M7 7a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0M12 17a2.5 2.5 0 1 0 5 0a2.5 2.5 0 1 0-5 0",
    compare: "M4 19V11M12 19V4M20 19V8",
    link: "M9 15L15 9M7 11L4 14A4.25 4.25 0 0 0 10 20L13 17M11 7L14 4A4.25 4.25 0 0 1 20 10L17 13",
    reply: "M3 11L10 4V9Q20 9 21 20Q17 14 10 14V18Z",
    sales: "M3 7L12 3L21 7V17L12 21L3 17ZM3 7L12 11L21 7M12 11V21M7 5L16 9",
    new: "M5 12H19M12 5V19",
    more: "M5 12h.1M12 12h.1M19 12h.1",
    close: "M6 6L18 18M6 18L18 6"
  };
  function icon(name) {
    const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    svg.setAttribute("viewBox", "0 0 24 24");
    svg.setAttribute("aria-hidden", "true");
    svg.style.cssText = "flex:none;width:1.3em;height:1.3em;pointer-events:none";
    const path = document.createElementNS(svg.namespaceURI, "path");
    path.setAttribute("d", paths[name]);
    path.style.cssText = `fill:none;stroke:currentColor;stroke-width:${name === "more" ? 3.5 : 1.8};stroke-linecap:round;stroke-linejoin:round`;
    svg.append(path);
    return svg;
  }

  function create(context, details, dispatch) {
    const {page, hasItem, remaining, inSeries} = context;
    const form = page === "create" || page === "edit";
    const bar = document.createElement("section");
    bar.dataset.kardsTools = "main";
    bar.setAttribute("role", "group");
    bar.setAttribute("aria-label", "Outils KARDS");
    bar.style.cssText = `display:block;box-sizing:border-box;width:100%;max-width:100%;min-width:0;
      margin:8px 0 12px;padding:0;font:-apple-system-subheadline;color:var(--k-ink);text-align:start`;
    const row = document.createElement("div");
    row.style.cssText = `box-sizing:border-box;display:flex;align-items:center;gap:4px;padding:3px;margin:0;
      border:1px solid var(--k-line);border-radius:20px;background:linear-gradient(110deg,var(--k-tint),var(--k-base) 85%)`;
    const drawer = document.createElement("div");
    drawer.style.cssText = `display:none;flex-wrap:wrap;gap:4px;margin:4px 0 0;padding:6px;
      border-radius:18px;background:var(--k-base);border:1px solid var(--k-line)`;
    bar.append(row, drawer);

    function button(parent, label, glyph, spoken = label) {
      const el = document.createElement("button");
      el.type = "button";
      el.setAttribute("aria-label", `KARDS · ${spoken}`);
      el.style.cssText = `appearance:none;display:flex;align-items:center;justify-content:center;gap:7px;
        box-sizing:border-box;min-width:44px;min-height:44px;max-width:100%;height:auto;padding:6px 9px;margin:0;
        border:none;border-radius:16px;box-shadow:none;background:transparent;color:inherit;cursor:pointer;
        font:inherit;font-weight:500;line-height:1.25;text-align:center;text-transform:none;white-space:normal;overflow-wrap:anywhere`;
      if (glyph) el.append(icon(glyph));
      if (label) el.append(label);
      el.addEventListener("pointerdown", () => { el.style.boxShadow = "inset 0 0 0 2px var(--k-line)"; });
      for (const event of ["pointerup", "pointerleave", "pointercancel"]) {
        el.addEventListener(event, () => { el.style.boxShadow = "none"; });
      }
      parent.append(el);
      return el;
    }

    function action(parent, key, label, glyph, spoken) {
      const el = button(parent, label, glyph, spoken);
      el.addEventListener("click", event => {
        event.preventDefault();
        event.stopPropagation();
        if (!event.isTrusted || !bar.isConnected) return;
        if (parent === drawer) {
          expand(false);
          toggle.focus({preventScroll:true});
        }
        dispatch(key);
      });
      return el;
    }

    const primary = {
      home: ["new", "Nouvelle annonce", "new"],
      messages: ["reply", "Réponses rapides", "reply"],
      orders: ["sales", "Ventes et colis", "sales"],
      dressing: ["compare", "Relier au stock", "link"],
      search: ["compare", "Comparer les prix", "compare"],
      listing: hasItem ? ["link", "Lier au stock", "link"] : ["copyLink", "Copier le lien", "link"]
    };
    const fill = page === "edit" ? "Champs vides" : context.autoDraft ? "Remplir + brouillon" : "Tout remplir";
    const first = form ? (hasItem ? ["all", fill, "spark"] : ["pick", "Choisir une fiche", "cards"]) : primary[page];
    const main = action(row, ...first);
    main.style.cssText += ";flex:1 1 auto;justify-content:flex-start;padding-inline-start:12px;font-weight:600;color:var(--k-accent)";
    const extra = (key, label) => action(drawer, key, label);
    const series = remaining ? `Série (${remaining})` : "Ma série";
    if (form && hasItem) {
      for (const [key, label] of details) {
        const el = action(drawer, key, label, null, `Remplir : ${label}`);
        el.dataset.kardsTools = key;
        el.style.background = "var(--k-tint)";
        el.style.color = "var(--k-accent)";
      }
      extra("options", "Profils");
      if (page === "create" && inSeries && remaining > 1) extra("skip", "Passer");
    }
    if (page === "listing" && hasItem) {
      extra("metrics", "Vues et favoris");
      extra("copyLink", "Copier le lien");
    }
    if (page === "messages") action(row, "offer", "Offre", null, "Étudier l’offre");
    if (hasItem && ["home","listing","dressing"].includes(page)) extra("searchItem", "Prix similaires");
    if (page === "home") { extra("inbox", "Messages"); extra("orders", "Commandes"); }
    if (!form || hasItem) extra("pick", hasItem ? "Changer de fiche" : "Choisir une fiche");
    if (page === "dressing") extra("new", "Nouvelle annonce");
    if (page === "create" || page === "home" || remaining) {
      const direct = (!hasItem && form) || page === "home";
      action(direct ? row : drawer, "series", series, direct ? "cards" : null);
    }
    if (remaining && !inSeries && (!form || !hasItem)) extra("resume", `Reprendre (${remaining})`);

    const fields = form && hasItem;
    const toggle = button(row, fields ? "Champs" : "", fields ? "sliders" : "more",
      fields ? "Champs, profils et options" : "Autres actions");
    toggle.style.flex = "0 1 auto";
    function expand(open) {
      drawer.style.display = open ? "flex" : "none";
      toggle.setAttribute("aria-expanded", String(open));
      toggle.style.background = open ? "var(--k-tint)" : "transparent";
      toggle.firstChild.replaceWith(icon(open ? "close" : fields ? "sliders" : "more"));
    }
    if (!drawer.childElementCount) toggle.remove();
    else {
      expand(false);
      toggle.addEventListener("click", event => {
        event.preventDefault();
        event.stopPropagation();
        expand(toggle.getAttribute("aria-expanded") !== "true");
      });
      bar.addEventListener("keydown", event => {
        if (event.key === "Escape" && toggle.getAttribute("aria-expanded") === "true") {
          event.stopPropagation();
          expand(false);
          toggle.focus();
        }
      });
    }
    return bar;
  }

  function tint(bar, theme) {
    for (const [key, color] of Object.entries(theme)) bar.style.setProperty(`--k-${key}`, color);
  }
  window.__kardsTools = { create, tint };
})();
