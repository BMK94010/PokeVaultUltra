"use strict";

const reduceMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

function setupReveal() {
  const nodes = document.querySelectorAll(".reveal");
  if (reduceMotion || !("IntersectionObserver" in window)) {
    nodes.forEach((node) => node.classList.add("visible"));
    return;
  }
  const observer = new IntersectionObserver((entries) => {
    for (const entry of entries) {
      if (entry.isIntersecting) {
        entry.target.classList.add("visible");
        observer.unobserve(entry.target);
      }
    }
  }, { threshold: 0.15 });
  nodes.forEach((node) => observer.observe(node));
}

function euro(value) {
  return new Intl.NumberFormat("fr-FR", { style: "currency", currency: "EUR" }).format(value);
}

function setupMarginCalculator() {
  const form = document.getElementById("margin-calc");
  if (!form) return;
  const output = document.getElementById("margin-result");
  const read = (name) => Number.parseFloat(String(form.elements[name].value).replace(",", ".")) || 0;
  const update = () => {
    const net = read("sale") - read("cost") - read("shipping");
    const margin = read("sale") > 0 ? (net / read("sale")) * 100 : 0;
    output.textContent = `${euro(net)} net · ${margin.toFixed(0)} %`;
    output.className = `result ${net >= 0 ? "gain" : "loss"}`;
  };
  form.addEventListener("input", update);
  update();
}

document.addEventListener("DOMContentLoaded", () => {
  setupReveal();
  setupMarginCalculator();
});
