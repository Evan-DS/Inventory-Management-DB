'use strict';

document.addEventListener('DOMContentLoaded', () => {
  const tab = document.querySelector('[data-tab="dashboard"]');
  const refresh = document.querySelector('#refresh-dashboard');
  const charts = new Map();
  const currency = new Intl.NumberFormat('en-CA', { style: 'currency', currency: 'CAD' });
  const compactCurrency = new Intl.NumberFormat('en-CA', {
    style: 'currency', currency: 'CAD', notation: 'compact', maximumFractionDigits: 1
  });
  const count = new Intl.NumberFormat('en-CA');
  const cards = [
    {
      key: 'monthly-sales', type: 'line', label: 'SalesMonth', value: 'SalesRevenue',
      color: '#2864c7', empty: 'No monthly sales found.'
    },
    {
      key: 'category-sales', type: 'bar', label: 'CategoryName', value: 'SalesRevenue',
      color: '#147d76', empty: 'No category sales found.'
    },
    {
      key: 'low-stock-by-location', type: 'bar', label: 'LocationName', value: 'LowStockCount',
      color: '#a65725', empty: 'No warehouse records found.'
    }
  ];

  function renderChart(card, canvas, rows) {
    const horizontal = card.type === 'bar';
    const isRevenue = card.value === 'SalesRevenue';
    const tickFormat = isRevenue ? compactCurrency : count;
    const tooltipFormat = isRevenue ? currency : count;
    const valueAxis = horizontal ? 'x' : 'y';
    const labelAxis = horizontal ? 'y' : 'x';

    if (horizontal) {
      canvas.parentElement.style.height = `${Math.max(280, rows.length * 25 + 45)}px`;
    }

    return new window.Chart(canvas, {
      type: card.type,
      data: {
        labels: rows.map(row => row[card.label]),
        datasets: [{
          data: rows.map(row => Number(row[card.value])),
          backgroundColor: card.color,
          borderColor: card.color,
          maxBarThickness: 18
        }]
      },
      options: {
        responsive: true,
        maintainAspectRatio: false,
        animation: false,
        indexAxis: horizontal ? 'y' : 'x',
        normalized: true,
        scales: {
          [valueAxis]: {
            beginAtZero: true,
            ticks: {
              precision: isRevenue ? undefined : 0,
              callback: value => tickFormat.format(value)
            }
          },
          [labelAxis]: {
            grid: { display: false },
            ticks: horizontal ? { autoSkip: false } : { maxRotation: 0, maxTicksLimit: 12 }
          }
        },
        plugins: {
          legend: { display: false },
          tooltip: { callbacks: { label: item => tooltipFormat.format(item.parsed[valueAxis]) } }
        }
      }
    });
  }

  async function loadCard(card) {
    const canvas = document.getElementById(`${card.key}-chart`);
    const status = document.querySelector(`[data-chart-status="${card.key}"]`);
    const container = canvas.parentElement;
    charts.get(card.key)?.destroy();
    charts.delete(card.key);
    container.hidden = true;
    status.dataset.state = 'loading';
    status.textContent = 'Loading…';

    try {
      const response = await fetch(`/api/dashboard/${card.key}`, { cache: 'no-store' });
      if (!response.ok) throw new Error(`Request failed (${response.status})`);
      const rows = await response.json();
      if (!Array.isArray(rows)) throw new Error('Unexpected dashboard response');
      if (!rows.length) {
        status.dataset.state = 'empty';
        status.textContent = card.empty;
        return;
      }
      container.hidden = false;
      charts.set(card.key, renderChart(card, canvas, rows));
      status.dataset.state = 'ready';
      status.textContent = '';
    } catch (error) {
      container.hidden = true;
      status.dataset.state = 'error';
      status.textContent = 'Could not load this chart. Use Refresh dashboard to try again.';
      console.error('Dashboard chart failed:', card.key, error);
    }
  }

  async function loadDashboard() {
    if (refresh.disabled) return;
    refresh.disabled = true;
    try {
      await Promise.all(cards.map(loadCard));
    } finally {
      refresh.disabled = false;
    }
  }

  tab.addEventListener('click', () => {
    const hasViewed = cards.some(({ key }) =>
      document.querySelector(`[data-chart-status="${key}"]`).dataset.state);
    if (!hasViewed) loadDashboard();
  });
  refresh.addEventListener('click', loadDashboard);
});
