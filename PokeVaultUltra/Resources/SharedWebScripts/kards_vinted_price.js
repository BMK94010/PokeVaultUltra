(() => {
  "use strict";
  if (self !== top || !/^https:\/\/(www\.)?vinted\.fr$/.test(location.origin)) return;

  function find(root) {
    const inputs = [...root.querySelectorAll("input")].filter(el =>
      ["text", "number", "tel"].includes(el.type) && !el.matches(":disabled,[readonly]") &&
      el.getClientRects().length && getComputedStyle(el).visibility === "visible" &&
      !el.closest('[hidden],[inert],[aria-hidden="true"],[data-kards-tools]'));
    const candidates = inputs.filter(el =>
      el.matches('input[name="price"],#price,[name="price.amount"],[name="price[amount]"],[data-testid="price-input"]') ||
      [el.ariaLabel, ...Array.from(el.labels || [], label => label.innerText)].some(text =>
        /^\s*(?:prix(?: de vente)?|price)\s*(?:\(?€\)?)?\s*[:*]?\s*$/i.test(text)));
    if (candidates.length) return candidates.length === 1 ? candidates[0] : null;
    const fallback = inputs.filter(el =>
      /^(?:prix\b|0[,.]00\s*€?$)/i.test(el.placeholder.trim()) ||
      el.closest('[data-testid*="price" i]') || /^(?:item[-_])?price[-_]input$/i.test(el.id));
    return fallback.length === 1 ? fallback[0] : null;
  }

  function cents(value) {
    const match = value?.trim().match(/^(\d+|\d{1,3}(?:\s\d{3})+)(?:[.,](\d{1,2}))?\s*€?$/);
    if (!match) return null;
    const amount = Number(match[1].replace(/\s/g, "")) * 100 + Number((match[2] || "").padEnd(2, "0"));
    return Number.isSafeInteger(amount) ? amount : null;
  }

  const empty = input => !input.value.trim() || /^nan\b/i.test(input.value.trim()) || cents(input.value) === 0;
  const matches = (input, value) => !!input && cents(value) > 0 && cents(input.value) === cents(value);

  function write(input, value) {
    let blurred = false;
    const seen = () => { blurred = true; };
    input.addEventListener("blur", seen, {once: true});
    input.focus({preventScroll: true});
    const focused = document.activeElement === input;
    Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(input, value);
    input.dispatchEvent(new InputEvent("input", {bubbles: true, inputType: "insertReplacementText", data: value}));
    input.dispatchEvent(new Event("change", {bubbles: true}));
    if (focused) input.blur();
    input.removeEventListener("blur", seen);
    // Background web views do not deliver focus events; Vinted formats the amount on blur.
    if (!blurred) {
      input.dispatchEvent(new FocusEvent("blur"));
      input.dispatchEvent(new FocusEvent("focusout", {bubbles: true}));
    }
  }

  async function fill(getInput, value, current) {
    const amount = cents(value);
    let input = getInput();
    if (!input || !amount) return false;
    const original = input.value;
    const decimal = (amount / 100).toFixed(2);
    const french = decimal.replace(".", ",");
    // Vinted may parse with Number(), which turns "5,50" into NaN.
    const formats = input.type === "number" ? [decimal] : [decimal, french];
    // A controlled field may reset or be replaced after category/photo changes.
    for (let attempt = 0; attempt < 3 && current(); attempt++) {
      write(input, formats[0]);
      await new Promise(resolve => setTimeout(resolve, 100));
      if (!current()) return false;
      const next = getInput();
      if (matches(next, value)) return true;
      if (!next || !empty(next)) return false;
      if (next === input && formats.length > 1) formats.shift();
      input = next;
    }
    if (current() && input.value !== original) write(input, original);
    return false;
  }

  window.__kardsPrice = {find, empty, matches, fill};
})();
