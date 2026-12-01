'use strict';

/*
 * "Frequently bought together" recommendations based on association rules.
 * 1. Sales orders: after a product is chosen, suggest products often bought with it.
 * 2. Recommendations tab: list the strongest association rules with their metrics.
 *
 * Loaded after app.js and reuses its helpers: $, $$, api, queryString, escapeHtml,
 * money, renderRows, showToast and addOrderLine.
 */
(() => {
  const percent = (value, digits = 1) => `${(Number(value) * 100).toFixed(digits)}%`;
  const decimal = (value) => Number(value).toFixed(2);
  let latestSuggestionRequest = 0;

  // ---------- Sales order form ----------

  function selectedProductIds() {
    return $$('.order-line .line-product').map((select) => select.value).filter(Boolean);
  }

  // Disable the "Add" button of suggestions that are already in the order.
  function markAddedSuggestions() {
    const selected = new Set(selectedProductIds());
    $$('#order-suggestions [data-add-product]').forEach((button) => {
      const added = selected.has(button.dataset.addProduct);
      button.disabled = added;
      button.textContent = added ? 'Added' : '+ Add';
    });
  }

  function renderSuggestions({ product, recommendations }) {
    const box = $('#order-suggestions');
    const heading = `<div class="suggestions-head"><strong>Frequently bought together with ${escapeHtml(product.ProductName)}</strong><span class="muted">Based on association rules from confirmed orders</span></div>`;
    box.hidden = false;
    if (!recommendations.length) {
      box.innerHTML = `${heading}<p class="suggestions-empty">No product is bought with this one often enough to recommend.</p>`;
      return;
    }
    box.innerHTML = `${heading}<div class="suggestion-list">${recommendations.map((item) => `
      <div class="suggestion">
        <div class="suggestion-name"><strong>${escapeHtml(item.ProductName)}</strong><span class="muted">${money(item.UnitPrice)} · ID ${escapeHtml(item.ProductID)}</span></div>
        <div class="suggestion-metrics"><span>Together ${escapeHtml(item.TimesBoughtTogether)}×</span><span>Confidence ${percent(item.Confidence)}</span><span>Lift ${decimal(item.Lift)}</span></div>
        <button class="button button-light button-small" type="button" data-add-product="${escapeHtml(item.ProductID)}" data-product-name="${escapeHtml(item.ProductName)}">+ Add</button>
      </div>`).join('')}</div>`;
    markAddedSuggestions();
  }

  async function showSuggestions(productId) {
    const box = $('#order-suggestions');
    const requestId = ++latestSuggestionRequest;
    if (!productId) {
      box.hidden = true;
      box.innerHTML = '';
      return;
    }
    try {
      const result = await api(`/api/recommendations?${queryString({ productId })}`);
      if (requestId === latestSuggestionRequest) renderSuggestions(result);
    } catch (error) {
      if (requestId !== latestSuggestionRequest) return; // a newer selection replaced this one
      box.hidden = false;
      box.innerHTML = `<p class="suggestions-empty">Recommendations are unavailable: ${escapeHtml(error.message)}</p>`;
    }
  }

  // Put a product into the first empty order line, or a new line. Returns its <select>,
  // or null when the order already has the maximum number of lines.
  function placeProductInOrder(productId, productName) {
    let line = $$('.order-line').find((row) => !$('.line-product', row).value);
    if (!line) {
      const linesBefore = $$('.order-line').length;
      addOrderLine();
      const lines = $$('.order-line');
      if (lines.length === linesBefore) return null; // app.js shows the line-limit message
      line = lines[lines.length - 1];
    }
    const select = $('.line-product', line);
    if (![...select.options].some((option) => option.value === productId)) {
      select.add(new Option(`${productName} (ID ${productId})`, productId));
    }
    select.value = productId;
    return select;
  }

  function addSuggestedProduct(productId, productName) {
    if (selectedProductIds().includes(productId)) {
      showToast(`${productName} is already in this order.`);
      return;
    }
    if (!placeProductInOrder(productId, productName)) return;
    markAddedSuggestions();
    showToast(`${productName} was added to the order.`);
  }

  // From the Recommendations tab: open Sales orders with the rule's product chosen,
  // so its suggestions show without searching the long product list.
  function useInOrder(productId, productName) {
    activateTab('orders');
    const select = $$('.order-line .line-product').find((element) => element.value === productId)
      || placeProductInOrder(productId, productName);
    if (!select) return;
    showSuggestions(productId);
    select.closest('.order-line').scrollIntoView({ block: 'center', behavior: 'smooth' });
  }

  // ---------- Recommendations tab ----------

  async function loadRules(event) {
    event?.preventDefault();
    const values = Object.fromEntries(new FormData($('#rules-filter')));
    try {
      const { rules } = await api(`/api/recommendations/rules?${queryString(values)}`);
      renderRows($('#rules-rows'), rules, (rule, index) => `<tr><td>${index + 1}</td><td><strong>${escapeHtml(rule.AntecedentName)}</strong><div class="muted">ID ${escapeHtml(rule.AntecedentID)}</div></td><td><strong>${escapeHtml(rule.ConsequentName)}</strong><div class="muted">ID ${escapeHtml(rule.ConsequentID)}</div></td><td>${escapeHtml(rule.TimesBoughtTogether)}</td><td>${percent(rule.Support, 2)}</td><td>${percent(rule.Confidence)}</td><td><span class="pill pill-ok">${decimal(rule.Lift)}</span></td><td><button class="button button-light button-small" type="button" data-use-product="${escapeHtml(rule.AntecedentID)}" data-product-name="${escapeHtml(rule.AntecedentName)}">Use in order</button></td></tr>`, 8);
      $('#rules-count').textContent = `${rules.length} rules`;
    } catch (error) {
      showToast(error.message);
    }
  }

  document.addEventListener('DOMContentLoaded', () => {
    const orderLines = $('#order-lines');
    orderLines.addEventListener('change', (event) => {
      if (event.target.matches('.line-product')) showSuggestions(event.target.value);
    });
    // Runs after app.js removes a line, so a removed suggestion can be added again.
    orderLines.addEventListener('click', (event) => {
      if (event.target.closest('.remove-line')) markAddedSuggestions();
    });
    $('#order-suggestions').addEventListener('click', (event) => {
      const button = event.target.closest('[data-add-product]');
      if (button) addSuggestedProduct(button.dataset.addProduct, button.dataset.productName);
    });
    $('#order-form').addEventListener('reset', () => showSuggestions(''));
    $('#rules-filter').addEventListener('submit', loadRules);
    $('#rules-rows').addEventListener('click', (event) => {
      const button = event.target.closest('[data-use-product]');
      if (button) useInOrder(button.dataset.useProduct, button.dataset.productName);
    });
    loadRules();
  });
})();
