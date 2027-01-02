import {
  collection,
  doc,
  onSnapshot,
  setDoc,
  runTransaction,
  updateDoc,
  deleteDoc,
  addDoc,
  serverTimestamp,
  Timestamp,
} from 'https://www.gstatic.com/firebasejs/11.6.0/firebase-firestore.js';

import { getFunctions, httpsCallable } from 'https://www.gstatic.com/firebasejs/11.6.0/firebase-functions.js';

export function createManagementController({
  db,
  state,
  $,
  gIcon,
  escapeHtml,
  formatPrice,
  formatDate,
  statusLabel,
  getOrderFinancials,
  round2,
  showToast,
  writeAuditLog,
  openActionModal,
  updatePartnerApproval,
  animateModalOpen,
}) {
  const mgmtState = {
    config: {
      customerFeeMode: 'percent',
      customerFeePercent: 10,
      customerFeeFixed: 0,
      customerFeeModePt: 'percent',
      customerFeePercentPt: 10,
      customerFeeFixedPt: 0,
      restaurantFeeMode: 'percent',
      restaurantFeePercent: 10,
      restaurantFeeFixed: 0,
      restaurantFeeModePt: 'percent',
      restaurantFeePercentPt: 10,
      restaurantFeeFixedPt: 0,
      courierFeeMode: 'percent',
      courierFeePercent: 10,
      courierFeeFixed: 0,
      courierFeeModePt: 'percent',
      courierFeePercentPt: 10,
      courierFeeFixedPt: 0,
      baseDeliveryFee: 4,
      perKmFee: 2,
      minDeliveryFee: 5,
      baseDeliveryFeePt: 2.5,
      perKmFeePt: 0.9,
      minDeliveryFeePt: 3,
      surgeMultiplier: 1,
      surgeLabel: '',
      surgeMultiplierPt: 1,
      surgeLabelPt: '',
      minOrderValue: 0,
      minOrderValuePt: 0,
      maxDeliveryKm: 25,
      maxDeliveryKmPt: 20,
      restaurantAcceptTimeoutMinutes: 15,
      maintenanceMode: false,
      maintenanceMessage:
        'Estamos realizando melhorias na plataforma. Voltamos em instantes.',
      heroBadge: 'CLUBE TRAZAI • EXPRESS',
      heroTitle: 'Entrega turbo com rastreio ao vivo',
      heroSubtitle:
        'Use cupons ativos e acompanhe seu pedido com código seguro.',
      featuredRestaurantIds: [],
      showHeroBanner: false,
      showPartnerBanner: false,
      showMotoboyBanner: false,
      plusEnabled: true,
      plusMonthlyPriceBr: 19.9,
      plusMonthlyPricePt: 4.99,
      plusFreeDeliveryMaxKm: 6,
      plusFreeDeliveryMaxKmPt: 6,
      plusZeroPlatformFee: true,
      referralBonusBr: 10,
      referralBonusPt: 5,
    },
    coupons: [],
    payouts: [],
    payoutRequests: [],
    announcements: [],
    admins: [],
    customerFilter: 'todos',
    customerSearch: '',
    accountFilter: 'todos',
    accountSearch: '',
    adminSession: { authorized: false, isMaster: false, role: 'none' },
    feedbackFilter: 'todos',
    feedbackSearch: '',
    reportPeriod: 'all',
    activeInterveneOrderId: null,
    map: null,
    mapMarkersLayer: null,
    mapRoutesLayer: null,
    routeCache: new Map(),
    routeRenderSeq: 0,
  };

  const tariffForm = $('platform-config-form');
  const defaults = mgmtState.config;
  const tariffFields = {
    customerFeeMode: 'mode-customer', customerFeePercent: 'fee-customer', customerFeeFixed: 'fixed-customer',
    customerFeeModePt: 'mode-customer-pt', customerFeePercentPt: 'fee-customer-pt', customerFeeFixedPt: 'fixed-customer-pt',
    restaurantFeeMode: 'mode-restaurant', restaurantFeePercent: 'fee-restaurant', restaurantFeeFixed: 'fixed-restaurant',
    restaurantFeeModePt: 'mode-restaurant-pt', restaurantFeePercentPt: 'fee-restaurant-pt', restaurantFeeFixedPt: 'fixed-restaurant-pt',
    courierFeeMode: 'mode-courier', courierFeePercent: 'fee-courier', courierFeeFixed: 'fixed-courier',
    courierFeeModePt: 'mode-courier-pt', courierFeePercentPt: 'fee-courier-pt', courierFeeFixedPt: 'fixed-courier-pt',
    baseDeliveryFee: 'base-fee', perKmFee: 'per-km', minDeliveryFee: 'min-delivery',
    baseDeliveryFeePt: 'base-fee-pt', perKmFeePt: 'per-km-pt', minDeliveryFeePt: 'min-delivery-pt',
    minOrderValue: 'min-order', minOrderValuePt: 'min-order-pt',
    surgeMultiplier: 'surge-mult', surgeLabel: 'surge-label',
    surgeMultiplierPt: 'surge-mult-pt', surgeLabelPt: 'surge-label-pt',
    maxDeliveryKm: 'max-km', maxDeliveryKmPt: 'max-km-pt', restaurantAcceptTimeoutMinutes: 'accept-timeout',
    maintenanceMode: 'maintenance-mode', maintenanceMessage: 'maintenance-msg',
    plusEnabled: 'plus-enabled', plusMonthlyPriceBr: 'plus-price-br', plusMonthlyPricePt: 'plus-price-pt',
    plusFreeDeliveryMaxKm: 'plus-max-km', plusFreeDeliveryMaxKmPt: 'plus-max-km-pt', plusZeroPlatformFee: 'plus-zero-fee',
    referralBonusBr: 'ref-bonus-br', referralBonusPt: 'ref-bonus-pt',
  };
  let activeTariffCountry = 'BR';

  function switchTariffCountry(country) {
    activeTariffCountry = country === 'PT' ? 'PT' : 'BR';
    tariffForm.querySelectorAll('[data-tariff-country]').forEach(btn => {
      const isActive = btn.dataset.tariffCountry === activeTariffCountry;
      btn.classList.toggle('active', isActive);
      btn.setAttribute('aria-selected', String(isActive));
    });
    tariffForm.querySelectorAll('[data-country-panel]').forEach(panel => {
      panel.hidden = panel.dataset.countryPanel !== activeTariffCountry;
    });
  }

  tariffForm.querySelectorAll('[data-tariff-country]').forEach(btn => {
    btn.addEventListener('click', () => switchTariffCountry(btn.dataset.tariffCountry));
  });
  let loaded = false;
  let editing = false;
  let saving = false;
  let baseline = {};
  let latest = {};

  function tariffStatus(message, error = false) {
    $('tariff-status').textContent = message;
    $('tariff-status').toggleAttribute('data-error', error);
    tariffForm.querySelectorAll('[type="submit"]').forEach(button => {
      button.disabled = saving || !loaded;
    });
  }

  function getConfig() {
    return mgmtState.config;
  }

  // ============================================================
  // Subscriptions
  // ============================================================
  function subscribeAll(unsubscribers) {
    void refreshAdminSession();
    unsubscribers.push(() => {
      editing = false;
      loaded = false;
      tariffStatus('Carregando configurações…');
    });
    unsubscribers.push(
      onSnapshot(
        doc(db, 'platform_config', 'default'),
        { includeMetadataChanges: true },
        (snap) => {
          if (snap.metadata.hasPendingWrites) return;
          latest = snap.data() ?? {};
          mgmtState.config = { ...defaults, ...latest };
          loaded = !snap.metadata.fromCache;
          if (!editing && !saving) populateTariffs();
          if (!loaded) tariffStatus('Aguardando conexão com o servidor…', true);
          populateConfigForms();
          renderBannerFeaturedPicker();
        },
        (err) => {
          loaded = false;
          tariffStatus('Falha ao carregar. Verifique a conexão e o acesso.', true);
          console.warn('platform_config listener:', err);
        },
      ),
    );

    unsubscribers.push(
      onSnapshot(
        collection(db, 'coupons'),
        (snap) => {
          mgmtState.coupons = snap.docs
            .map((d) => ({ id: d.id, ...d.data() }))
            .sort((a, b) => (a.code || '').localeCompare(b.code || ''));
          renderCoupons();
          updateExtraBadges();
        },
        (err) => console.warn('coupons listener:', err),
      ),
    );

    unsubscribers.push(
      onSnapshot(
        collection(db, 'payout_requests'),
        (snap) => {
          mgmtState.payoutRequests = snap.docs
            .map((d) => ({ id: d.id, ...d.data() }))
            .sort((a, b) => {
              const ta = a.createdAt?.toMillis?.() || 0;
              const tb = b.createdAt?.toMillis?.() || 0;
              return tb - ta;
            });
          renderPayoutRequests();
          renderPayouts();
          updateExtraBadges();
        },
        (err) => console.warn('payout_requests listener:', err),
      ),
    );

    unsubscribers.push(
      onSnapshot(
        collection(db, 'payouts'),
        (snap) => {
          mgmtState.payouts = snap.docs
            .map((d) => ({ id: d.id, ...d.data() }))
            .sort((a, b) => {
              const ta = a.createdAt?.toMillis?.() || 0;
              const tb = b.createdAt?.toMillis?.() || 0;
              return tb - ta;
            });
          renderPayouts();
          updateExtraBadges();
        },
        (err) => console.warn('payouts listener:', err),
      ),
    );

    unsubscribers.push(
      onSnapshot(
        collection(db, 'announcements'),
        (snap) => {
          mgmtState.announcements = snap.docs
            .map((d) => ({ id: d.id, ...d.data() }))
            .sort((a, b) => {
              const ta = a.createdAt?.toMillis?.() || 0;
              const tb = b.createdAt?.toMillis?.() || 0;
              return tb - ta;
            });
          renderAnnouncements();
        },
        (err) => console.warn('announcements listener:', err),
      ),
    );

    unsubscribers.push(
      onSnapshot(
        collection(db, 'admins'),
        (snap) => {
          mgmtState.admins = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
          renderAdminTeam();
        },
        (err) => console.warn('admins listener:', err),
      ),
    );
  }

  function updateExtraBadges() {
    const customers = state.users.filter(
      (u) => !u.accountType || u.accountType === 'cliente',
    );
    if ($('badge-accounts')) $('badge-accounts').textContent = state.users.length;
    if ($('badge-customers')) $('badge-customers').textContent = customers.length;
    if ($('badge-coupons')) {
      $('badge-coupons').textContent = mgmtState.coupons.filter((c) => c.active).length;
    }
    if ($('badge-payouts')) {
      $('badge-payouts').textContent = [...mgmtState.payouts, ...mgmtState.payoutRequests]
        .filter(p => p.status === 'pendente' || p.status === 'aprovado').length;
    }
    if ($('badge-feedback')) {
      $('badge-feedback').textContent = state.orders.filter(
        (o) => typeof o.rating === 'number' && o.rating > 0,
      ).length;
    }
  }

  // ============================================================
  // 1. Platform Config (Tarifas, Taxas, Manutenção & Banner)
  // ============================================================
  function computePartyFee(base, mode, pct, fixed, capAtBase = false) {
    let fee = 0;
    if (mode === 'free') {
      fee = 0;
    } else if (mode === 'fixed') {
      fee = Math.max(0, Number(fixed || 0));
    } else if (mode === 'percent_plus_fixed') {
      fee = base * (Math.max(0, Number(pct || 0)) / 100) + Math.max(0, Number(fixed || 0));
    } else {
      fee = base * (Math.max(0, Number(pct || 0)) / 100);
    }
    if (capAtBase) fee = Math.min(base, fee);
    return Math.round(fee * 100) / 100;
  }

  function syncModalityInputs() {
    [
      ['cfg-mode-customer', 'cfg-fee-customer', 'cfg-fixed-customer'],
      ['cfg-mode-restaurant', 'cfg-fee-restaurant', 'cfg-fixed-restaurant'],
      ['cfg-mode-courier', 'cfg-fee-courier', 'cfg-fixed-courier'],
      ['cfg-mode-customer-pt', 'cfg-fee-customer-pt', 'cfg-fixed-customer-pt'],
      ['cfg-mode-restaurant-pt', 'cfg-fee-restaurant-pt', 'cfg-fixed-restaurant-pt'],
      ['cfg-mode-courier-pt', 'cfg-fee-courier-pt', 'cfg-fixed-courier-pt'],
    ].forEach(([modeId, pctId, fixId]) => {
      const mode = $(modeId)?.value || 'percent';
      const pctEl = $(pctId);
      const fixEl = $(fixId);
      if (pctEl) pctEl.disabled = mode === 'fixed' || mode === 'free';
      if (fixEl) fixEl.disabled = mode === 'percent' || mode === 'free';
    });
  }

  function populateTariffs() {
    baseline = latest;
    const c = mgmtState.config;
    const values = {
      ...defaults,
      ...c,
      customerFeeModePt: c.customerFeeModePt ?? c.customerFeeMode ?? defaults.customerFeeModePt,
      customerFeePercentPt: c.customerFeePercentPt ?? c.customerFeePercent ?? defaults.customerFeePercentPt,
      customerFeeFixedPt: c.customerFeeFixedPt ?? c.customerFeeFixed ?? defaults.customerFeeFixedPt,
      restaurantFeeModePt: c.restaurantFeeModePt ?? c.restaurantFeeMode ?? defaults.restaurantFeeModePt,
      restaurantFeePercentPt: c.restaurantFeePercentPt ?? c.restaurantFeePercent ?? defaults.restaurantFeePercentPt,
      restaurantFeeFixedPt: c.restaurantFeeFixedPt ?? c.restaurantFeeFixed ?? defaults.restaurantFeeFixedPt,
      courierFeeModePt: c.courierFeeModePt ?? c.courierFeeMode ?? defaults.courierFeeModePt,
      courierFeePercentPt: c.courierFeePercentPt ?? c.courierFeePercent ?? defaults.courierFeePercentPt,
      courierFeeFixedPt: c.courierFeeFixedPt ?? c.courierFeeFixed ?? defaults.courierFeeFixedPt,
      baseDeliveryFeePt: c.baseDeliveryFeePt ?? defaults.baseDeliveryFeePt,
      perKmFeePt: c.perKmFeePt ?? defaults.perKmFeePt,
      minDeliveryFeePt: c.minDeliveryFeePt ?? defaults.minDeliveryFeePt,
      minOrderValuePt: c.minOrderValuePt ?? c.minOrderValue ?? defaults.minOrderValuePt,
      maxDeliveryKmPt: c.maxDeliveryKmPt ?? defaults.maxDeliveryKmPt,
      surgeMultiplierPt: c.surgeMultiplierPt ?? defaults.surgeMultiplierPt,
      surgeLabelPt: c.surgeLabelPt ?? defaults.surgeLabelPt,
      plusFreeDeliveryMaxKmPt: c.plusFreeDeliveryMaxKmPt ?? c.plusFreeDeliveryMaxKm ?? defaults.plusFreeDeliveryMaxKmPt,
    };
    for (const [key, id] of Object.entries(tariffFields)) {
      const field = $('cfg-' + id);
      if (!field) continue;
      if (field.type === 'checkbox') field.checked = Boolean(values[key]);
      else field.value = values[key] ?? '';
    }
    editing = false;
    $('tariff-reload').hidden = true;
    updatePricingPreview();
    tariffStatus('Configurações sincronizadas');
  }

  function populateConfigForms() {
    const c = mgmtState.config;
    if ($('cfg-hero-badge')) $('cfg-hero-badge').value = c.heroBadge || '';
    if ($('cfg-hero-title')) $('cfg-hero-title').value = c.heroTitle || '';
    if ($('cfg-hero-subtitle')) $('cfg-hero-subtitle').value = c.heroSubtitle || '';
    if ($('cfg-show-hero-banner')) {
      $('cfg-show-hero-banner').checked = c.showHeroBanner === true;
    }
    if ($('cfg-show-partner-banner')) {
      $('cfg-show-partner-banner').checked = c.showPartnerBanner === true;
    }
    if ($('cfg-show-motoboy-banner')) {
      $('cfg-show-motoboy-banner').checked = c.showMotoboyBanner === true;
    }
  }

  function updatePricingPreview() {
    const box = $('cfg-preview-box');
    if (!box) return;
    syncModalityInputs();
    for (const id of ['cfg-plus-price-pt', 'cfg-plus-price-br']) {
      if ($(id)) $(id).min = $('cfg-plus-enabled')?.checked ? '1' : '0';
    }
    const km = Math.max(0.5, Number($('cfg-sim-km')?.value ?? 3.5));
    const sub = Math.max(0, Number($('cfg-sim-subtotal')?.value ?? 50));
    const tip = Math.max(0, Number($('cfg-sim-tip')?.value ?? 0));
    const kmLabel = $('cfg-sim-km-label');
    if (kmLabel) kmLabel.textContent = `${km.toFixed(1).replace('.', ',')} km`;

    box.innerHTML = ['BR', 'PT'].map(country => {
      const s = country === 'PT' ? '-pt' : '';
      const num = id => Number($('cfg-' + id + s)?.value ?? 0);
      const str = id => $('cfg-' + id + s)?.value || 'percent';

      const baseFee = num('base-fee');
      const perKm = num('per-km');
      const minDel = num('min-delivery');
      const maxKm = num('max-km');
      const surge = Math.max(1, num('surge-mult') || 1);

      const cMode = str('mode-customer');
      const cFee = num('fee-customer');
      const cFix = num('fixed-customer');

      const rMode = str('mode-restaurant');
      const rFee = num('fee-restaurant');
      const rFix = num('fixed-restaurant');

      const mMode = str('mode-courier');
      const mFee = num('fee-courier');
      const mFix = num('fixed-courier');

      const raw = (baseFee + km * perKm) * surge;
      const delivery = Math.round(Math.max(minDel, raw) * 100) / 100;
      const custTax = computePartyFee(sub + delivery, cMode, cFee, cFix);
      const restTax = computePartyFee(sub, rMode, rFee, rFix, true);
      const courTax = computePartyFee(delivery, mMode, mFee, mFix, true);
      const courierNet = Math.round((Math.max(0, delivery - courTax) + tip) * 100) / 100;
      const storeNet = Math.round(Math.max(0, sub - restTax) * 100) / 100;
      const platformRev = Math.round((custTax + restTax + courTax) * 100) / 100;
      const clientTotal = Math.round((sub + delivery + custTax + tip) * 100) / 100;
      const outOfRadius = km > maxKm;
      const price = amount => formatPrice(amount, country);
      const flagClass = country === 'PT' ? 'country-pt' : 'country-br';
      const title = country === 'PT' ? 'Portugal (€)' : 'Brasil (R$)';
      const courierLabel = country === 'PT' ? 'Estafeta recebe líquido' : 'Motoboy recebe líquido';

      return `
        <div class="tariff-sim-card ${outOfRadius ? 'out-of-radius' : ''}">
          <div class="tariff-sim-head">
            <span class="country-chip ${flagClass}">${country}</span>
            <strong>${title}</strong>
            ${surge > 1 ? `<span class="sim-surge-badge">${surge.toFixed(2)}x</span>` : ''}
            ${outOfRadius ? `<span class="sim-warn-badge">Acima do raio (${maxKm} km)</span>` : ''}
          </div>
          <div class="tariff-sim-highlight">
            <span>${courierLabel}</span>
            <strong>${price(courierNet)}</strong>
            <small>Frete ${price(delivery)} − Taxa ${price(courTax)}${tip > 0 ? ` + Gorjeta ${price(tip)}` : ''}</small>
          </div>
          <div class="tariff-sim-rows">
            <div><span>Frete bruto (${km.toFixed(1)} km)</span><strong>${price(delivery)}</strong></div>
            <div><span>Total pago pelo cliente</span><strong>${price(clientTotal)}</strong></div>
            <div><span>Loja recebe líquido</span><strong>${price(storeNet)}</strong></div>
            <div><span>Receita da plataforma</span><strong>${price(platformRev)}</strong></div>
          </div>
        </div>
      `;
    }).join('');
  }

  async function savePlatformConfig(partialPayload, logAction, expected) {
    const ref = doc(db, 'platform_config', 'default');
    const payload = {
      ...partialPayload,
      updatedAt: serverTimestamp(),
      updatedBy: state.user.email || state.user.uid,
    };
    if (expected) {
      await runTransaction(db, async tx => {
        const current = (await tx.get(ref)).data() ?? {};
        if (Object.keys(tariffFields).some(key => current[key] !== expected[key])) {
          throw new Error('tariff-conflict');
        }
        tx.set(ref, payload, { merge: true });
      });
    } else {
      await setDoc(ref, payload, { merge: true });
    }
    void writeAuditLog({
      action: logAction,
      targetType: 'config',
      targetId: 'default',
      targetName: 'Configuração da Plataforma',
      reason: payload.maintenanceMode ? 'Modo manutenção ATIVADO' : '',
    });
  }

  const header = document.querySelector('.topbar');
  new ResizeObserver(() => {
    tariffForm.style.setProperty('--tariff-header', header.offsetHeight + 'px');
  }).observe(header);

  tariffForm.addEventListener('input', (e) => {
    const isSimControl = e.target?.id?.startsWith('cfg-sim-');
    updatePricingPreview();
    if (!isSimControl) {
      editing = true;
      tariffStatus('Alterações pendentes');
    }
  });
  tariffForm.addEventListener('invalid', (e) => {
    const panel = e.target?.closest?.('[data-country-panel]');
    if (panel && panel.hidden) {
      switchTariffCountry(panel.dataset.countryPanel);
    }
    tariffStatus('Revise o campo destacado antes de salvar.', true);
  }, true);
  $('tariff-reload').addEventListener('click', () => {
    if (confirm('Descartar as alterações e carregar os valores atuais?')) populateTariffs();
  });
  tariffForm.addEventListener('submit', async event => {
    event.preventDefault();
    if (saving || !loaded || !state.user || !tariffForm.reportValidity()) return;
    const payload = {};
    for (const [key, id] of Object.entries(tariffFields)) {
      const field = $('cfg-' + id);
      if (field.disabled) continue;
      if (field.type === 'checkbox') payload[key] = field.checked;
      else if (field.type === 'number') payload[key] = field.valueAsNumber;
      else payload[key] = field.value.trim();
    }
    if (payload.maintenanceMode && !baseline.maintenanceMode &&
        !confirm('Ativar a manutenção e interromper novos pedidos nos dois países?')) return;
    editing = true;
    saving = true;
    tariffForm.inert = true;
    tariffStatus('Salvando tarifas…');
    try {
      await savePlatformConfig(payload, 'Atualizou tarifas e operação da plataforma', baseline);
      editing = false;
      // A confirmação da transação pode chegar antes do listener local.
      if (latest === baseline) {
        latest = { ...latest, ...payload };
        mgmtState.config = { ...defaults, ...latest };
      }
      populateTariffs();
      $('tariff-reload').hidden = true;
      showToast('Tarifas salvas para Brasil e Portugal.', 'success');
    } catch (err) {
      console.error(err);
      const conflict = err.message === 'tariff-conflict';
      $('tariff-reload').hidden = !conflict;
      const message = conflict
        ? 'As tarifas foram alteradas por outro gestor. Recarregue para revisar.'
        : 'Falha ao salvar. Verifique a conexão e as permissões e tente novamente.';
      tariffStatus(message, true);
      showToast(message, 'error');
    } finally {
      saving = false;
      tariffForm.inert = false;
      if (!editing && loaded) tariffStatus('Tarifas salvas');
      else tariffForm.querySelectorAll('[type="submit"]').forEach(button => {
        button.disabled = !loaded;
      });
    }
  });

  function renderBannerFeaturedPicker() {
    const wrap = $('featured-stores-picker');
    if (!wrap) return;
    const selected = new Set(mgmtState.config.featuredRestaurantIds || []);
    const activeStores = state.restaurants.filter(
      (r) => (r.approvalStatus || 'aprovado') === 'aprovado',
    );
    if (activeStores.length === 0) {
      wrap.innerHTML = '<span style="font-size:12px;color:#666a73;">Nenhum estabelecimento ativo cadastrado.</span>';
      return;
    }
    wrap.innerHTML = activeStores
      .map(
        (r) => `
      <label class="featured-chip">
        <input type="checkbox" value="${escapeHtml(r.id)}" ${selected.has(r.id) ? 'checked' : ''} />
        <span>${escapeHtml(r.name)}</span>
      </label>
    `,
      )
      .join('');
    populateCouponRestaurantSelect();
  }

  function populateCouponRestaurantSelect() {
    const sel = $('coupon-restaurant');
    if (!sel) return;
    const prev = sel.value;
    const stores = (state.restaurants || []).filter((r) => r.ownerId);
    sel.innerHTML =
      '<option value="">Selecione um estabelecimento…</option>' +
      stores
        .map(
          (r) =>
            `<option value="${escapeHtml(r.id)}">${escapeHtml(r.name)} (${escapeHtml(r.countryCode || 'BR')})</option>`,
        )
        .join('');
    if (prev && stores.some((r) => r.id === prev)) sel.value = prev;
  }

  function syncCouponFundedUI() {
    const fundedBy = $('coupon-funded')?.value || 'plataforma';
    const isStore = fundedBy === 'restaurante';
    const group = $('coupon-restaurant-group');
    const sel = $('coupon-restaurant');
    const typeEl = $('coupon-type');
    if (group) group.hidden = !isStore;
    if (sel) sel.required = isStore;
    if (isStore) {
      populateCouponRestaurantSelect();
      if (typeEl && typeEl.value === 'free_shipping') {
        typeEl.value = 'percent';
      }
    }
  }

  $('coupon-funded')?.addEventListener('change', syncCouponFundedUI);
  syncCouponFundedUI();

  $('banner-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    try {
      const checkedIds = Array.from(
        $('featured-stores-picker').querySelectorAll('input[type="checkbox"]:checked'),
      ).map((el) => el.value);
      await savePlatformConfig(
        {
          heroBadge: $('cfg-hero-badge').value.trim(),
          heroTitle: $('cfg-hero-title').value.trim(),
          heroSubtitle: $('cfg-hero-subtitle').value.trim(),
          featuredRestaurantIds: checkedIds,
          showHeroBanner: Boolean($('cfg-show-hero-banner')?.checked),
          showPartnerBanner: Boolean($('cfg-show-partner-banner')?.checked),
          showMotoboyBanner: Boolean($('cfg-show-motoboy-banner')?.checked),
        },
        'Atualizou banners promocionais e destaques da Home',
      );
      showToast('Banners promocionais e destaques atualizados no app!', 'success');
    } catch (err) {
      console.error(err);
      showToast('Erro ao salvar banner e destaques.', 'error');
    }
  });

  $('cfg-show-hero-banner')?.addEventListener('change', async (e) => {
    const show = Boolean(e.target.checked);
    try {
      await savePlatformConfig(
        { showHeroBanner: show },
        show ? 'Ativou Banner Promocional da Home' : 'Ocultou Banner Promocional da Home',
      );
      showToast(
        show ? 'Banner promocional ATIVADO no app!' : 'Banner promocional OCULTADO no app!',
        'success',
      );
    } catch (err) {
      console.error(err);
      showToast('Erro ao atualizar visibilidade do banner.', 'error');
    }
  });

  $('cfg-show-partner-banner')?.addEventListener('change', async (e) => {
    const show = Boolean(e.target.checked);
    try {
      await savePlatformConfig(
        { showPartnerBanner: show },
        show ? 'Ativou card Tem uma loja ou restaurante' : 'Ocultou card Tem uma loja ou restaurante',
      );
      showToast(
        show
          ? 'Card "Tem uma loja ou restaurante?" ATIVADO no app!'
          : 'Card "Tem uma loja ou restaurante?" OCULTADO no app!',
        'success',
      );
    } catch (err) {
      console.error(err);
      showToast('Erro ao atualizar visibilidade do card.', 'error');
    }
  });

  $('cfg-show-motoboy-banner')?.addEventListener('change', async (e) => {
    const show = Boolean(e.target.checked);
    try {
      await savePlatformConfig(
        { showMotoboyBanner: show },
        show ? 'Ativou card Seja um Motoboy Parceiro' : 'Ocultou card Seja um Motoboy Parceiro',
      );
      showToast(
        show
          ? 'Card "Seja um Motoboy Parceiro" ATIVADO no app!'
          : 'Card "Seja um Motoboy Parceiro" OCULTADO no app!',
        'success',
      );
    } catch (err) {
      console.error(err);
      showToast('Erro ao atualizar visibilidade do card.', 'error');
    }
  });

  // ============================================================
  // 2. Coupons CRUD
  // ============================================================
  $('coupon-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const code = $('coupon-code').value.trim().toUpperCase().replace(/[^A-Z0-9_-]/g, '');
    if (code.length < 2) {
      showToast('Informe um código válido (mínimo 2 letras/números).', 'error');
      return;
    }
    const type = $('coupon-type').value;
    const value = type === 'free_shipping' ? 0 : Number($('coupon-value').value || 0);
    const minOrderValue = Number($('coupon-min').value || 0);
    const maxUses = Math.max(0, Math.floor(Number($('coupon-max-uses').value || 0)));
    const fundedBy = $('coupon-funded').value;
    const desc = $('coupon-desc').value.trim();
    const expStr = $('coupon-expires').value;
    const expiresAt = expStr ? Timestamp.fromDate(new Date(`${expStr}T23:59:59`)) : null;

    if (type === 'percent' && (value <= 0 || value > 100)) {
      showToast('Para cupom percentual, informe um valor entre 1% e 100%.', 'error');
      return;
    }
    if (type === 'fixed' && value <= 0) {
      showToast('Para cupom de valor fixo, informe um valor maior que zero.', 'error');
      return;
    }

    const couponPayload = {
      code,
      description: desc,
      type,
      value,
      minOrderValue,
      maxUses,
      usedCount: 0,
      active: true,
      fundedBy,
      expiresAt,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    };

    if (fundedBy === 'restaurante') {
      if (type === 'free_shipping') {
        showToast('Cupom subsidiado pelo estabelecimento deve ser Percentual ou Valor fixo.', 'error');
        return;
      }
      const restaurantId = $('coupon-restaurant')?.value || '';
      const store = (state.restaurants || []).find((r) => r.id === restaurantId);
      if (!store || !store.ownerId) {
        showToast('Selecione o estabelecimento patrocinador do cupom.', 'error');
        return;
      }
      couponPayload.restaurantId = store.id;
      couponPayload.ownerId = store.ownerId;
    }

    try {
      await setDoc(doc(db, 'coupons', code), couponPayload);
      await writeAuditLog({
        action: 'Criou cupom promocional',
        targetType: 'cupom',
        targetId: code,
        targetName: code,
      });
      $('coupon-form').reset();
      syncCouponFundedUI();
      showToast(`Cupom ${code} publicado no aplicativo!`, 'success');
    } catch (err) {
      console.error(err);
      showToast('Erro ao criar cupom.', 'error');
    }
  });

  function renderCoupons() {
    const container = $('coupons-container');
    if (!container) return;
    if (mgmtState.coupons.length === 0) {
      container.innerHTML = `
        <div class="empty-state">
          <strong>Nenhum cupom criado ainda</strong>
          Crie cupons acima para aparecerem instantaneamente no checkout dos clientes.
        </div>
      `;
      return;
    }

    container.innerHTML = mgmtState.coupons
      .map((c) => {
        const benefit =
          c.type === 'percent'
            ? `${Number(c.value || 0)}% OFF`
            : c.type === 'free_shipping'
              ? 'Frete Grátis'
              : `${formatPrice(c.value)} OFF`;
        const used = Number(c.usedCount || 0);
        const max = Number(c.maxUses || 0);
        const pct = max > 0 ? Math.min(100, Math.round((used / max) * 100)) : 0;

        return `
        <article class="entity-card">
          <div class="entity-head">
            <div class="entity-avatar">${gIcon('local_offer', 'avatar-icon')}</div>
            <div class="entity-title-wrap">
              <div class="entity-title">${escapeHtml(c.code)} • ${escapeHtml(benefit)}</div>
              <div class="entity-sub">${escapeHtml(c.description || 'Cupom promocional TrazAi')}</div>
              <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;">
                <span class="status-badge ${c.active ? 'status-aprovado' : 'status-suspenso'}">
                  ${c.active ? 'Ativo' : 'Pausado'}
                </span>
                <span class="role-chip">${c.fundedBy === 'restaurante' ? 'Subsídio Loja' : 'Subsídio Plataforma'}</span>
              </div>
            </div>
          </div>

          <div class="entity-details">
            <div class="detail-line">
              <span class="detail-label">Pedido mínimo</span>
              <span class="detail-value">${c.minOrderValue > 0 ? formatPrice(c.minOrderValue) : 'Sem mínimo'}</span>
            </div>
            <div class="detail-line">
              <span class="detail-label">Utilizações</span>
              <span class="detail-value">${used}${max > 0 ? ` / ${max}` : ' (ilimitado)'}</span>
            </div>
            ${
              c.expiresAt
                ? `<div class="detail-line"><span class="detail-label">Validade</span><span class="detail-value">${formatDate(c.expiresAt)}</span></div>`
                : ''
            }
            ${
              max > 0
                ? `<div class="usage-track"><div class="usage-fill" style="width:${pct}%;"></div></div>`
                : ''
            }
          </div>

          <div class="card-actions">
            <button class="btn ${c.active ? 'btn-warning' : 'btn-success'} btn-sm" data-toggle-coupon="${escapeHtml(c.id)}" type="button">
              ${gIcon(c.active ? 'pause_circle' : 'play_circle')} ${c.active ? 'Pausar' : 'Ativar'}
            </button>
            <button class="btn btn-danger-outline btn-sm" data-delete-coupon="${escapeHtml(c.id)}" type="button">
              ${gIcon('delete')} Excluir
            </button>
          </div>
        </article>
      `;
      })
      .join('');

    container.querySelectorAll('[data-toggle-coupon]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const coupon = mgmtState.coupons.find((x) => x.id === btn.dataset.toggleCoupon);
        if (!coupon) return;
        try {
          await updateDoc(doc(db, 'coupons', coupon.id), {
            active: !coupon.active,
            updatedAt: serverTimestamp(),
          });
          showToast(`Cupom ${coupon.code} ${!coupon.active ? 'ativado' : 'pausado'}.`, 'success');
        } catch (err) {
          console.error(err);
          showToast('Erro ao atualizar cupom.', 'error');
        }
      });
    });

    container.querySelectorAll('[data-delete-coupon]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const coupon = mgmtState.coupons.find((x) => x.id === btn.dataset.deleteCoupon);
        if (!coupon) return;
        openActionModal({
          title: `Excluir cupom ${coupon.code}?`,
          description: 'O cupom deixará de estar disponível imediatamente.',
          confirmLabel: 'Excluir cupom',
          confirmClass: 'btn-danger',
          onConfirm: async () => {
            await deleteDoc(doc(db, 'coupons', coupon.id));
            await writeAuditLog({
              action: 'Excluiu cupom promocional',
              targetType: 'cupom',
              targetId: coupon.id,
              targetName: coupon.code,
            });
            showToast(`Cupom ${coupon.code} excluído.`, 'success');
          },
        });
      });
    });
  }

  // ============================================================
  // 3. Customers & Antifraud
  // ============================================================
  $('customer-filters')?.querySelectorAll('.pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      mgmtState.customerFilter = pill.dataset.filter;
      $('customer-filters')
        .querySelectorAll('.pill')
        .forEach((p) => p.classList.toggle('active', p === pill));
      renderCustomers();
    });
  });

  $('customer-search')?.addEventListener('input', (e) => {
    mgmtState.customerSearch = e.target.value.trim().toLowerCase();
    renderCustomers();
  });

  function renderCustomers() {
    const container = $('customers-container');
    if (!container) return;

    const customers = state.users
      .filter((u) => !u.accountType || u.accountType === 'cliente')
      .map((u) => {
        const orders = state.orders.filter((o) => o.customerId === u.id);
        const cancelled = orders.filter((o) => o.status === 'cancelado').length;
        const spent = orders
          .filter((o) => o.status !== 'cancelado' && o.status !== 'recusado')
          .reduce((sum, o) => sum + Number(o.total || 0), 0);
        const cancelRate = orders.length > 0 ? cancelled / orders.length : 0;
        const risk =
          cancelled >= 3 || (orders.length >= 2 && cancelRate >= 0.4)
            ? 'high'
            : cancelled >= 1
              ? 'med'
              : 'low';
        return { ...u, _ordersCount: orders.length, _cancelled: cancelled, _spent: spent, _risk: risk };
      })
      .filter((c) => {
        const status = c.approvalStatus || 'aprovado';
        if (mgmtState.customerFilter === 'ativos' && status !== 'aprovado') return false;
        if (mgmtState.customerFilter === 'suspensos' && status !== 'suspenso') return false;
        if (mgmtState.customerFilter === 'risco' && c._risk !== 'high') return false;
        if (mgmtState.customerSearch) {
          const hay = `${c.name || ''} ${c.email || ''} ${c.phone || ''}`.toLowerCase();
          if (!hay.includes(mgmtState.customerSearch)) return false;
        }
        return true;
      });

    if (customers.length === 0) {
      container.innerHTML = `
        <div class="empty-state">
          <strong>Nenhum cliente encontrado</strong>
          Ajuste os filtros acima para visualizar outros clientes.
        </div>
      `;
      return;
    }

    container.innerHTML = customers
      .map((c) => {
        const status = c.approvalStatus || 'aprovado';
        const riskLabel =
          c._risk === 'high' ? 'Alto Risco' : c._risk === 'med' ? 'Atenção' : 'Baixo Risco';
        return `
        <article class="entity-card">
          <div class="entity-head">
            <div class="entity-avatar">
              ${c.photoUrl ? `<img src="${escapeHtml(c.photoUrl)}" alt="" />` : gIcon('person', 'avatar-icon')}
            </div>
            <div class="entity-title-wrap">
              <div class="entity-title">${escapeHtml(c.name || 'Cliente')}</div>
              <div class="entity-sub">${escapeHtml(c.email || 'Sem e-mail')}</div>
              <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;">
                <span class="status-badge status-${escapeHtml(status)}">${escapeHtml(statusLabel(status))}</span>
                <span class="risk-badge risk-${c._risk}">${gIcon('shield', 'chip-icon')} ${riskLabel}</span>
              </div>
            </div>
          </div>

          <div class="entity-details">
            <div class="detail-line">
              <span class="detail-label">Pedidos realizados</span>
              <span class="detail-value">${c._ordersCount} (${c._cancelled} cancelado(s))</span>
            </div>
            <div class="detail-line">
              <span class="detail-label">Total gasto</span>
              <span class="detail-value" style="color:#16a34a;">${formatPrice(c._spent)}</span>
            </div>
            <div class="detail-line">
              <span class="detail-label">Telefone</span>
              <span class="detail-value">${escapeHtml(c.phone || 'Não informado')}</span>
            </div>
          </div>

          ${
            c.approvalReason
              ? `<div class="reason-box"><strong>Motivo bloqueio:</strong> ${escapeHtml(c.approvalReason)}</div>`
              : ''
          }

          <div class="card-actions">
            ${
              status === 'suspenso'
                ? `<button class="btn btn-success btn-sm" data-cust-activate="${escapeHtml(c.id)}" type="button">${gIcon('check_circle')} Reativar cliente</button>`
                : `<button class="btn btn-warning btn-sm" data-cust-suspend="${escapeHtml(c.id)}" type="button">${gIcon('block')} Suspender cliente</button>`
            }
          </div>
        </article>
      `;
      })
      .join('');

    container.querySelectorAll('[data-cust-suspend]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const u = state.users.find((x) => x.id === btn.dataset.custSuspend);
        if (!u) return;
        openActionModal({
          title: 'Suspender conta de cliente',
          description: `A conta de ${u.name || u.email} será bloqueada imediatamente no aplicativo.`,
          confirmLabel: 'Suspender cliente',
          confirmClass: 'btn-warning',
          requireReason: true,
          presets: [
            'Suspeita de fraude ou abuso de cancelamentos',
            'Violação dos termos de uso da plataforma',
            'Bloqueio preventivo a pedido do SAC',
          ],
          onConfirm: (reason) => updatePartnerApproval(u, 'suspenso', reason),
        });
      });
    });

    container.querySelectorAll('[data-cust-activate]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const u = state.users.find((x) => x.id === btn.dataset.custActivate);
        if (!u) return;
        openActionModal({
          title: 'Reativar cliente?',
          description: `${u.name || u.email} poderá fazer pedidos normalmente no aplicativo.`,
          confirmLabel: 'Reativar conta',
          confirmClass: 'btn-success',
          onConfirm: () => updatePartnerApproval(u, 'aprovado', ''),
        });
      });
    });
  }

  // ============================================================
  // 3B. Registered Accounts (Master CRUD: Edit, Suspend, Delete)
  // ============================================================
  const fns = getFunctions(db.app, 'southamerica-east1');
  const manageAccountFn = httpsCallable(fns, 'manageRegisteredAccount');
  const getAdminSessionFn = httpsCallable(fns, 'getAdminSession');

  async function refreshAdminSession() {
    if (!state.user) {
      mgmtState.adminSession = { authorized: false, isMaster: false, role: 'none' };
      return;
    }
    try {
      const res = await getAdminSessionFn({});
      const data = res?.data || {};
      mgmtState.adminSession = {
        authorized: Boolean(data.authorized),
        isMaster: Boolean(data.isMaster),
        role: String(data.role || 'none'),
      };
      // Atualiza token local se Custom Claims foram sincronizadas
      await state.user.getIdToken(true).catch(() => {});
      renderAccounts();
    } catch (err) {
      console.warn('getAdminSession:', err);
    }
  }

  function isCurrentUserMaster() {
    if (mgmtState.adminSession?.isMaster) return true;
    const user = state.user;
    if (!user) return false;
    const email = String(user.email || '').trim().toLowerCase();
    const adminRec = mgmtState.admins.find(
      (a) => a.id === user.uid || String(a.email || '').trim().toLowerCase() === email,
    );
    return Boolean(adminRec && adminRec.active !== false && adminRec.role === 'super_admin');
  }

  function isAccountMaster(u) {
    const adminRec = mgmtState.admins.find((a) => a.id === u.id);
    return Boolean(adminRec && adminRec.active !== false && adminRec.role === 'super_admin');
  }

  function maskSensitive(raw, kind = 'phone') {
    const v = String(raw || '').trim();
    if (!v) return 'Não informado';
    if (kind === 'phone') {
      const d = v.replace(/\D/g, '');
      if (d.length < 6) return '****';
      return `${d.slice(0, 2)}*****${d.slice(-4)}`;
    }
    if (kind === 'doc') {
      const d = v.replace(/\D/g, '');
      if (d.length <= 4) return '****';
      return `***.***.${d.slice(-5, -2)}-${d.slice(-2)}`;
    }
    if (v.length <= 6) return '****';
    return `${v.slice(0, 3)}****${v.slice(-3)}`;
  }

  $('accounts-filters')?.addEventListener('click', (e) => {
    const btn = e.target.closest('[data-filter]');
    if (!btn) return;
    $('accounts-filters')
      .querySelectorAll('[data-filter]')
      .forEach((b) => b.classList.toggle('active', b === btn));
    mgmtState.accountFilter = btn.dataset.filter;
    renderAccounts();
  });

  $('accounts-search')?.addEventListener('input', (e) => {
    mgmtState.accountSearch = e.target.value.trim().toLowerCase();
    renderAccounts();
  });

  const editDialog = $('account-edit-dialog');
  const editForm = $('account-edit-form');

  function syncEditCourierFields() {
    const isCourier = $('edit-acc-type')?.value === 'motoboy';
    const row = $('edit-acc-courier-fields');
    if (row) row.hidden = !isCourier;
  }

  $('edit-acc-type')?.addEventListener('change', syncEditCourierFields);
  $('account-edit-close')?.addEventListener('click', () => editDialog?.close());
  $('account-edit-cancel')?.addEventListener('click', () => editDialog?.close());

  function getAccountAdminRole(u) {
    const adminRec = mgmtState.admins.find((a) => a.id === u.id && a.active !== false);
    return adminRec?.role || 'none';
  }

  function isAccountRootMaster(u) {
    const email = String(u.email || '').trim().toLowerCase();
    return email === '582jeffersons@gmail.com' || email === 'admin@saborja.com';
  }

  function openAccountEditModal(u) {
    if (!editDialog || !editForm) return;
    $('edit-acc-uid').value = u.id;
    $('account-edit-sub').textContent = `UID: ${u.id}`;
    $('edit-acc-name').value = u.name || '';
    $('edit-acc-email').value = u.email || '';
    $('edit-acc-phone').value = u.phone || '';
    $('edit-acc-type').value =
      u.accountType === 'motoboy' || u.accountType === 'restaurante'
        ? u.accountType
        : 'cliente';
    $('edit-acc-country').value =
      String(u.countryCode || 'BR').toUpperCase() === 'PT' ? 'PT' : 'BR';
    $('edit-acc-status').value = u.approvalStatus || 'aprovado';
    if ($('edit-acc-admin-role')) {
      $('edit-acc-admin-role').value = getAccountAdminRole(u);
    }
    $('edit-acc-reason').value = u.approvalReason || '';
    $('edit-acc-vehicle').value = u.vehicle || '';
    $('edit-acc-plate').value = u.vehiclePlate || '';
    syncEditCourierFields();
    editDialog.showModal();
  }

  editForm?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const submitBtn = $('account-edit-submit');
    if (submitBtn) submitBtn.disabled = true;
    try {
      const targetUid = $('edit-acc-uid').value.trim();
      const accountType = $('edit-acc-type').value;
      const payload = {
        action: 'update',
        targetUid,
        name: $('edit-acc-name').value.trim(),
        email: $('edit-acc-email').value.trim(),
        phone: $('edit-acc-phone').value.trim(),
        accountType,
        countryCode: $('edit-acc-country').value,
        approvalStatus: $('edit-acc-status').value,
        approvalReason: $('edit-acc-reason').value.trim(),
        adminRole: $('edit-acc-admin-role')?.value || 'none',
      };
      if (accountType === 'motoboy') {
        payload.vehicle = $('edit-acc-vehicle').value.trim();
        payload.vehiclePlate = $('edit-acc-plate').value.trim();
      }
      await manageAccountFn(payload);
      editDialog?.close();
      showToast('Conta e permissões atualizadas com sucesso!', 'success');
    } catch (err) {
      console.error(err);
      showToast(err?.message || 'Erro ao modificar conta.', 'error');
    } finally {
      if (submitBtn) submitBtn.disabled = false;
    }
  });

  function renderAccounts() {
    const container = $('accounts-container');
    const summaryBar = $('accounts-summary-bar');
    if (!container) return;

    const isMaster = isCurrentUserMaster();
    const allUsers = state.users || [];
    const totalClientes = allUsers.filter((u) => !u.accountType || u.accountType === 'cliente').length;
    const totalMotoboys = allUsers.filter((u) => u.accountType === 'motoboy').length;
    const totalLojas = allUsers.filter((u) => u.accountType === 'restaurante').length;
    const totalSuspensos = allUsers.filter((u) => (u.approvalStatus || 'aprovado') === 'suspenso').length;

    if (summaryBar) {
      summaryBar.innerHTML = `
        <div class="account-summary-pill"><span>Total de contas</span><strong>${allUsers.length}</strong></div>
        <div class="account-summary-pill"><span>Usuários comuns</span><strong>${totalClientes}</strong></div>
        <div class="account-summary-pill"><span>Motoboys</span><strong>${totalMotoboys}</strong></div>
        <div class="account-summary-pill"><span>Estabelecimentos</span><strong>${totalLojas}</strong></div>
        <div class="account-summary-pill pill-warn"><span>Suspensas</span><strong>${totalSuspensos}</strong></div>
        <div class="account-summary-pill ${isMaster ? 'pill-master' : ''}">
          <span>Seu acesso</span>
          <strong>${isMaster ? 'Master (Controle Total)' : 'Somente Leitura'}</strong>
        </div>
      `;
    }

    const filtered = allUsers
      .filter((u) => {
        const type =
          u.accountType === 'motoboy' || u.accountType === 'restaurante'
            ? u.accountType
            : 'cliente';
        const status = u.approvalStatus || 'aprovado';
        if (mgmtState.accountFilter === 'cliente' && type !== 'cliente') return false;
        if (mgmtState.accountFilter === 'motoboy' && type !== 'motoboy') return false;
        if (mgmtState.accountFilter === 'restaurante' && type !== 'restaurante') return false;
        if (mgmtState.accountFilter === 'suspenso' && status !== 'suspenso') return false;
        if (mgmtState.accountFilter === 'pendente' && status !== 'pendente') return false;
        if (mgmtState.accountSearch) {
          const store = state.restaurants.find((r) => r.ownerId === u.id);
          const hay = `${u.name || ''} ${u.email || ''} ${u.phone || ''} ${u.id} ${u.countryCode || 'BR'} ${store?.name || ''}`.toLowerCase();
          if (!hay.includes(mgmtState.accountSearch)) return false;
        }
        return true;
      })
      .sort((a, b) => (b.createdAt?.toMillis?.() || 0) - (a.createdAt?.toMillis?.() || 0));

    if (filtered.length === 0) {
      container.innerHTML = `
        <div class="empty-state">
          <strong>Nenhuma conta cadastrada encontrada</strong>
          Ajuste os filtros ou o termo de busca acima.
        </div>
      `;
      return;
    }

    const roleMeta = {
      cliente: { label: 'Usuário Comum', icon: 'person', cls: 'role-badge-cliente' },
      motoboy: { label: 'Motoboy', icon: 'two_wheeler', cls: 'role-badge-motoboy' },
      restaurante: { label: 'Estabelecimento', icon: 'storefront', cls: 'role-badge-restaurante' },
    };

    container.innerHTML = filtered
      .map((u) => {
        const type =
          u.accountType === 'motoboy' || u.accountType === 'restaurante'
            ? u.accountType
            : 'cliente';
        const rm = roleMeta[type];
        const status = u.approvalStatus || 'aprovado';
        const cc = String(u.countryCode || 'BR').toUpperCase() === 'PT' ? 'PT' : 'BR';
        const store = type === 'restaurante'
          ? state.restaurants.find((r) => r.ownerId === u.id)
          : null;
        const targetAdminRole = getAccountAdminRole(u);
        const isRootProtected = u.id === state.user?.uid || isAccountRootMaster(u);
        const isProtected = isRootProtected;
        const roleBadgeHtml = isRootProtected || targetAdminRole === 'super_admin'
          ? '<span class="role-chip pill-master">MASTER</span>'
          : targetAdminRole !== 'none'
            ? `<span class="role-chip">${escapeHtml(targetAdminRole.toUpperCase())}</span>`
            : '';

        return `
        <article class="entity-card">
          <div class="entity-head">
            <div class="entity-avatar">
              ${u.photoUrl ? `<img src="${escapeHtml(u.photoUrl)}" alt="" />` : gIcon(rm.icon, 'avatar-icon')}
            </div>
            <div class="entity-title-wrap">
              <div class="entity-title">${escapeHtml(u.name || 'Sem nome')}</div>
              <div class="entity-sub">${escapeHtml(u.email || 'Sem e-mail')}</div>
              <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
                <span class="role-chip ${rm.cls}">${gIcon(rm.icon, 'chip-icon')} ${rm.label}</span>
                <span class="country-chip ${cc === 'PT' ? 'country-pt' : 'country-br'}">${cc}</span>
                <span class="status-badge status-${escapeHtml(status)}">${escapeHtml(statusLabel(status))}</span>
                ${roleBadgeHtml}
              </div>
            </div>
          </div>

          <div class="entity-details">
            <div class="detail-line">
              <span class="detail-label">UID</span>
              <span class="detail-value" style="font-family:monospace;font-size:11.5px;">${escapeHtml(u.id)}</span>
            </div>
            <div class="detail-line">
              <span class="detail-label">Telefone</span>
              <span class="detail-value">
                <span data-masked-val="${escapeHtml(u.id)}">${escapeHtml(maskSensitive(u.phone, 'phone'))}</span>
                ${
                  u.phone
                    ? ` <button class="btn-link-reveal" type="button" data-reveal-uid="${escapeHtml(u.id)}" data-reveal-name="${escapeHtml(u.name || u.email || u.id)}" data-reveal-raw="${escapeHtml(u.phone)}">Revelar</button>`
                    : ''
                }
              </span>
            </div>
            ${
              type === 'motoboy'
                ? `<div class="detail-line">
                    <span class="detail-label">Veículo / Placa</span>
                    <span class="detail-value">${escapeHtml([u.vehicle, u.vehiclePlate].filter(Boolean).join(' • ') || 'Não informado')}</span>
                  </div>`
                : ''
            }
            ${
              type === 'restaurante'
                ? `<div class="detail-line">
                    <span class="detail-label">Loja vinculada</span>
                    <span class="detail-value">${escapeHtml(store?.name || 'Sem loja cadastrada')}</span>
                  </div>`
                : ''
            }
          </div>

          ${
            u.approvalReason
              ? `<div class="reason-box"><strong>Motivo / Obs.:</strong> ${escapeHtml(u.approvalReason)}</div>`
              : ''
          }

          <div class="card-actions">
            ${
              !isMaster
                ? `<span class="master-lock-note">${gIcon('lock', 'chip-icon')} Ações exclusivas do Master</span>`
                : isProtected
                  ? `<span class="master-lock-note">${gIcon('verified_user', 'chip-icon')} Conta Master protegida</span>`
                  : `
                    <button class="btn btn-outline btn-sm" data-acc-edit="${escapeHtml(u.id)}" type="button">${gIcon('edit')} Modificar</button>
                    ${
                      status === 'suspenso'
                        ? `<button class="btn btn-success btn-sm" data-acc-activate="${escapeHtml(u.id)}" type="button">${gIcon('check_circle')} Reativar</button>`
                        : `<button class="btn btn-warning btn-sm" data-acc-suspend="${escapeHtml(u.id)}" type="button">${gIcon('block')} Suspender</button>`
                    }
                    <button class="btn btn-danger btn-sm" data-acc-delete="${escapeHtml(u.id)}" type="button">${gIcon('delete_forever')} Excluir</button>
                  `
            }
          </div>
        </article>
      `;
      })
      .join('');

    container.querySelectorAll('[data-reveal-uid]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const uid = btn.dataset.revealUid;
        const raw = btn.dataset.revealRaw || '';
        const name = btn.dataset.revealName || uid;
        const span = container.querySelector(`[data-masked-val="${CSS.escape(uid)}"]`);
        if (!span) return;
        span.textContent = raw;
        btn.hidden = true;
        void writeAuditLog({
          action: 'Visualizou dado sensível (telefone)',
          targetType: 'usuario',
          targetId: uid,
          targetName: name,
          reason: 'Revelação auditada no painel Admin (30s)',
        });
        setTimeout(() => {
          span.textContent = maskSensitive(raw, 'phone');
          btn.hidden = false;
        }, 30000);
      });
    });

    container.querySelectorAll('[data-acc-edit]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const u = state.users.find((x) => x.id === btn.dataset.accEdit);
        if (u) openAccountEditModal(u);
      });
    });

    container.querySelectorAll('[data-acc-suspend]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const u = state.users.find((x) => x.id === btn.dataset.accSuspend);
        if (!u) return;
        openActionModal({
          title: 'Suspender conta (Master)',
          description: `A conta de ${u.name || u.email} será desativada imediatamente no login (Firebase Auth) e bloqueada no aplicativo.`,
          confirmLabel: 'Suspender conta',
          confirmClass: 'btn-warning',
          requireReason: true,
          presets: [
            'Violação dos termos de uso da plataforma',
            'Suspeita de fraude ou comportamento indevido',
            'Documentação irregular ou pendente',
          ],
          onConfirm: async (reason) => {
            await manageAccountFn({ action: 'suspend', targetUid: u.id, reason });
            showToast(`Conta ${u.name || u.email} suspensa com sucesso.`, 'success');
          },
        });
      });
    });

    container.querySelectorAll('[data-acc-activate]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const u = state.users.find((x) => x.id === btn.dataset.accActivate);
        if (!u) return;
        openActionModal({
          title: 'Reativar conta (Master)?',
          description: `${u.name || u.email} voltará a ter acesso normal no aplicativo.`,
          confirmLabel: 'Reativar conta',
          confirmClass: 'btn-success',
          onConfirm: async () => {
            await manageAccountFn({ action: 'activate', targetUid: u.id });
            showToast(`Conta ${u.name || u.email} reativada!`, 'success');
          },
        });
      });
    });

    container.querySelectorAll('[data-acc-delete]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const u = state.users.find((x) => x.id === btn.dataset.accDelete);
        if (!u) return;
        const extra =
          u.accountType === 'restaurante'
            ? ' A loja e todos os pratos vinculados também serão apagados.'
            : '';
        openActionModal({
          title: 'Excluir conta definitivamente (Master)',
          description: `ATENÇÃO: esta ação é irreversível. A conta de ${u.name || u.email} será removida do Firebase Auth e do banco de dados.${extra}`,
          confirmLabel: 'Excluir definitivamente',
          confirmClass: 'btn-danger',
          requireReason: true,
          presets: [
            'Solicitação de exclusão pelo usuário (LGPD / RGPD)',
            'Conta duplicada ou cadastro de teste',
            'Banimento definitivo por fraude',
          ],
          onConfirm: async (reason) => {
            try {
              await manageAccountFn({ action: 'delete', targetUid: u.id, reason });
              showToast(`Conta ${u.name || u.email} excluída definitivamente (dados anonimizados LGPD/RGPD).`, 'success');
            } catch (err) {
              if (err?.details?.reason === 'reauth_required' || String(err?.message || '').includes('reautenticação')) {
                showToast('Sessão antiga: saia e entre novamente como Master para confirmar a exclusão.', 'error');
              } else {
                showToast(err?.message || 'Erro ao excluir conta.', 'error');
              }
            }
          },
        });
      });
    });
  }

  // ============================================================
  // 4. Live Map + Admin Order Intervention (with OSRM street routes)
  // ============================================================
  function routeGridKey(lat1, lng1, lat2, lng2) {
    const q = (v) => Math.round(v * 1600);
    return `${q(lat1)},${q(lng1)}->${q(lat2)},${q(lng2)}`;
  }

  function getAdminMapboxToken() {
    try {
      const winTok = typeof window.TRAZAI_MAPBOX_TOKEN === 'string' ? window.TRAZAI_MAPBOX_TOKEN.trim() : '';
      if (winTok.startsWith('pk.') && winTok.length > 20) return winTok;
      const lsTok = (localStorage.getItem('trazai_mapbox_token') || '').trim();
      if (lsTok.startsWith('pk.') && lsTok.length > 20) return lsTok;
    } catch (_) {}
    return '';
  }

  async function fetchOsrmStreetRoute(lat1, lng1, lat2, lng2) {
    const key = routeGridKey(lat1, lng1, lat2, lng2);
    const cached = mgmtState.routeCache.get(key);
    if (cached && Date.now() - cached.ts < 120000) {
      return cached.data;
    }

    try {
      const coordsPair = `${lng1.toFixed(6)},${lat1.toFixed(6)};${lng2.toFixed(6)},${lat2.toFixed(6)}`;
      const mbToken = getAdminMapboxToken();
      const osrmUrl =
        `https://router.project-osrm.org/route/v1/driving/${coordsPair}` +
        `?overview=simplified&geometries=geojson`;
      const primaryUrl = mbToken
        ? `https://api.mapbox.com/directions/v5/mapbox/driving-traffic/${coordsPair}` +
          `?overview=simplified&geometries=geojson&access_token=${encodeURIComponent(mbToken)}`
        : osrmUrl;

      const fetchRoute = async url => {
        const controller = new AbortController();
        const timer = setTimeout(() => controller.abort(), 4500);
        try {
          const res = await fetch(url, { signal: controller.signal });
          if (!res.ok) return null;
          const route = (await res.json())?.routes?.[0];
          return route?.geometry?.coordinates?.length >= 2 ? route : null;
        } catch {
          return null;
        } finally {
          clearTimeout(timer);
        }
      };
      const route = await fetchRoute(primaryUrl) ?? (mbToken ? await fetchRoute(osrmUrl) : null);
      const coords = route?.geometry?.coordinates;
      if (!Array.isArray(coords) || coords.length < 2) return null;

      const points = coords
        .filter((c) => Array.isArray(c) && c.length >= 2)
        .map((c) => [c[1], c[0]]);
      if (points.length < 2) return null;

      const data = {
        points,
        distanceKm: Math.max(0.5, Math.round((Number(route.distance || 0) / 1000) * 10) / 10),
        durationMin: Math.max(1, Math.ceil(Number(route.duration || 0) / 60)),
      };
      if (mgmtState.routeCache.size >= 80) {
        const firstKey = mgmtState.routeCache.keys().next().value;
        mgmtState.routeCache.delete(firstKey);
      }
      mgmtState.routeCache.set(key, { data, ts: Date.now() });
      return data;
    } catch (_) {
      return null;
    }
  }

  const mapPoint = (lat, lng) => Number.isFinite(lat) && Number.isFinite(lng) &&
    Math.abs(lat) <= 85.05 && Math.abs(lng) <= 180 && (lat !== 0 || lng !== 0);
  const inMapRegion = item => state.region === 'ALL' || (item.countryCode || 'BR') === state.region;
  const isAdminDark = () => document.documentElement.getAttribute('data-theme') === 'dark';
  const mapStyle = () => {
    const sel = $('map-style');
    const chosen = sel?.value || (isAdminDark() ? 'dark' : 'liberty');
    return 'https://tiles.openfreemap.org/styles/' + chosen;
  };
  let baseMap;
  let fitOnNextUpdate = true;
  let mapFallback = false;
  const pendingRoutes = new Map();

  let mapboxFailed = false;

  function setRasterTiles() {
    const map = mgmtState.map;
    if (!map) return;
    if (baseMap) map.removeLayer(baseMap);
    const dark = $('map-style')?.value === 'dark';
    const mbToken = mapboxFailed ? '' : getAdminMapboxToken();
    const tileUrl = mbToken
      ? `https://api.mapbox.com/styles/v1/mapbox/${dark ? 'dark-v11' : 'streets-v12'}/tiles/256/{z}/{x}/{y}@2x?access_token=${encodeURIComponent(mbToken)}`
      : dark
        ? 'https://basemaps.cartocdn.com/dark_all/{z}/{x}/{y}@2x.png'
        : 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png';
    const layer = window.L.tileLayer(tileUrl, {
      attribution: mbToken
        ? '<a href="https://www.mapbox.com/about/maps/">© Mapbox</a> • <a href="https://www.openstreetmap.org/copyright">© OpenStreetMap</a> • <a href="https://www.mapbox.com/map-feedback/">Melhorar o mapa</a>'
        : '© CARTO • © OpenStreetMap',
      maxNativeZoom: 19,
      maxZoom: 19,
    });
    baseMap = layer;
    if (mbToken) {
      layer.once('tileerror', () => {
        if (layer !== baseMap) return;
        mapboxFailed = true;
        setRasterTiles();
      });
    }
    layer.addTo(map);
    const container = layer.getContainer();
    if (mbToken && container) {
      const logo = document.createElement('img');
      logo.src = './mapbox.png';
      logo.alt = 'Mapbox';
      logo.width = 88;
      const control = window.L.control({ position: 'bottomleft' });
      control.onAdd = () => logo;
      control.addTo(map);
      layer.once('remove', () => control.remove());
    }
  }

  function loadBaseMap() {
    const map = mgmtState.map;
    if ($('map-style') && isAdminDark() && $('map-style').value === 'liberty') {
      $('map-style').value = 'dark';
    }
    if (getAdminMapboxToken()) {
      setRasterTiles();
      return;
    }
    const fallback = () => {
      if (mapFallback) return;
      mapFallback = true;
      setRasterTiles();
      if ($('map-notice')) {
        $('map-notice').hidden = false;
        $('map-notice').textContent = 'Mapa raster CARTO ativo (sincronizado com o tema claro/escuro).';
      }
    };
    if (!window.L.maplibreGL || !window.maplibregl) return fallback();
    try {
      baseMap = window.L.maplibreGL({ style: mapStyle(), interactive: false });
      baseMap.addTo(map);
      const renderer = baseMap.getMaplibreMap();
      const timeout = setTimeout(fallback, 12000);
      renderer.once('load', () => clearTimeout(timeout));
      renderer.on('error', () => {
        if (!renderer.getStyle()?.layers?.length) {
          clearTimeout(timeout);
          fallback();
        }
      });
    } catch {
      fallback();
    }
  }

  $('map-style')?.addEventListener('change', () => {
    if (!baseMap) return;
    if (baseMap.getMaplibreMap) baseMap.getMaplibreMap().setStyle(mapStyle());
    else setRasterTiles();
  });

  window.addEventListener('trazai-theme-changed', (ev) => {
    const dark = Boolean(ev?.detail?.isDark);
    const sel = $('map-style');
    if (sel && (sel.value === 'liberty' || sel.value === 'dark')) {
      sel.value = dark ? 'dark' : 'liberty';
    }
    if (baseMap && !baseMap.getMaplibreMap) {
      setRasterTiles();
    } else if (baseMap) {
      try {
        baseMap.getMaplibreMap().setStyle(mapStyle());
      } catch (_) {}
    }
  });

  function ensureOpsMap() {
    const el = $('ops-live-map');
    if (!el || typeof window.L === 'undefined') return;
    if (!mgmtState.map) {
      mgmtState.map = window.L.map(el, { maxZoom: 19, minZoom: 2, scrollWheelZoom: false })
        .setView(state.region === 'PT' ? [39.3999, -8.2245] : [-15.7939, -47.8828], 5);
      loadBaseMap();
      window.L.control.scale({ imperial: false }).addTo(mgmtState.map);
      mgmtState.map.on('dragstart zoomstart', () => { fitOnNextUpdate = false; });
      mgmtState.mapRoutesLayer = window.L.layerGroup().addTo(mgmtState.map);
      mgmtState.mapMarkersLayer = window.L.layerGroup().addTo(mgmtState.map);
    }
    setTimeout(() => mgmtState.map?.invalidateSize(), 120);
    renderLiveMap();
  }

  function renderLiveMap() {
    const activeOrders = state.orders.filter(
      (o) => inMapRegion(o) && !['entregue', 'cancelado', 'recusado'].includes(o.status),
    );
    const onWay = new Set(activeOrders.filter(o => o.status === 'a_caminho' && o.courierId)
      .map(o => o.courierId));
    if ($('map-live-summary')) {
      $('map-live-summary').textContent =
        `${onWay.size} em rota • ${activeOrders.length} pedido(s) ativo(s)`;
    }

    const listEl = $('map-active-orders-list');
    if (listEl) {
      if (activeOrders.length === 0) {
        listEl.innerHTML = `
          <div class="empty-state">
            <strong>Nenhuma corrida ativa no momento</strong>
            Quando houver pedidos em separação ou em rota, eles aparecerão no mapa e aqui.
          </div>
        `;
      } else {
        listEl.innerHTML = activeOrders
          .map(
            (o) => `
          <div class="list-row">
            <div>
              <div class="list-row-title">#${escapeHtml(o.id.slice(0, 6).toUpperCase())} • ${escapeHtml(o.restaurantName)} → ${escapeHtml(o.customerName)}</div>
              <div class="list-row-meta">
                Status: <strong>${escapeHtml(statusLabel(o.status))}</strong>
                ${o.courierName ? ` • Motoboy: ${escapeHtml(o.courierName)}` : ' • Sem motoboy'}
              </div>
            </div>
            <button class="btn btn-outline btn-sm" data-intervene-order="${escapeHtml(o.id)}" type="button">
              ${gIcon('build')} Intervir
            </button>
          </div>
        `,
          )
          .join('');
        listEl.querySelectorAll('[data-intervene-order]').forEach((btn) => {
          btn.addEventListener('click', () => {
            const ord = state.orders.find((x) => x.id === btn.dataset.interveneOrder);
            if (ord) openOrderInterventionModal(ord);
          });
        });
      }
    }

    if (!mgmtState.map || !mgmtState.mapMarkersLayer || state.currentSection !== 'map') {
      return;
    }

    mgmtState.mapMarkersLayer.clearLayers();
    mgmtState.mapRoutesLayer?.clearLayers();
    const renderSeq = ++mgmtState.routeRenderSeq;
    const bounds = [];
    let storesWithoutGps = 0;

    state.restaurants.forEach((r) => {
      if (!inMapRegion(r) || (r.approvalStatus ?? 'aprovado') !== 'aprovado') return;
      if (!mapPoint(r.latitude, r.longitude)) {
        storesWithoutGps++;
        return;
      }
      bounds.push([r.latitude, r.longitude]);
      window.L.circleMarker([r.latitude, r.longitude], {
        radius: 8,
        fillColor: '#ea1d2c',
        color: '#ffffff',
        weight: 2,
        fillOpacity: 0.95,
      })
        .bindPopup(`<strong>Loja: ${escapeHtml(r.name)}</strong><br/>${escapeHtml(r.address || '')}`)
        .addTo(mgmtState.mapMarkersLayer);
    });

    activeOrders.forEach((o) => {
      const hasCourier = mapPoint(o.courierLat, o.courierLng);
      const hasDest = mapPoint(o.destinationLat, o.destinationLng);

      if (hasCourier) {
        bounds.push([o.courierLat, o.courierLng]);
        window.L.circleMarker([o.courierLat, o.courierLng], {
          radius: 10,
          fillColor: '#16a34a',
          color: '#ffffff',
          weight: 3,
          fillOpacity: 1,
        })
          .bindPopup(
            `<strong>Motoboy: ${escapeHtml(o.courierName || 'Entregador')}</strong><br/>` +
              `Pedido #${escapeHtml(o.id.slice(0, 6).toUpperCase())} • ${escapeHtml(o.restaurantName)}`,
          )
          .addTo(mgmtState.mapMarkersLayer);
      }
      if (hasDest) {
        bounds.push([o.destinationLat, o.destinationLng]);
        window.L.circleMarker([o.destinationLat, o.destinationLng], {
          radius: 7,
          fillColor: '#2563eb',
          color: '#ffffff',
          weight: 2,
          fillOpacity: 0.9,
        })
          .bindPopup(`<strong>Destino: ${escapeHtml(o.customerName)}</strong><br/>${escapeHtml(o.customerAddress || '')}`)
          .addTo(mgmtState.mapMarkersLayer);
      }

      if (hasCourier && hasDest && o.status === 'a_caminho' && mgmtState.mapRoutesLayer) {
        const orderTag = `#${escapeHtml(o.id.slice(0, 6).toUpperCase())}`;
        const fallbackLine = window.L.polyline(
          [
            [o.courierLat, o.courierLng],
            [o.destinationLat, o.destinationLng],
          ],
          {
            color: '#ea1d2c',
            weight: 3,
            opacity: 0.55,
            dashArray: '6, 8',
          },
        ).addTo(mgmtState.mapRoutesLayer);

        fallbackLine.bindTooltip('Trajeto direto estimado');
        const coords = [o.courierLat, o.courierLng, o.destinationLat, o.destinationLng];
        const key = routeGridKey(...coords);
        if (!pendingRoutes.has(key)) {
          pendingRoutes.set(key, fetchOsrmStreetRoute(...coords).finally(() => pendingRoutes.delete(key)));
        }
        pendingRoutes.get(key).then((route) => {
          if (!route || renderSeq !== mgmtState.routeRenderSeq || !mgmtState.mapRoutesLayer) {
            return;
          }
          mgmtState.mapRoutesLayer.removeLayer(fallbackLine);
          window.L.polyline(route.points, {
            color: '#ffffff',
            weight: 7,
            opacity: 0.9,
          }).addTo(mgmtState.mapRoutesLayer);
          window.L.polyline(route.points, {
            color: '#ea1d2c',
            weight: 4,
            opacity: 0.95,
          })
            .bindTooltip(
              `${orderTag} • ${route.distanceKm.toFixed(1).replace('.', ',')} km (~${route.durationMin} min)`,
              { sticky: true },
            )
            .addTo(mgmtState.mapRoutesLayer);
        });
      }
    });

    if (!mapFallback) {
      $('map-notice').hidden = bounds.length > 0 && !storesWithoutGps;
      $('map-notice').textContent = storesWithoutGps
        ? `${storesWithoutGps} ${storesWithoutGps === 1 ? 'loja sem coordenadas' : 'lojas sem coordenadas'}. Confirme a localização no cadastro do estabelecimento para exibir no mapa.`
        : 'Nenhum ponto com coordenadas disponíveis nesta região.';
    }
    if (fitOnNextUpdate) {
      if (bounds.length > 0) {
        fitOnNextUpdate = false;
        mgmtState.map.fitBounds(bounds, { padding: [46, 46], maxZoom: 15, animate: false });
      } else {
        mgmtState.map.setView(state.region === 'PT' ? [39.3999, -8.2245] : [-15.7939, -47.8828],
          state.region === 'PT' ? 7 : 5, { animate: false });
      }
    }
  }

  function focusMapRegion(lat, lng, zoom, country) {
    state.region = country;
    $('global-region-select').value = country;
    fitOnNextUpdate = false;
    ensureOpsMap();
    if (!mgmtState.map) return;
    mgmtState.map.flyTo([lat, lng], zoom, { duration: 0.7 });
  }

  $('btn-map-pt')?.addEventListener('click', () => focusMapRegion(39.3999, -8.2245, 7, 'PT'));
  $('btn-map-lisboa')?.addEventListener('click', () => focusMapRegion(38.7223, -9.1393, 13, 'PT'));
  $('btn-map-porto')?.addEventListener('click', () => focusMapRegion(41.1579, -8.6291, 13, 'PT'));
  $('btn-map-br')?.addEventListener('click', () => focusMapRegion(-15.7939, -47.8828, 5, 'BR'));
  $('btn-map-fit')?.addEventListener('click', () => {
    fitOnNextUpdate = true;
    renderLiveMap();
  });

  function openOrderInterventionModal(order) {
    mgmtState.activeInterveneOrderId = order.id;
    $('intervene-title').textContent = `Intervir no Pedido #${order.id.slice(0, 6).toUpperCase()}`;
    $('intervene-sub').textContent = `${order.restaurantName} • Cliente: ${order.customerName} • ${formatPrice(order.total)}`;
    $('intervene-status').value = order.status || 'aguardando_restaurante';
    $('intervene-reason').value = '';

    const approvedCouriers = state.users.filter(
      (u) => u.accountType === 'motoboy' && (u.approvalStatus || 'aprovado') === 'aprovado',
    );
    const select = $('intervene-courier');
    select.innerHTML =
      `<option value="__keep__">Manter atual (${escapeHtml(order.courierName || 'Nenhum')})</option>` +
      `<option value="__clear__">Liberar motoboy (voltar para fila de entregas)</option>` +
      approvedCouriers
        .map(
          (m) =>
            `<option value="${escapeHtml(m.id)}">${escapeHtml(m.name)} (${escapeHtml(m.vehiclePlate || m.vehicle || 'Moto')})</option>`,
        )
        .join('');

    $('order-intervention-modal').classList.remove('hidden');
    animateModalOpen($('order-intervention-modal'));
  }

  function closeOrderInterventionModal() {
    mgmtState.activeInterveneOrderId = null;
    $('order-intervention-modal').classList.add('hidden');
  }

  $('intervene-close')?.addEventListener('click', closeOrderInterventionModal);
  $('intervene-cancel')?.addEventListener('click', closeOrderInterventionModal);
  $('intervene-confirm')?.addEventListener('click', async () => {
    const orderId = mgmtState.activeInterveneOrderId;
    const order = state.orders.find((o) => o.id === orderId);
    if (!order) return;

    const nextStatus = $('intervene-status').value;
    const courierChoice = $('intervene-courier').value;
    const reason = $('intervene-reason').value.trim();

    const payload = {
      status: nextStatus,
      updatedAt: serverTimestamp(),
    };

    if (nextStatus === 'cancelado') {
      if (order.paymentStatus === 'pago') payload.paymentStatus = 'reembolso_pendente';
      if (reason) payload.rejectionReason = reason;
    } else if (nextStatus === 'entregue' && order.paymentStatus === 'pendente_entrega') {
      payload.paymentStatus = 'pago';
    }

    if (courierChoice === '__clear__') {
      payload.courierId = null;
      payload.courierName = null;
      payload.courierVehicle = null;
      if (nextStatus === 'a_caminho') payload.status = 'pronto_para_entrega';
    } else if (courierChoice !== '__keep__') {
      const m = state.users.find((u) => u.id === courierChoice);
      if (m) {
        payload.courierId = m.id;
        payload.courierName = m.name || 'Motoboy';
        payload.courierVehicle = m.vehiclePlate
          ? `${m.vehicle || 'Moto'} • ${m.vehiclePlate}`
          : (m.vehicle || 'Moto');
      }
    }

    try {
      await updateDoc(doc(db, 'orders', order.id), payload);
      await writeAuditLog({
        action: `Intervenção pedido (${statusLabel(payload.status)})`,
        targetType: 'pedido',
        targetId: order.id,
        targetName: `#${order.id.slice(0, 6).toUpperCase()} • ${order.restaurantName}`,
        reason,
      });
      closeOrderInterventionModal();
      showToast('Intervenção aplicada ao pedido com sucesso!', 'success');
    } catch (err) {
      console.error(err);
      showToast('Erro ao aplicar intervenção no pedido.', 'error');
    }
  });

  // ============================================================
  // 5A. Payouts (Repasses PIX)
  const processPayout = httpsCallable(getFunctions(db.app, 'southamerica-east1'), 'processPayoutRequest');
  const processing = new Set();
  let manualRequestId;
  const matchesCountry = p => state.region === 'ALL' || (p.countryCode || 'BR') === state.region;
  const fmtAmount = p => formatPrice(p.amount, p.countryCode || 'BR');

  async function submitPayout(key, data) {
    if (processing.has(key)) return false;
    processing.add(key);
    try {
      await processPayout(data);
      return true;
    } catch (error) {
      const errors = {
        'functions/already-exists': 'Já existe um repasse com esse valor e período. Confira o histórico.',
        'functions/failed-precondition': 'Confira o saldo disponível e o status do repasse.',
        'functions/permission-denied': 'A conta precisa de permissão de administrador para processar o saque.',
        'functions/unauthenticated': 'A sessão expirou. Entre novamente no painel.',
        'functions/not-found': 'Solicitação não encontrada. Atualize a página.',
      };
      const message = error.details?.reason === 'destination'
        ? 'Confira o formato da chave PIX ou do IBAN.'
        : errors[error.code] || 'Não foi possível registrar. Confira o histórico antes de tentar novamente.';
      showToast(message, 'error');
      return false;
    } finally {
      processing.delete(key);
    }
  }

  const recordKey = record => (record.recipientId ? 'payouts/' : 'payout_requests/') + record.id;
  const recordData = record => ({ payoutId: record.id, manual: Boolean(record.recipientId) });
  const allTransfers = () => [...mgmtState.payouts, ...mgmtState.payoutRequests];
  const describeTransfer = record => [
    record.recipientName || record.requesterName, fmtAmount(record),
    formatDate(record.createdAt), record.id.slice(-8),
  ].join(' • ');

  function duplicateCandidates(record) {
    if (!['pendente', 'aprovado', 'pago'].includes(record.status) || record.duplicatesCorrected) return [];
    return allTransfers().filter(other =>
      recordKey(other) !== recordKey(record) &&
      (other.recipientId || other.requesterUid) === (record.recipientId || record.requesterUid) &&
      (other.recipientRole || other.requesterRole) === (record.recipientRole || record.requesterRole) &&
      (other.countryCode || 'BR') === (record.countryCode || 'BR') &&
      other.amount === record.amount &&
      (!other.periodLabel || !record.periodLabel || other.periodLabel === record.periodLabel) &&
      ['pendente', 'aprovado', 'pago'].includes(other.status) &&
      (record.status !== 'pago' || other.status === 'pago'));
  }

  function reviewButton(record) {
    const label = record.receipt ? 'Comprovante' : 'Conferir';
    return `<button type="button" class="btn btn-outline btn-sm" data-review="${escapeHtml(recordKey(record))}">
      ${gIcon('receipt_long')} ${label}</button>`;
  }

  const review = $('payout-review');
  let selectedTransfer;
  function openReview(record) {
    selectedTransfer = record;
    $('review-summary').textContent = describeTransfer(record);
    $('review-status').textContent = '';
    $('review-file').value = '';
    $('review-receipt').hidden = record.status !== 'pago' || Boolean(record.receipt);
    $('review-download').hidden = !record.receipt;
    $('review-duplicate').reset();
    const candidates = duplicateCandidates(record);
    $('review-duplicate').hidden = !candidates.length;
    $('review-keep').replaceChildren(new Option('Selecione o registro a manter', ''));
    for (const candidate of candidates) {
      $('review-keep').add(new Option(describeTransfer(candidate), recordKey(candidate)));
    }
    const correction = record.correction;
    $('review-correction').textContent = correction
      ? `Corrigido por ${correction.by} em ${formatDate(correction.at)}. Registro mantido ${correction.keptPath.slice(-8)}. ${correction.reason}`
      : '';
    const shares = record.orderShares ?? [];
    $('review-orders').innerHTML = shares.length
      ? '<strong>Pedidos que compõem o repasse</strong>' + shares.map(share =>
          `<div class="list-row"><span>#${escapeHtml(share.orderId.slice(-8))}</span>
          <strong>${formatPrice(share.amount, record.countryCode || 'BR')}</strong></div>`).join('')
      : 'Registro anterior à vinculação de pedidos.';
    if (!review.open) review.showModal();
  }

  $('review-close').addEventListener('click', () => review.close());
  for (const id of ['payout-requests-table-body', 'payouts-table-body']) {
    $(id).addEventListener('click', event => {
      const button = event.target.closest('[data-review]');
      if (!button) return;
      const record = allTransfers().find(item => recordKey(item) === button.dataset.review);
      if (record) openReview(record);
    });
  }

  async function reviewAction(callback) {
    if (review.inert) return;
    review.inert = true;
    $('review-status').textContent = 'Processando…';
    try {
      await callback(selectedTransfer);
    } catch (error) {
      $('review-status').textContent = error.code === 'functions/failed-precondition'
        ? 'O registro mudou. Feche a janela e confira o histórico.'
        : 'Não foi possível concluir. Confira o arquivo e o registro antes de tentar novamente.';
    } finally {
      review.inert = false;
    }
  }

  $('review-upload').addEventListener('click', () => reviewAction(async record => {
    const file = $('review-file').files[0];
    if (!file || !file.size || file.size > 3 * 1024 * 1024 ||
        !['image/png', 'image/jpeg', 'application/pdf'].includes(file.type)) {
      $('review-status').textContent = 'Escolha um PDF, PNG ou JPG de até 3 MB.';
      return;
    }
    const base64 = await new Promise((resolve, reject) => {
      const reader = new FileReader();
      reader.onload = () => resolve(reader.result.split(',')[1]);
      reader.onerror = reject;
      reader.readAsDataURL(file);
    });
    await processPayout({ action: 'attachReceipt', ...recordData(record), base64 });
    review.close();
    showToast('Comprovante anexado.', 'success');
  }));

  $('review-download').addEventListener('click', () => reviewAction(async record => {
    const { data } = await processPayout({ action: 'readReceipt', ...recordData(record) });
    const extension = { 'image/jpeg': 'jpg', 'image/png': 'png', 'application/pdf': 'pdf' }[data.mimeType];
    if (!extension) throw new Error('receipt-type');
    const blob = new Blob([Uint8Array.from(atob(data.base64), c => c.charCodeAt(0))], { type: data.mimeType });
    const link = document.createElement('a');
    link.href = URL.createObjectURL(blob);
    link.download = `comprovante-${record.id.slice(-8)}.${extension}`;
    link.click();
    setTimeout(() => URL.revokeObjectURL(link.href), 5000);
    $('review-status').textContent = '';
  }));

  $('review-duplicate').addEventListener('submit', event => {
    event.preventDefault();
    reviewAction(async record => {
      const keep = duplicateCandidates(record).find(item => recordKey(item) === $('review-keep').value);
      const reason = $('review-reason').value.trim();
      if (!keep || !reason || !$('review-confirm').checked) {
        $('review-status').textContent = 'Informe o motivo e confirme o registro a manter.';
        return;
      }
      await processPayout({
        action: 'correctDuplicate', ...recordData(record), keepId: keep.id,
        keepManual: Boolean(keep.recipientId), confirmed: true, reason,
      });
      review.close();
      showToast('Duplicidade corrigida e registrada na auditoria.', 'success');
    });
  });

  function renderPayoutRequests() {
    const tbody = $('payout-requests-table-body');
    if (!tbody) return;
    const list = mgmtState.payoutRequests.filter(matchesCountry);
    if (list.length === 0) {
      tbody.innerHTML = `<tr><td colspan="7"><div class="empty-state">Nenhuma solicitação de saque enviada pelos parceiros ainda.</div></td></tr>`;
      return;
    }

    const statusBadgeClass = (st) => {
      if (st === 'pago') return 'status-aprovado';
      if (st === 'aprovado') return 'status-a_caminho';
      if (st === 'rejeitado' || st === 'duplicado') return 'status-recusado';
      return 'status-pendente';
    };

    const statusText = (st) => {
      if (st === 'pago') return 'Pago';
      if (st === 'aprovado') return 'Aprovado';
      if (st === 'rejeitado') return 'Recusado';
      if (st === 'duplicado') return 'Duplicado';
      return 'Pendente';
    };

    tbody.innerHTML = list
      .map(
        (req) => `
      <tr>
        <td>
          <strong>${escapeHtml(req.requesterName || 'Parceiro')}</strong>
          <div style="font-size:11.5px;color:#64748b;">${escapeHtml(req.requesterEmail || '')}</div>
        </td>
        <td>${req.requesterRole === 'motoboy' ? 'Motoboy' : 'Estabelecimento'}</td>
        <td>
          <span class="plate-badge">${escapeHtml(req.countryCode || 'BR')} • ${escapeHtml((req.payoutMethod || 'pix').toUpperCase())}</span>
          <div style="font-size:12px;margin-top:4px;word-break:break-all;">${escapeHtml(req.payoutDestination || '-')}</div>
        </td>
        <td><strong>${fmtAmount(req)}</strong></td>
        <td><span class="status-badge ${statusBadgeClass(req.status)}">${statusText(req.status)}</span></td>
        <td style="font-size:12px;color:#64748b;">${formatDate(req.createdAt)}</td>
        <td>
          <div style="display:flex;gap:6px;flex-wrap:wrap;">
            ${reviewButton(req)}
            ${duplicateCandidates(req).length ? '<span class="status-recusado">Possível duplicidade</span>' : ''}
            ${
              req.status === 'pendente'
                ? `<button class="btn btn-outline btn-sm" data-req-action="aprovado" data-req-id="${escapeHtml(req.id)}" type="button">${gIcon('thumb_up')} Aprovar</button>`
                : ''
            }
            ${
              req.status === 'pendente' || req.status === 'aprovado'
                ? `<button class="btn btn-success btn-sm" data-req-action="pago" data-req-id="${escapeHtml(req.id)}" type="button">${gIcon('check_circle')} Pago</button>
                   <button class="btn btn-danger-outline btn-sm" data-req-action="rejeitado" data-req-id="${escapeHtml(req.id)}" type="button">${gIcon('cancel')} Recusar</button>`
                : `<span style="font-size:12px;color:#64748b;font-weight:700;">Finalizado</span>`
            }
          </div>
        </td>
      </tr>
    `,
      )
      .join('');

    tbody.querySelectorAll('[data-req-action]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const reqId = btn.dataset.reqId;
        const nextStatus = btn.dataset.reqAction;
        const item = mgmtState.payoutRequests.find((x) => x.id === reqId);
        if (!item) return;
        let adminNote = '';
        if (nextStatus === 'rejeitado') {
          const reason = window.prompt('Motivo da recusa do saque (opcional):', '');
          if (reason === null) return;
          adminNote = reason.trim().slice(0, 240);
        }
        if (nextStatus === 'pago' && !confirm(`Confirma que já transferiu ${fmtAmount(item)} ao parceiro?`)) return;
        const buttons = btn.closest('tr').querySelectorAll('[data-req-action]');
        buttons.forEach(button => { button.disabled = true; });
        try {
          if (!await submitPayout(reqId, { payoutId: reqId, status: nextStatus, adminNote })) return;
          showToast(`Saque atualizado para "${statusText(nextStatus)}"!`, 'success');
          await writeAuditLog({
            action: `Atualizou saque parceiro para ${nextStatus}`,
            targetType: 'saque',
            targetId: reqId,
            targetName: `${item.requesterName || 'Parceiro'} (${fmtAmount(item)})`,
          });
        } finally {
          buttons.forEach(button => { button.disabled = false; });
        }
      });
    });
  }

  $('btn-export-payout-requests-csv')?.addEventListener('click', () => {
    const list = mgmtState.payoutRequests.filter(matchesCountry);
    if (list.length === 0) {
      showToast('Nenhuma solicitação de saque para exportar.', 'warning');
      return;
    }
    const rows = [
      ['id', 'parceiro', 'perfil', 'pais', 'metodo', 'destino', 'valor', 'status', 'observacao'],
      ...list.map((r) => [
        r.id,
        r.requesterName || '',
        r.requesterRole || '',
        r.countryCode || 'BR',
        r.payoutMethod || 'pix',
        r.payoutDestination || '',
        Number(r.amount || 0).toFixed(2),
        r.status || 'pendente',
        (r.adminNote || r.note || '').replace(/[\r\n,]+/g, ' '),
      ]),
    ];
    const csv = '\uFEFF' + rows.map((line) => line.map((c) => `"${String(c).replace(/"/g, '""')}"`).join(',')).join('\n');
    const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `trazai-saques-${new Date().toISOString().slice(0, 10)}.csv`;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
    showToast('CSV de solicitações de saque baixado!', 'success');
  });

  // ============================================================
  function renderPayouts() {
    const select = $('payout-recipient');
    const partners = state.users.filter(
      (u) => u.accountType === 'restaurante' || u.accountType === 'motoboy',
    );

    if (select) {
      const prev = select.value;
      select.innerHTML =
        `<option value="">Selecione um parceiro...</option>` +
        partners
          .map(
            (p) =>
              `<option value="${escapeHtml(p.id)}">${escapeHtml(p.name || p.email)} (${p.accountType === 'motoboy' ? 'Motoboy' : 'Estabelecimento'})</option>`,
          )
          .join('');
      if (prev) select.value = prev;
    }

    const balancesEl = $('payout-balances-list');
    if (balancesEl) {
      const delivered = state.orders.filter(o =>
        o.status === 'entregue' && o.paymentStatus === 'pago' && o.paymentMethod !== 'dinheiro');
      const items = partners.flatMap(p => ['BR', 'PT'].filter(country =>
        state.region === 'ALL' || state.region === country).map(country => {
        const earned = round2(delivered.reduce((sum, o) => {
          if ((o.countryCode || 'BR') !== country) return sum;
          const fin = getOrderFinancials(o);
          if (p.accountType === 'motoboy' && o.courierId === p.id) return sum + fin.courierNetPayout;
          if (p.accountType === 'restaurante' && o.restaurantOwnerId === p.id) return sum + fin.restaurantNetPayout;
          return sum;
        }, 0));
        const records = [...mgmtState.payouts, ...mgmtState.payoutRequests].filter(x =>
          (x.recipientId || x.requesterUid) === p.id && (x.recipientRole || x.requesterRole) === p.accountType &&
          (x.countryCode || 'BR') === country);
        const paid = round2(records.filter(x => x.status === 'pago').reduce((s, x) => s + x.amount, 0));
        const approved = round2(records.filter(x => x.status === 'aprovado').reduce((s, x) => s + x.amount, 0));
        const pending = round2(records.filter(x => x.status === 'pendente')
          .reduce((s, x) => s + x.amount, 0));
        const due = round2(earned - paid - pending - approved);
        return { partner: p, country, earned, paid, pending, approved, due };
      })).filter(it => it.earned || it.paid || it.pending || it.approved || it.partner.countryCode === it.country);

      if (items.length === 0) {
        balancesEl.innerHTML = '<div class="empty-state">Nenhum parceiro cadastrado.</div>';
      } else {
        balancesEl.innerHTML = items
          .map(
            (it) => `
          <div class="list-row">
            <div>
              <div class="list-row-title">${escapeHtml(it.partner.name || it.partner.email)}</div>
              <div class="list-row-meta">
                ${it.partner.accountType === 'motoboy' ? 'Motoboy' : 'Estabelecimento'} •
                ${it.country} • Ganho: ${formatPrice(it.earned, it.country)} • Pago: ${formatPrice(it.paid, it.country)} • Em análise: ${formatPrice(it.pending, it.country)} • Aprovado: ${formatPrice(it.approved, it.country)}
              </div>
            </div>
            ${it.due < 0
              ? `<strong class="status-recusado">Conferir excesso de ${formatPrice(-it.due, it.country)}</strong>`
              : `<button class="btn btn-outline btn-sm" data-prefill-payout="${escapeHtml(it.partner.id)}"
                data-country="${it.country}" data-due="${it.due.toFixed(2)}" type="button"
                ${it.due < (it.country === 'PT' ? 5 : 10) ? 'disabled' : ''}>
                Disponível: <strong>${formatPrice(it.due, it.country)}</strong>
              </button>`}
          </div>
        `,
          )
          .join('');
        balancesEl.querySelectorAll('[data-prefill-payout]').forEach((btn) => {
          btn.addEventListener('click', () => {
            const partner = state.users.find((u) => u.id === btn.dataset.prefillPayout);
            manualRequestId = null;
            $('payout-country').value = btn.dataset.country;
            updatePayoutCountry();
            if ($('payout-recipient')) $('payout-recipient').value = btn.dataset.prefillPayout;
            if ($('payout-amount')) $('payout-amount').value = btn.dataset.due;
            $('payout-pix').value = (partner?.countryCode || 'BR') === btn.dataset.country ? partner?.pixKey || '' : '';
            if ($('payout-period') && !$('payout-period').value) {
              $('payout-period').value = `Fechamento ${new Date().toLocaleDateString('pt-BR')}`;
            }
          });
        });
      }
    }

    const tbody = $('payouts-table-body');
    if (!tbody) return;
    const visibleTransfers = mgmtState.payouts.filter(matchesCountry);
    if (visibleTransfers.length === 0) {
      tbody.innerHTML = `<tr><td colspan="7" style="text-align:center;padding:28px;color:#666a73;">Nenhum repasse registrado ainda.</td></tr>`;
      return;
    }

    tbody.innerHTML = visibleTransfers
      .map(
        (p) => `
      <tr>
        <td><strong>${escapeHtml(p.recipientName)}</strong></td>
        <td>${p.recipientRole === 'motoboy' ? 'Motoboy' : 'Estabelecimento'}</td>
        <td>${escapeHtml(p.periodLabel || '—')}
          ${duplicateCandidates(p).length
            ? '<div class="status-recusado">Possível duplicidade</div>' : ''}
        </td>
        <td>${escapeHtml(p.countryCode || 'BR')} • ${escapeHtml(p.pixKey || '—')}</td>
        <td><strong>${fmtAmount(p)}</strong></td>
        <td><span class="status-badge ${p.status === 'pago' ? 'status-aprovado' : p.status === 'duplicado' ? 'status-recusado' : 'status-pendente'}">${p.status === 'pago' ? 'Pago' : p.status === 'duplicado' ? 'Duplicado' : 'Pendente'}</span></td>
        <td>
          ${reviewButton(p)}
          ${
            p.status === 'pendente'
              ? `<button class="btn btn-success btn-sm" data-mark-paid="${escapeHtml(p.id)}" type="button">${gIcon('check_circle')} Marcar Pago</button>`
              : ''
          }
        </td>
      </tr>
    `,
      )
      .join('');

    tbody.querySelectorAll('[data-mark-paid]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const payout = mgmtState.payouts.find((x) => x.id === btn.dataset.markPaid);
        if (!payout) return;
        try {
          if (!confirm(`Confirma que já transferiu ${fmtAmount(payout)} ao parceiro?`)) return;
          if (!await submitPayout(payout.id, {
            action: 'settleManual', status: 'pago', payoutId: payout.id,
          })) return;
          await writeAuditLog({
            action: 'Marcou repasse PIX como pago',
            targetType: 'repasse',
            targetId: payout.id,
            targetName: `${payout.recipientName} (${fmtAmount(payout)})`,
          });
          showToast('Repasse marcado como pago!', 'success');
        } catch (err) {
          console.error(err);
          showToast('Erro ao atualizar repasse.', 'error');
        }
      });
    });
  }

  function updatePayoutCountry() {
    const pt = $('payout-country').value === 'PT';
    $('payout-amount').min = pt ? '5' : '10';
    $('payout-amount').labels[0].textContent = pt ? 'Valor líquido (€)' : 'Valor líquido (R$)';
    $('payout-pix').labels[0].textContent = pt ? 'IBAN do parceiro' : 'Chave PIX do parceiro';
    $('payout-pix').placeholder = pt ? 'PT50…' : 'CPF, CNPJ, e-mail ou celular';
  }
  $('payout-country').addEventListener('change', () => {
    $('payout-pix').value = '';
    $('payout-amount').value = '';
    updatePayoutCountry();
  });
  updatePayoutCountry();
  $('payout-form').addEventListener('input', () => { manualRequestId = null; });
  $('payout-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const uid = $('payout-recipient').value;
    const partner = state.users.find((u) => u.id === uid);
    if (!partner) {
      showToast('Selecione um parceiro.', 'error');
      return;
    }
    const amount = Number($('payout-amount').value || 0);
    const periodLabel = $('payout-period').value.trim();
    const pixKey = $('payout-pix').value.trim();
    const status = $('payout-status').value;
    const notes = $('payout-notes').value.trim();

    try {
      const countryCode = $('payout-country').value;
      if (status === 'pago' && !confirm(`Confirma que já transferiu ${formatPrice(amount, countryCode)} ao parceiro?`)) return;
      manualRequestId ??= crypto.randomUUID();
      if (!await submitPayout('manual', {
        action: 'manual', requestId: manualRequestId, recipientId: uid, countryCode,
        amount, periodLabel, status, note: notes, payoutDestination: pixKey,
      })) return;
      await writeAuditLog({
        action: `Registrou repasse (${status})`,
        targetType: 'repasse',
        targetId: partner.id,
        targetName: `${partner.name || partner.email} • ${formatPrice(amount, countryCode)}`,
      });
      manualRequestId = null;
      $('payout-form').reset();
      updatePayoutCountry();
      showToast('Repasse registrado com sucesso!', 'success');
    } catch (err) {
      console.error(err);
      showToast('Erro ao registrar repasse.', 'error');
    }
  });

  // ============================================================
  // 5B. Broadcast Announcements & Admin Team RBAC
  // ============================================================
  $('announcement-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const targetRole = $('ann-target').value;
    const severity = $('ann-severity').value;
    const title = $('ann-title').value.trim();
    const message = $('ann-message').value.trim();
    if (!title || !message) return;

    try {
      await addDoc(collection(db, 'announcements'), {
        title,
        message,
        targetRole,
        severity,
        active: true,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
        createdBy: state.user?.email || 'admin',
      });
      await writeAuditLog({
        action: `Publicou comunicado (${targetRole})`,
        targetType: 'comunicado',
        targetId: targetRole,
        targetName: title,
      });
      $('announcement-form').reset();
      showToast('Comunicado enviado ao vivo para o aplicativo!', 'success');
    } catch (err) {
      console.error(err);
      showToast('Erro ao publicar comunicado.', 'error');
    }
  });

  function renderAnnouncements() {
    const el = $('announcements-list');
    if (!el) return;
    if (mgmtState.announcements.length === 0) {
      el.innerHTML = '<div class="empty-state">Nenhum comunicado publicado.</div>';
      return;
    }
    el.innerHTML = mgmtState.announcements
      .map(
        (a) => `
      <div class="list-row">
        <div>
          <div class="list-row-title">${escapeHtml(a.title)}</div>
          <div class="list-row-meta">
            Público: <strong>${escapeHtml(a.targetRole)}</strong> • ${escapeHtml(a.message)}
          </div>
        </div>
        <div style="display:flex;gap:6px;flex-shrink:0;">
          <button class="btn btn-outline btn-sm" data-toggle-ann="${escapeHtml(a.id)}" type="button">
            ${a.active ? 'Pausar' : 'Ativar'}
          </button>
          <button class="btn btn-danger-outline btn-sm" data-del-ann="${escapeHtml(a.id)}" type="button">
            ${gIcon('delete')}
          </button>
        </div>
      </div>
    `,
      )
      .join('');

    el.querySelectorAll('[data-toggle-ann]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        const a = mgmtState.announcements.find((x) => x.id === btn.dataset.toggleAnn);
        if (!a) return;
        await updateDoc(doc(db, 'announcements', a.id), {
          active: !a.active,
          updatedAt: serverTimestamp(),
        });
      });
    });

    el.querySelectorAll('[data-del-ann]').forEach((btn) => {
      btn.addEventListener('click', async () => {
        await deleteDoc(doc(db, 'announcements', btn.dataset.delAnn));
        showToast('Comunicado removido.', 'success');
      });
    });
  }

  const roleLabels = {
    super_admin: 'Super Admin • Acesso Total',
    financeiro: 'Financeiro • Ganhos, Repasses e CSV',
    moderacao: 'Moderação • Parceiros e Estabelecimentos',
    suporte: 'SAC • Chamados e Intervenção em Pedidos',
  };

  $('admin-team-form')?.addEventListener('submit', async (e) => {
    e.preventDefault();
    const uid = $('team-uid').value.trim();
    const role = $('team-role').value;
    const name = $('team-name').value.trim();
    const email = $('team-email').value.trim().toLowerCase();
    if (!uid || !name || !email) return;

    try {
      await setDoc(
        doc(db, 'admins', uid),
        {
          uid,
          name,
          email,
          role,
          active: true,
          updatedAt: serverTimestamp(),
          addedBy: state.user?.email || 'admin',
        },
        { merge: true },
      );
      await writeAuditLog({
        action: `Atualizou gestor (${role})`,
        targetType: 'admin',
        targetId: uid,
        targetName: `${name} (${email})`,
      });
      $('admin-team-form').reset();
      showToast(`Gestor ${name} salvo com permissão ${role}!`, 'success');
    } catch (err) {
      console.error(err);
      showToast('Erro ao salvar administrador.', 'error');
    }
  });

  function renderAdminTeam() {
    const el = $('admin-team-list');
    if (!el) return;
    if (mgmtState.admins.length === 0) {
      el.innerHTML = `
        <div class="empty-state">
          <strong>Apenas administradores padrão ativos</strong>
          O acesso das contas padrão exige a confirmação do endereço de e-mail.
        </div>
      `;
      return;
    }

    el.innerHTML = mgmtState.admins
      .map(
        (adm) => `
      <div class="list-row">
        <div>
          <div class="list-row-title">${escapeHtml(adm.name || adm.email || adm.id)}</div>
          <div class="list-row-meta">
            ${escapeHtml(adm.email || adm.id)} • <strong>${escapeHtml(roleLabels[adm.role] || adm.role || 'Admin')}</strong>
          </div>
        </div>
        <button class="btn btn-danger-outline btn-sm" data-remove-admin="${escapeHtml(adm.id)}" type="button">
          ${gIcon('person_remove')} Remover
        </button>
      </div>
    `,
      )
      .join('');

    el.querySelectorAll('[data-remove-admin]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const adm = mgmtState.admins.find((x) => x.id === btn.dataset.removeAdmin);
        if (!adm) return;
        openActionModal({
          title: `Remover gestor ${adm.name || adm.email}?`,
          description: 'O acesso administrativo desta conta será revogado imediatamente.',
          confirmLabel: 'Remover acesso',
          confirmClass: 'btn-danger',
          onConfirm: async () => {
            await deleteDoc(doc(db, 'admins', adm.id));
            await writeAuditLog({
              action: 'Removeu gestor da equipe',
              targetType: 'admin',
              targetId: adm.id,
              targetName: adm.name || adm.email || adm.id,
            });
            showToast('Administrador removido.', 'success');
          },
        });
      });
    });
  }

  // ============================================================
  // 6. Reports, Charts & CSV / Print Export
  // ============================================================
  $('report-period-filters')?.querySelectorAll('.pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      mgmtState.reportPeriod = pill.dataset.filter;
      $('report-period-filters')
        .querySelectorAll('.pill')
        .forEach((p) => p.classList.toggle('active', p === pill));
      renderReports();
    });
  });

  function getFilteredOrdersByPeriod() {
    const now = Date.now();
    const p = mgmtState.reportPeriod;
    return state.orders.filter((o) => {
      if (p === 'all') return true;
      const ms = o.createdAt?.toMillis?.() || 0;
      if (!ms) return false;
      if (p === 'today') {
        const start = new Date();
        start.setHours(0, 0, 0, 0);
        return ms >= start.getTime();
      }
      if (p === '7d') return now - ms <= 7 * 86400 * 1000;
      if (p === '30d') return now - ms <= 30 * 86400 * 1000;
      return true;
    });
  }

  function renderReports() {
    if (!$('rep-orders-count')) return;
    const list = getFilteredOrdersByPeriod();
    const valid = list.filter((o) => o.status !== 'cancelado' && o.status !== 'recusado');
    const delivered = list.filter((o) => o.status === 'entregue');
    const cancelled = list.filter((o) => o.status === 'cancelado' || o.status === 'recusado');

    let gmv = 0;
    let platRev = 0;
    let restNet = 0;
    let courNet = 0;
    const byRest = new Map();
    const byCour = new Map();

    valid.forEach((o) => {
      const fin = getOrderFinancials(o);
      gmv += fin.total;
      platRev += fin.platformTotalRevenue;
      restNet += fin.restaurantNetPayout;
      courNet += fin.courierNetPayout;

      const rName = o.restaurantName || 'Estabelecimento';
      const rEntry = byRest.get(rName) || { name: rName, count: 0, total: 0 };
      rEntry.count += 1;
      rEntry.total += fin.restaurantNetPayout;
      byRest.set(rName, rEntry);

      if (o.courierName) {
        const cEntry = byCour.get(o.courierName) || { name: o.courierName, count: 0, total: 0 };
        cEntry.count += 1;
        cEntry.total += fin.courierNetPayout;
        byCour.set(o.courierName, cEntry);
      }
    });

    const delRate = list.length > 0 ? Math.round((delivered.length / list.length) * 100) : 0;
    const cancelRate = list.length > 0 ? Math.round((cancelled.length / list.length) * 100) : 0;
    const avgTicket = valid.length > 0 ? gmv / valid.length : 0;

    $('rep-orders-count').textContent = list.length;
    $('rep-orders-rate').textContent = `Taxa de entrega: ${delRate}%`;
    $('rep-gmv').textContent = formatPrice(gmv);
    $('rep-avg-ticket').textContent = `Ticket médio: ${formatPrice(avgTicket)}`;
    $('rep-platform-rev').textContent = formatPrice(platRev);
    $('rep-cancelled').textContent = cancelled.length;
    $('rep-cancel-rate').textContent = `Taxa de cancelamento: ${cancelRate}%`;

    const maxBar = Math.max(gmv, 1);
    const barsEl = $('report-breakdown-bars');
    if (barsEl) {
      const series = [
        { label: 'Volume Bruto (GMV)', value: gmv, color: '#0f1117' },
        { label: 'Repasse Estabelecimentos (líq.)', value: restNet, color: '#ea1d2c' },
        { label: 'Repasse Motoboys (líq.)', value: courNet, color: '#2563eb' },
        { label: 'Receita Plataforma TrazAi', value: platRev, color: '#16a34a' },
      ];
      barsEl.innerHTML = series
        .map((s) => {
          const pct = Math.min(100, Math.round((s.value / maxBar) * 100));
          return `
          <div class="bar-row">
            <div class="bar-row-head">
              <span>${escapeHtml(s.label)}</span>
              <strong>${formatPrice(s.value)}</strong>
            </div>
            <div class="bar-track">
              <div class="bar-fill" style="width:${pct}%;background:${s.color};"></div>
            </div>
          </div>
        `;
        })
        .join('');
    }

    const rankEl = $('report-rankings');
    if (rankEl) {
      const topRests = Array.from(byRest.values())
        .sort((a, b) => b.total - a.total)
        .slice(0, 4);
      const topCours = Array.from(byCour.values())
        .sort((a, b) => b.count - a.count)
        .slice(0, 4);

      if (topRests.length === 0 && topCours.length === 0) {
        rankEl.innerHTML = '<div class="empty-state">Sem pedidos no período selecionado.</div>';
      } else {
        rankEl.innerHTML = [
          ...topRests.map(
            (r) => `
            <div class="list-row">
              <div>
                <div class="list-row-title">${escapeHtml(r.name)}</div>
                <div class="list-row-meta">Estabelecimento • ${r.count} pedido(s)</div>
              </div>
              <strong style="color:#ea1d2c;">${formatPrice(r.total)}</strong>
            </div>
          `,
          ),
          ...topCours.map(
            (c) => `
            <div class="list-row">
              <div>
                <div class="list-row-title">${escapeHtml(c.name)}</div>
                <div class="list-row-meta">Motoboy • ${c.count} corrida(s)</div>
              </div>
              <strong style="color:#16a34a;">${formatPrice(c.total)}</strong>
            </div>
          `,
          ),
        ].join('');
      }
    }
  }

  function downloadCsv(filename, headers, rows) {
    const csvCell = (val) => `"${String(val ?? '').replaceAll('"', '""')}"`;
    const content = [
      headers.map(csvCell).join(';'),
      ...rows.map((r) => r.map(csvCell).join(';')),
    ].join('\r\n');
    const blob = new Blob(['\uFEFF' + content], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = filename;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
    showToast(`Arquivo ${filename} exportado!`, 'success');
  }

  $('btn-export-orders-csv')?.addEventListener('click', () => {
    const list = getFilteredOrdersByPeriod();
    downloadCsv(
      `trazai-pedidos-${mgmtState.reportPeriod}.csv`,
      ['ID', 'Data', 'Cliente', 'Estabelecimento', 'Motoboy', 'Pagamento', 'Total', 'Status'],
      list.map((o) => [
        o.id,
        formatDate(o.createdAt),
        o.customerName || '',
        o.restaurantName || '',
        o.courierName || '',
        o.paymentMethod || '',
        Number(o.total || 0).toFixed(2),
        statusLabel(o.status),
      ]),
    );
  });

  $('btn-export-finance-csv')?.addEventListener('click', () => {
    const list = getFilteredOrdersByPeriod().filter(
      (o) => o.status !== 'cancelado' && o.status !== 'recusado',
    );
    downloadCsv(
      `trazai-financeiro-${mgmtState.reportPeriod}.csv`,
      ['ID', 'Loja', 'KM', 'Total Cliente', 'Loja Liq', 'Motoboy Liq', 'Taxa Cliente', 'Taxa Loja', 'Taxa Motoboy', 'Receita Plataforma'],
      list.map((o) => {
        const f = getOrderFinancials(o);
        return [
          o.id,
          o.restaurantName || '',
          f.distanceKm.toFixed(1),
          f.total.toFixed(2),
          f.restaurantNetPayout.toFixed(2),
          f.courierNetPayout.toFixed(2),
          f.customerPlatformFee.toFixed(2),
          f.restaurantPlatformFee.toFixed(2),
          f.courierPlatformFee.toFixed(2),
          f.platformTotalRevenue.toFixed(2),
        ];
      }),
    );
  });

  $('btn-export-customers-csv')?.addEventListener('click', () => {
    const custs = state.users.filter((u) => !u.accountType || u.accountType === 'cliente');
    downloadCsv(
      'trazai-clientes.csv',
      ['UID', 'Nome', 'Email', 'Telefone', 'Status'],
      custs.map((c) => [c.id, c.name || '', c.email || '', c.phone || '', statusLabel(c.approvalStatus || 'aprovado')]),
    );
  });

  $('btn-export-payouts-csv')?.addEventListener('click', () => {
    downloadCsv(
      'trazai-repasses.csv',
      ['Parceiro', 'Funcao', 'Pais', 'Periodo', 'Destino', 'Valor', 'Status'],
      mgmtState.payouts.filter(matchesCountry).map((p) => [
        p.recipientName,
        p.recipientRole,
        p.countryCode || 'BR',
        p.periodLabel || '',
        p.pixKey || '',
        Number(p.amount || 0).toFixed(2),
        p.status,
      ]),
    );
  });

  $('btn-export-logs-csv')?.addEventListener('click', () => {
    downloadCsv(
      'trazai-auditoria.csv',
      ['Data', 'Acao', 'Tipo', 'Alvo', 'Motivo', 'Admin'],
      state.logs.map((l) => [
        formatDate(l.createdAt),
        l.action || '',
        l.targetType || '',
        l.targetName || '',
        l.reason || '',
        l.adminEmail || '',
      ]),
    );
  });

  $('btn-print-report')?.addEventListener('click', () => window.print());

  // ============================================================
  // 7. Customer Feedback & Reviews (Estabelecimento + Motoboy)
  // ============================================================
  function renderStarsHtml(value) {
    const num = Number(value || 0);
    if (!num) return '<span class="muted">Sem nota</span>';
    let icons = '';
    for (let i = 1; i <= 5; i++) {
      const filled = i <= Math.round(num);
      icons += `<span class="material-symbols-rounded fb-star ${filled ? 'filled' : ''}">${filled ? 'star' : 'star_outline'}</span>`;
    }
    return `<span class="fb-stars-row">${icons}<strong>${num.toFixed(1).replace('.', ',')}</strong></span>`;
  }

  function renderFeedback() {
    const container = $('feedback-container');
    if (!container) return;

    const ratedOrders = state.orders
      .filter((o) => typeof o.rating === 'number' && o.rating > 0)
      .sort((a, b) => {
        const da = a.ratedAt?.toDate ? a.ratedAt.toDate() : a.updatedAt?.toDate ? a.updatedAt.toDate() : new Date(0);
        const dbDate = b.ratedAt?.toDate ? b.ratedAt.toDate() : b.updatedAt?.toDate ? b.updatedAt.toDate() : new Date(0);
        return dbDate - da;
      });

    const storeAvg = ratedOrders.length
      ? ratedOrders.reduce((s, o) => s + Number(o.rating || 0), 0) / ratedOrders.length
      : 0;
    const courierRated = ratedOrders.filter(
      (o) => typeof o.courierRating === 'number' && o.courierRating > 0,
    );
    const courierAvg = courierRated.length
      ? courierRated.reduce((s, o) => s + Number(o.courierRating || 0), 0) / courierRated.length
      : 0;
    const criticalCount = ratedOrders.filter(
      (o) =>
        Number(o.rating || 5) <= 3 ||
        (typeof o.courierRating === 'number' && o.courierRating <= 3),
    ).length;

    if ($('fb-kpi-store-avg')) {
      $('fb-kpi-store-avg').textContent = ratedOrders.length
        ? `${storeAvg.toFixed(1).replace('.', ',')} / 5`
        : '-';
    }
    if ($('fb-kpi-store-sub')) {
      $('fb-kpi-store-sub').textContent = `${ratedOrders.length} avaliação(ões) de lojas`;
    }
    if ($('fb-kpi-courier-avg')) {
      $('fb-kpi-courier-avg').textContent = courierRated.length
        ? `${courierAvg.toFixed(1).replace('.', ',')} / 5`
        : '-';
    }
    if ($('fb-kpi-courier-sub')) {
      $('fb-kpi-courier-sub').textContent = `${courierRated.length} avaliação(ões) de motoboys`;
    }
    if ($('fb-kpi-total')) $('fb-kpi-total').textContent = ratedOrders.length;
    if ($('fb-kpi-alerts')) $('fb-kpi-alerts').textContent = criticalCount;

    // Aggregate top positive & negative checkbox tags
    const posCounts = new Map();
    const negCounts = new Map();
    const courierNegSet = new Set([
      'Atrasou na entrega',
      'Dificuldade na comunicação',
      'Embalagem amassada',
    ]);
    ratedOrders.forEach((o) => {
      (Array.isArray(o.positiveTags) ? o.positiveTags : []).forEach((t) =>
        posCounts.set(t, (posCounts.get(t) || 0) + 1),
      );
      (Array.isArray(o.negativeTags) ? o.negativeTags : []).forEach((t) =>
        negCounts.set(t, (negCounts.get(t) || 0) + 1),
      );
      (Array.isArray(o.courierTags) ? o.courierTags : []).forEach((t) => {
        if (courierNegSet.has(t)) {
          negCounts.set(`Motoboy: ${t}`, (negCounts.get(`Motoboy: ${t}`) || 0) + 1);
        } else {
          posCounts.set(`Motoboy: ${t}`, (posCounts.get(`Motoboy: ${t}`) || 0) + 1);
        }
      });
    });

    const renderTagSummary = (elId, map, cssClass, emptyText) => {
      const el = $(elId);
      if (!el) return;
      const entries = [...map.entries()].sort((a, b) => b[1] - a[1]).slice(0, 8);
      if (entries.length === 0) {
        el.innerHTML = `<span class="muted" style="font-size:13px;">${emptyText}</span>`;
        return;
      }
      el.innerHTML = entries
        .map(
          ([label, count]) => `
          <span class="fb-tag ${cssClass}">
            ${escapeHtml(label)}
            <strong>${count}</strong>
          </span>`,
        )
        .join('');
    };

    renderTagSummary(
      'fb-top-positives',
      posCounts,
      'fb-tag-pos',
      'Nenhum elogio marcado ainda.',
    );
    renderTagSummary(
      'fb-top-negatives',
      negCounts,
      'fb-tag-neg',
      'Nenhum ponto negativo marcado até o momento.',
    );

    const filtered = ratedOrders.filter((o) => {
      const isCritical =
        Number(o.rating || 5) <= 3 ||
        (typeof o.courierRating === 'number' && o.courierRating <= 3);
      if (mgmtState.feedbackFilter === 'positivas' && isCritical) return false;
      if (mgmtState.feedbackFilter === 'criticas' && !isCritical) return false;
      if (
        mgmtState.feedbackFilter === 'comentario' &&
        !(o.reviewComment && o.reviewComment.trim())
      ) {
        return false;
      }
      if (
        mgmtState.feedbackFilter === 'motoboy' &&
        !(typeof o.courierRating === 'number' && o.courierRating > 0)
      ) {
        return false;
      }
      if (mgmtState.feedbackSearch) {
        const hay = [
          o.customerName,
          o.restaurantName,
          o.courierName,
          o.reviewComment,
          ...(Array.isArray(o.positiveTags) ? o.positiveTags : []),
          ...(Array.isArray(o.negativeTags) ? o.negativeTags : []),
          ...(Array.isArray(o.courierTags) ? o.courierTags : []),
        ]
          .filter(Boolean)
          .join(' ')
          .toLowerCase();
        if (!hay.includes(mgmtState.feedbackSearch)) return false;
      }
      return true;
    });

    if (filtered.length === 0) {
      container.innerHTML = `
        <div class="empty-state">
          <strong>Nenhuma avaliação encontrada</strong>
          Assim que os clientes finalizarem e avaliarem seus pedidos no app TrazAi, o feedback detalhado aparecerá aqui.
        </div>
      `;
      return;
    }

    container.innerHTML = filtered
      .map((o) => {
        const shortId = (o.id || '').slice(0, 6).toUpperCase();
        const pos = Array.isArray(o.positiveTags) ? o.positiveTags : [];
        const neg = Array.isArray(o.negativeTags) ? o.negativeTags : [];
        const courierT = Array.isArray(o.courierTags) ? o.courierTags : [];
        const isAlert =
          Number(o.rating || 5) <= 3 ||
          (typeof o.courierRating === 'number' && o.courierRating <= 3);

        return `
        <article class="entity-card ${isAlert ? 'fb-card-alert' : ''}">
          <div class="entity-head">
            <div class="entity-avatar" style="${isAlert ? 'background:#fee2e2;color:#b91c1c;' : 'background:#fef3c7;color:#d97706;'}">
              ${gIcon(isAlert ? 'warning' : 'star', 'avatar-icon')}
            </div>
            <div class="entity-title-wrap">
              <div class="entity-title">${escapeHtml(o.customerName || 'Cliente')}</div>
              <div class="entity-sub">Pedido #${escapeHtml(shortId)} • ${formatDate(o.ratedAt || o.updatedAt || o.createdAt)}</div>
            </div>
          </div>

          <div class="entity-details">
            <div class="detail-line">
              <span class="detail-label">Estabelecimento (${escapeHtml(o.restaurantName || '-')})</span>
              <span class="detail-value">${renderStarsHtml(o.rating)}</span>
            </div>
            ${
              o.courierId || o.courierRating
                ? `
            <div class="detail-line">
              <span class="detail-label">Motoboy (${escapeHtml(o.courierName || 'Entregador')})</span>
              <span class="detail-value">${renderStarsHtml(o.courierRating)}</span>
            </div>`
                : ''
            }
          </div>

          ${
            pos.length || neg.length || courierT.length
              ? `
          <div class="feedback-tags-list">
            ${pos.map((t) => `<span class="fb-tag fb-tag-pos">${gIcon('thumb_up', 'chip-icon')} ${escapeHtml(t)}</span>`).join('')}
            ${neg.map((t) => `<span class="fb-tag fb-tag-neg">${gIcon('thumb_down', 'chip-icon')} ${escapeHtml(t)}</span>`).join('')}
            ${courierT.map((t) => `<span class="fb-tag fb-tag-courier">${gIcon('two_wheeler', 'chip-icon')} ${escapeHtml(t)}</span>`).join('')}
          </div>`
              : ''
          }

          ${
            o.reviewComment && o.reviewComment.trim()
              ? `<blockquote class="fb-comment-quote">"${escapeHtml(o.reviewComment.trim())}"</blockquote>`
              : ''
          }
        </article>
      `;
      })
      .join('');
  }

  $('feedback-filters')?.addEventListener('click', (e) => {
    const btn = e.target.closest('.pill');
    if (!btn) return;
    $('feedback-filters')
      .querySelectorAll('.pill')
      .forEach((p) => p.classList.remove('active'));
    btn.classList.add('active');
    mgmtState.feedbackFilter = btn.dataset.filter;
    renderFeedback();
  });

  $('search-feedback')?.addEventListener('input', (e) => {
    mgmtState.feedbackSearch = e.target.value.trim().toLowerCase();
    renderFeedback();
  });

  $('btn-export-feedback-csv')?.addEventListener('click', () => {
    const rated = state.orders.filter(
      (o) => typeof o.rating === 'number' && o.rating > 0,
    );
    downloadCsv(
      'trazai-avaliacoes-feedback.csv',
      [
        'Data',
        'Pedido',
        'Cliente',
        'Estabelecimento',
        'Estrelas Loja',
        'Motoboy',
        'Estrelas Motoboy',
        'Pontos Positivos',
        'Pontos Negativos',
        'Tags Motoboy',
        'Comentario',
      ],
      rated.map((o) => [
        formatDate(o.ratedAt || o.updatedAt || o.createdAt),
        o.id,
        o.customerName || '',
        o.restaurantName || '',
        Number(o.rating || 0).toFixed(1),
        o.courierName || '',
        typeof o.courierRating === 'number' ? o.courierRating.toFixed(1) : '',
        (Array.isArray(o.positiveTags) ? o.positiveTags : []).join(' | '),
        (Array.isArray(o.negativeTags) ? o.negativeTags : []).join(' | '),
        (Array.isArray(o.courierTags) ? o.courierTags : []).join(' | '),
        o.reviewComment || '',
      ]),
    );
  });

  function renderAllManagement() {
    updateExtraBadges();
    renderBannerFeaturedPicker();
    renderAccounts();
    renderCustomers();
    renderLiveMap();
    renderPayoutRequests();
    renderPayouts();
    renderCoupons();
    renderAnnouncements();
    renderAdminTeam();
    renderReports();
    renderFeedback();
  }

  return {
    getConfig,
    subscribeAll,
    renderAllManagement,
    ensureOpsMap,
    openOrderInterventionModal,
  };
}
