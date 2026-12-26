export function createDashboardController({
  state,
  $,
  gIcon,
  escapeHtml,
  formatPrice,
  getOrderFinancials,
}) {
  let activePeriod = 'all';

  $('dash-period-filters')?.querySelectorAll('.pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      activePeriod = pill.dataset.filter;
      $('dash-period-filters')
        .querySelectorAll('.pill')
        .forEach((p) => p.classList.toggle('active', p === pill));
      renderExecutiveDashboard();
    });
  });

  function filterOrdersByPeriod() {
    const now = Date.now();
    return state.orders.filter((o) => {
      if (activePeriod === 'all') return true;
      const ms = o.createdAt?.toMillis?.() || 0;
      if (!ms) return false;
      if (activePeriod === 'today') {
        const start = new Date();
        start.setHours(0, 0, 0, 0);
        return ms >= start.getTime();
      }
      if (activePeriod === '7d') return now - ms <= 7 * 86400 * 1000;
      if (activePeriod === '30d') return now - ms <= 30 * 86400 * 1000;
      return true;
    });
  }

  function renderTimelineChart() {
    const stage = $('dash-timeline-chart');
    if (!stage) return;

    // Build last 7 calendar days buckets
    const days = [];
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    for (let i = 6; i >= 0; i--) {
      const d = new Date(today.getTime() - i * 86400 * 1000);
      const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`;
      const label = d.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' });
      days.push({ key, label, gmv: 0, rev: 0, count: 0 });
    }
    const dayMap = new Map(days.map((d) => [d.key, d]));

    state.orders.forEach((o) => {
      if (o.status === 'cancelado' || o.status === 'recusado') return;
      const ts = o.createdAt?.toDate?.();
      if (!ts) return;
      const key = `${ts.getFullYear()}-${String(ts.getMonth() + 1).padStart(2, '0')}-${String(ts.getDate()).padStart(2, '0')}`;
      const bucket = dayMap.get(key);
      if (!bucket) return;
      const fin = getOrderFinancials(o);
      bucket.gmv += fin.total;
      bucket.rev += fin.platformTotalRevenue;
      bucket.count += 1;
    });

    const total7d = days.reduce((s, d) => s + d.gmv, 0);
    if ($('dash-timeline-total')) {
      $('dash-timeline-total').textContent = `${formatPrice(total7d)} nos últimos 7 dias`;
    }

    const maxGmv = Math.max(...days.map((d) => d.gmv), 10);
    const W = 560;
    const H = 215;
    const padL = 16;
    const padR = 16;
    const padT = 22;
    const padB = 34;
    const plotW = W - padL - padR;
    const plotH = H - padT - padB;
    const colW = plotW / days.length;
    const barW = Math.min(36, colW * 0.46);

    const gridLines = [0, 0.25, 0.5, 0.75, 1]
      .map((ratio) => {
        const y = padT + plotH * (1 - ratio);
        return `<line x1="${padL}" y1="${y.toFixed(1)}" x2="${W - padR}" y2="${y.toFixed(1)}" stroke="#eef0f5" stroke-width="1" />`;
      })
      .join('');

    const revPoints = days
      .map((d, idx) => {
        const cx = padL + colW * idx + colW / 2;
        const cy = padT + plotH - (d.rev / maxGmv) * plotH;
        return `${cx.toFixed(1)},${cy.toFixed(1)}`;
      })
      .join(' ');

    const bars = days
      .map((d, idx) => {
        const cx = padL + colW * idx + colW / 2;
        const bh = Math.max(d.gmv > 0 ? 8 : 3, (d.gmv / maxGmv) * plotH);
        const x = cx - barW / 2;
        const y = padT + plotH - bh;
        const revY = padT + plotH - (d.rev / maxGmv) * plotH;
        return `
          <g class="timeline-col" data-day="${escapeHtml(d.label)}" data-gmv="${d.gmv.toFixed(2)}" data-rev="${d.rev.toFixed(2)}" data-count="${d.count}">
            <rect class="timeline-bar" x="${x.toFixed(1)}" y="${y.toFixed(1)}" width="${barW.toFixed(1)}" height="${bh.toFixed(1)}" rx="7" fill="${d.gmv > 0 ? 'url(#trazaiBarGrad)' : '#e6e8f0'}" />
            <circle cx="${cx.toFixed(1)}" cy="${revY.toFixed(1)}" r="4.5" fill="#16a34a" stroke="#ffffff" stroke-width="2" />
            <text x="${cx.toFixed(1)}" y="${H - 10}" text-anchor="middle" font-size="11" font-weight="600" fill="#646978">${escapeHtml(d.label)}</text>
            ${d.count > 0 ? `<text x="${cx.toFixed(1)}" y="${Math.max(13, y - 6).toFixed(1)}" text-anchor="middle" font-size="10.5" font-weight="700" fill="#0f1117">${d.count}x</text>` : ''}
          </g>
        `;
      })
      .join('');

    stage.innerHTML = `
      <div class="dash-tooltip" id="dash-chart-tooltip"></div>
      <svg class="timeline-svg" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none">
        <defs>
          <linearGradient id="trazaiBarGrad" x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stop-color="#ea1d2c" />
            <stop offset="100%" stop-color="#ff6b76" />
          </linearGradient>
        </defs>
        ${gridLines}
        ${bars}
        <polyline points="${revPoints}" fill="none" stroke="#16a34a" stroke-width="2.5" stroke-linecap="round" stroke-linejoin="round" />
      </svg>
      <div class="stacked-bar-legend" style="margin-top:6px;">
        <span><span class="donut-dot" style="display:inline-block;background:#ea1d2c;margin-right:5px;"></span>Volume Bruto (GMV)</span>
        <span><span class="donut-dot" style="display:inline-block;background:#16a34a;margin-right:5px;"></span>Receita TrazAi</span>
      </div>
    `;

    const tooltip = stage.querySelector('#dash-chart-tooltip');
    stage.querySelectorAll('.timeline-col').forEach((col) => {
      col.addEventListener('mouseenter', (ev) => {
        const rect = stage.getBoundingClientRect();
        const x = ev.clientX - rect.left;
        const y = Math.max(46, ev.clientY - rect.top - 12);
        tooltip.innerHTML =
          `<strong>${escapeHtml(col.dataset.day)}</strong><br/>` +
          `Pedidos: <strong>${col.dataset.count}</strong><br/>` +
          `GMV: <strong>${formatPrice(col.dataset.gmv)}</strong><br/>` +
          `Receita TrazAi: <strong style="color:#4ade80;">${formatPrice(col.dataset.rev)}</strong>`;
        tooltip.style.left = `${x}px`;
        tooltip.style.top = `${y}px`;
        tooltip.classList.add('visible');
      });
      col.addEventListener('mouseleave', () => {
        tooltip.classList.remove('visible');
      });
    });
  }

  function renderStatusDonut(orders) {
    const wrap = $('dash-status-donut');
    if (!wrap) return;

    const delivered = orders.filter((o) => o.status === 'entregue').length;
    const inProgress = orders.filter((o) =>
      ['aceito', 'preparando', 'pronto_para_entrega', 'a_caminho'].includes(o.status),
    ).length;
    const waiting = orders.filter((o) => o.status === 'aguardando_restaurante').length;
    const cancelled = orders.filter(
      (o) => o.status === 'cancelado' || o.status === 'recusado',
    ).length;

    const total = orders.length;
    const segments = [
      { label: 'Entregues', count: delivered, color: '#16a34a' },
      { label: 'Em andamento', count: inProgress, color: '#2563eb' },
      { label: 'Aguardando loja', count: waiting, color: '#f59e0b' },
      { label: 'Cancelados', count: cancelled, color: '#ea1d2c' },
    ];

    const r = 64;
    const circ = 2 * Math.PI * r;
    let offset = 0;

    const arcs =
      total === 0
        ? `<circle cx="85" cy="85" r="${r}" fill="none" stroke="#eef0f5" stroke-width="20" />`
        : segments
            .filter((s) => s.count > 0)
            .map((s) => {
              const frac = s.count / total;
              const dash = frac * circ;
              const svg = `<circle cx="85" cy="85" r="${r}" fill="none" stroke="${s.color}" stroke-width="20" stroke-dasharray="${dash.toFixed(2)} ${(circ - dash).toFixed(2)}" stroke-dashoffset="${(-offset).toFixed(2)}" transform="rotate(-90 85 85)" />`;
              offset += dash;
              return svg;
            })
            .join('');

    wrap.innerHTML = `
      <div class="donut-svg-box">
        <svg viewBox="0 0 170 170" width="170" height="170">
          <circle cx="85" cy="85" r="${r}" fill="none" stroke="#f1f3f8" stroke-width="20" />
          ${arcs}
        </svg>
        <div class="donut-center">
          <strong>${total}</strong>
          <span>pedido(s)</span>
        </div>
      </div>
      <div class="donut-legend">
        ${segments
          .map((s) => {
            const pct = total > 0 ? Math.round((s.count / total) * 100) : 0;
            return `
            <div class="donut-legend-row">
              <div class="donut-legend-left">
                <span class="donut-dot" style="background:${s.color};"></span>
                <span>${escapeHtml(s.label)}</span>
              </div>
              <span>${s.count} <small style="color:#646978;">(${pct}%)</small></span>
            </div>
          `;
          })
          .join('')}
      </div>
    `;
  }

  function renderCategoriesChart(orders) {
    const el = $('dash-categories-chart');
    if (!el) return;

    const restCatMap = new Map(
      state.restaurants.map((r) => [r.id, r.category || 'Outros']),
    );
    const catTotals = new Map();

    // Seed with registered stores so categories show even before orders arrive
    state.restaurants.forEach((r) => {
      const cat = r.category || 'Outros';
      if (!catTotals.has(cat)) catTotals.set(cat, { cat, stores: 0, orders: 0, gmv: 0 });
      catTotals.get(cat).stores += 1;
    });

    orders.forEach((o) => {
      if (o.status === 'cancelado' || o.status === 'recusado') return;
      const cat = restCatMap.get(o.restaurantId) || 'Outros';
      if (!catTotals.has(cat)) catTotals.set(cat, { cat, stores: 0, orders: 0, gmv: 0 });
      const entry = catTotals.get(cat);
      entry.orders += 1;
      entry.gmv += getOrderFinancials(o).total;
    });

    const rows = Array.from(catTotals.values()).sort((a, b) => b.gmv - a.gmv || b.stores - a.stores);
    if (rows.length === 0) {
      el.innerHTML = '<div class="empty-state">Cadastre estabelecimentos para ver o desempenho por categoria.</div>';
      return;
    }

    const palette = ['#ea1d2c', '#2563eb', '#16a34a', '#7c3aed', '#d97706', '#0891b2'];
    const maxMetric = Math.max(...rows.map((r) => (r.gmv > 0 ? r.gmv : r.stores)), 1);

    el.innerHTML = rows
      .slice(0, 6)
      .map((row, idx) => {
        const metric = row.gmv > 0 ? row.gmv : row.stores;
        const pct = Math.max(8, Math.round((metric / maxMetric) * 100));
        const color = palette[idx % palette.length];
        return `
        <div class="bar-row">
          <div class="bar-row-head">
            <span>${escapeHtml(row.cat)} <small style="color:#646978;font-weight:500;">• ${row.stores} loja(s) • ${row.orders} ped.</small></span>
            <strong>${formatPrice(row.gmv)}</strong>
          </div>
          <div class="bar-track">
            <div class="bar-fill" style="width:${pct}%;background:${color};"></div>
          </div>
        </div>
      `;
      })
      .join('');
  }

  function renderSplitBar(customerFees, restaurantFees, courierFees) {
    const el = $('dash-split-bar');
    if (!el) return;
    const sum = customerFees + restaurantFees + courierFees;
    const pC = sum > 0 ? (customerFees / sum) * 100 : 33.3;
    const pR = sum > 0 ? (restaurantFees / sum) * 100 : 33.3;
    const pM = sum > 0 ? (courierFees / sum) * 100 : 33.4;

    el.innerHTML = `
      <div class="stacked-bar-track">
        <div class="stacked-seg" style="width:${pC.toFixed(1)}%;background:#ea1d2c;" title="Clientes"></div>
        <div class="stacked-seg" style="width:${pR.toFixed(1)}%;background:#2563eb;" title="Estabelecimentos"></div>
        <div class="stacked-seg" style="width:${pM.toFixed(1)}%;background:#16a34a;" title="Motoboys"></div>
      </div>
      <div class="stacked-bar-legend">
        <span><span class="donut-dot" style="display:inline-block;background:#ea1d2c;margin-right:4px;"></span>Clientes (${Math.round(pC)}%)</span>
        <span><span class="donut-dot" style="display:inline-block;background:#2563eb;margin-right:4px;"></span>Estabelecimentos (${Math.round(pR)}%)</span>
        <span><span class="donut-dot" style="display:inline-block;background:#16a34a;margin-right:4px;"></span>Motoboys (${Math.round(pM)}%)</span>
      </div>
    `;
  }

  function renderTopPartners(orders) {
    const el = $('dash-top-partners');
    if (!el) return;
    const valid = orders.filter((o) => o.status !== 'cancelado' && o.status !== 'recusado');
    const restMap = new Map();
    const courMap = new Map();

    valid.forEach((o) => {
      const fin = getOrderFinancials(o);
      const rn = o.restaurantName || 'Estabelecimento';
      const r = restMap.get(rn) || { name: rn, count: 0, val: 0, role: 'store' };
      r.count += 1;
      r.val += fin.restaurantNetPayout;
      restMap.set(rn, r);

      if (o.courierName) {
        const c = courMap.get(o.courierName) || { name: o.courierName, count: 0, val: 0, role: 'moto' };
        c.count += 1;
        c.val += fin.courierNetPayout;
        courMap.set(o.courierName, c);
      }
    });

    const combined = [
      ...Array.from(restMap.values()).sort((a, b) => b.val - a.val).slice(0, 3),
      ...Array.from(courMap.values()).sort((a, b) => b.count - a.count).slice(0, 2),
    ];

    if (combined.length === 0) {
      el.innerHTML = '<div class="empty-state"><strong>Sem ranking ainda</strong>Conclua pedidos para gerar o ranking de parceiros.</div>';
      return;
    }

    el.innerHTML = combined
      .map(
        (item) => `
      <div class="list-row">
        <div class="list-row-main">
          <div class="entity-avatar">${gIcon(item.role === 'moto' ? 'two_wheeler' : 'storefront', 'avatar-icon')}</div>
          <div>
            <div class="list-row-title">${escapeHtml(item.name)}</div>
            <div class="list-row-meta">${item.role === 'moto' ? 'Motoboy' : 'Estabelecimento'} • ${item.count} ${item.role === 'moto' ? 'corrida(s)' : 'pedido(s)'}</div>
          </div>
        </div>
        <strong style="color:${item.role === 'moto' ? '#16a34a' : '#ea1d2c'};">${formatPrice(item.val)}</strong>
      </div>
    `,
      )
      .join('');
  }

  function renderExecutiveDashboard() {
    const orders = filterOrdersByPeriod();
    const valid = orders.filter((o) => o.status !== 'cancelado' && o.status !== 'recusado');
    const delivered = orders.filter((o) => o.status === 'entregue');
    const activeNow = state.orders.filter(
      (o) => !['entregue', 'cancelado', 'recusado'].includes(o.status),
    );
    const onWayNow = activeNow.filter((o) => o.status === 'a_caminho');
    const openSac = state.tickets.filter(
      (t) => t.status === 'aberto' || t.status === 'em_atendimento',
    );
    const customers = state.users.filter(
      (u) => !u.accountType || u.accountType === 'cliente',
    );

    let gmv = 0;
    let cFee = 0;
    let rFee = 0;
    let mFee = 0;
    let platTotal = 0;

    valid.forEach((o) => {
      const f = getOrderFinancials(o);
      gmv += f.total;
      cFee += f.customerPlatformFee;
      rFee += f.restaurantPlatformFee;
      mFee += f.courierPlatformFee;
      platTotal += f.platformTotalRevenue;
    });

    const avgTicket = valid.length > 0 ? gmv / valid.length : 0;
    const margin = gmv > 0 ? Math.round((platTotal / gmv) * 100) : 0;
    const compRate = orders.length > 0 ? Math.round((delivered.length / orders.length) * 100) : 0;

    if ($('dash-kpi-gmv')) $('dash-kpi-gmv').textContent = formatPrice(gmv);
    if ($('dash-kpi-ticket')) $('dash-kpi-ticket').textContent = `Ticket médio: ${formatPrice(avgTicket)}`;
    if ($('kpi-platform-revenue')) $('kpi-platform-revenue').textContent = formatPrice(platTotal);
    if ($('kpi-orders-sub')) $('kpi-orders-sub').textContent = `${valid.length} pedido(s) • Margem ${margin}%`;
    if ($('dash-kpi-orders')) $('dash-kpi-orders').textContent = String(orders.length);
    if ($('dash-kpi-completion')) {
      $('dash-kpi-completion').textContent = `${delivered.length} entregue(s) (${compRate}%)`;
    }
    if ($('dash-kpi-customers')) $('dash-kpi-customers').textContent = String(customers.length);
    if ($('dash-kpi-sac-sub')) $('dash-kpi-sac-sub').textContent = `${openSac.length} chamado(s) SAC abertos`;

    if ($('split-customer-fee')) $('split-customer-fee').textContent = formatPrice(cFee);
    if ($('split-restaurant-fee')) $('split-restaurant-fee').textContent = formatPrice(rFee);
    if ($('split-courier-fee')) $('split-courier-fee').textContent = formatPrice(mFee);
    if ($('split-total-platform')) $('split-total-platform').textContent = formatPrice(platTotal);

    if ($('dash-pulse-active')) {
      $('dash-pulse-active').innerHTML = `<span class="live-dot"></span> ${activeNow.length} entrega(s) ativa(s)`;
    }
    if ($('dash-pulse-couriers')) {
      $('dash-pulse-couriers').innerHTML = `${gIcon('two_wheeler', 'chip-icon')} ${onWayNow.length} motoboy(s) em rota`;
    }
    if ($('dash-pulse-sac')) {
      $('dash-pulse-sac').innerHTML = `${gIcon('support_agent', 'chip-icon')} ${openSac.length} SAC aberto(s)`;
    }

    renderTimelineChart();
    renderStatusDonut(orders);
    renderCategoriesChart(orders);
    renderSplitBar(cFee, rFee, mFee);
    renderTopPartners(orders);
  }

  return { renderExecutiveDashboard };
}
