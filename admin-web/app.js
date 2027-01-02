import { initializeApp } from 'https://www.gstatic.com/firebasejs/11.6.0/firebase-app.js';
import { mountDeliveryScene } from './scene3d.js';
import { createManagementController } from './management.js?v=mapa-2';
import { createDashboardController } from './dashboard.js';
import {
  getAuth,
  GoogleAuthProvider,
  onAuthStateChanged,
  signInWithEmailAndPassword,
  signInWithPopup,
  signInWithRedirect,
  createUserWithEmailAndPassword,
  signOut,
} from 'https://www.gstatic.com/firebasejs/11.6.0/firebase-auth.js';
import {
  getFirestore,
  collection,
  doc,
  onSnapshot,
  updateDoc,
  deleteDoc,
  addDoc,
  getDoc,
  getDocs,
  query,
  where,
  orderBy,
  limit,
  serverTimestamp,
  writeBatch,
} from 'https://www.gstatic.com/firebasejs/11.6.0/firebase-firestore.js';

const firebaseConfig = {
  apiKey: 'AIzaSyA4ng_2QXGucTFIxeV-IM7s1ZSBG6goqMQ',
  appId: '1:778439872636:web:bb353dca181a2abec539f9',
  messagingSenderId: '778439872636',
  projectId: 'saborja-delivery-582',
  authDomain: 'saborja-delivery-582.firebaseapp.com',
  storageBucket: 'saborja-delivery-582.firebasestorage.app',
};

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);

// ============================================================
// Theme (Light / Dark Obsidian)
// ============================================================
function applyAdminTheme(mode) {
  const isDark = mode === 'dark';
  document.documentElement.toggleAttribute('data-theme', false);
  if (isDark) document.documentElement.setAttribute('data-theme', 'dark');
  const icon = document.getElementById('theme-toggle-icon');
  if (icon) icon.textContent = isDark ? 'light_mode' : 'dark_mode';
  const btn = document.getElementById('btn-theme-toggle');
  if (btn) {
    btn.setAttribute('aria-pressed', String(isDark));
    btn.title = isDark ? 'Mudar para modo claro' : 'Mudar para modo escuro';
  }
  window.dispatchEvent(new CustomEvent('trazai-theme-changed', { detail: { isDark } }));
}

(function initAdminTheme() {
  let saved = null;
  try {
    saved = localStorage.getItem('trazai_admin_theme');
  } catch (_) {}
  const initial = saved
    ? saved
    : window.matchMedia?.('(prefers-color-scheme: dark)').matches
      ? 'dark'
      : 'light';
  applyAdminTheme(initial);
  document.getElementById('btn-theme-toggle')?.addEventListener('click', () => {
    const next = document.documentElement.getAttribute('data-theme') === 'dark' ? 'light' : 'dark';
    try {
      localStorage.setItem('trazai_admin_theme', next);
    } catch (_) {}
    applyAdminTheme(next);
  });
})();

// ============================================================
// State
// ============================================================
const state = {
  authMode: 'login',
  currentSection: 'dashboard',
  region: 'ALL',
  user: null,
  users: [],
  restaurants: [],
  dishes: [],
  orders: [],
  tickets: [],
  logs: [],
  filters: {
    approvals: 'pendente',
    restaurants: 'todos',
    motoboys: 'todos',
    orders: 'todos',
    support: 'abertos',
  },
  search: {
    approvals: '',
    restaurants: '',
    motoboys: '',
    orders: '',
    support: '',
  },
  unsubscribers: [],
  activeSupportTicketId: null,
  supportMessagesUnsub: null,
  pendingModalAction: null,
  scenes: { auth: null, dashboard: null },
  animatedOnce: false,
};

// ============================================================
// GSAP Motion Engine (gsap-core + gsap-timeline + gsap-performance + motion-design)
// ============================================================
const prefersReducedMotion = () =>
  window.matchMedia('(prefers-reduced-motion: reduce)').matches;

function hasGsap() {
  return typeof window.gsap !== 'undefined';
}

function initGsapDefaults() {
  if (!hasGsap()) return;
  window.gsap.defaults({ duration: 0.34, ease: 'power3.out' });
}

function animateAuthEntrance() {
  if (!hasGsap() || prefersReducedMotion()) return;
  const tl = window.gsap.timeline({ defaults: { ease: 'power3.out' } });
  tl.addLabel('intro', 0)
    .fromTo(
      '.auth-showcase > *',
      { y: 18, autoAlpha: 0 },
      { y: 0, autoAlpha: 1, duration: 0.42, stagger: 0.06, overwrite: 'auto' },
      'intro',
    )
    .fromTo(
      '.auth-card',
      { y: 22, scale: 0.98, autoAlpha: 0 },
      { y: 0, scale: 1, autoAlpha: 1, duration: 0.45, overwrite: 'auto', clearProps: 'transform' },
      'intro+=0.08',
    );
}

function animateDashboardEntrance() {
  if (!hasGsap() || prefersReducedMotion()) return;
  const tl = window.gsap.timeline({ defaults: { ease: 'power3.out' } });
  tl.addLabel('hero', 0)
    .fromTo(
      '.hero-ops-banner',
      { y: 16, autoAlpha: 0 },
      { y: 0, autoAlpha: 1, duration: 0.4, overwrite: 'auto', clearProps: 'transform' },
      'hero',
    )
    .fromTo(
      '.kpi-card',
      { y: 16, autoAlpha: 0 },
      { y: 0, autoAlpha: 1, duration: 0.32, stagger: 0.05, overwrite: 'auto', clearProps: 'transform' },
      'hero+=0.08',
    )
    .fromTo(
      '#section-dashboard .panel',
      { y: 14, autoAlpha: 0 },
      { y: 0, autoAlpha: 1, duration: 0.32, stagger: 0.06, overwrite: 'auto', clearProps: 'transform' },
      'hero+=0.16',
    );
}

function animateSectionReveal(sectionId) {
  if (!hasGsap() || prefersReducedMotion()) return;
  const sec = $(`section-${sectionId}`);
  if (!sec) return;
  const targets = sec.querySelectorAll('.hero-ops-banner, .kpi-card, .panel, .entity-card');
  if (!targets.length) return;
  // Cap stagger budget under 360ms (motion-design 1/3 rule)
  const visibleBatch = Array.from(targets).slice(0, 12);
  window.gsap.fromTo(
    visibleBatch,
    { y: 14, autoAlpha: 0 },
    {
      y: 0,
      autoAlpha: 1,
      duration: 0.3,
      stagger: { amount: Math.min(0.24, visibleBatch.length * 0.035) },
      ease: 'power3.out',
      overwrite: 'auto',
      clearProps: 'transform',
    },
  );
}

function animateModalOpen(modalEl) {
  if (!hasGsap() || prefersReducedMotion()) return;
  const card = modalEl.querySelector('.modal-card');
  if (!card) return;
  window.gsap.fromTo(
    card,
    { y: 16, scale: 0.96, autoAlpha: 0 },
    { y: 0, scale: 1, autoAlpha: 1, duration: 0.28, ease: 'back.out(1.25)', overwrite: 'auto', clearProps: 'transform' },
  );
}

function animateErrorShake(el) {
  if (!el || !hasGsap() || prefersReducedMotion()) return;
  window.gsap.fromTo(
    el,
    { x: 0 },
    {
      keyframes: [{ x: -10 }, { x: 10 }, { x: -7 }, { x: 7 }, { x: -3 }, { x: 0 }],
      duration: 0.36,
      ease: 'power2.inOut',
      overwrite: 'auto',
      clearProps: 'transform',
    },
  );
}

function ensureAuthScene() {
  if (state.scenes.auth) return;
  const el = $('auth-scene-3d');
  if (el && el.offsetParent !== null) {
    try {
      state.scenes.auth = mountDeliveryScene(el, { compact: false });
    } catch (e) {
      console.warn('3D auth scene fallback:', e);
    }
  }
}

function ensureDashboardScene() {
  if (state.scenes.dashboard) return;
  const el = $('dashboard-scene-3d');
  if (el && el.offsetParent !== null) {
    try {
      state.scenes.dashboard = mountDeliveryScene(el, { compact: true });
    } catch (e) {
      console.warn('3D dashboard scene fallback:', e);
    }
  }
}

// ============================================================
// DOM Helpers
// ============================================================
const $ = (id) => document.getElementById(id);

function gIcon(name, cls = 'btn-icon') {
  return `<span class="material-symbols-rounded ${cls}">${name}</span>`;
}

function escapeHtml(str) {
  return String(str ?? '')
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function formatPrice(value, countryCode = null) {
  const num = Number(value || 0);
  const code = countryCode
    ? String(countryCode).toUpperCase()
    : state.region === 'PT'
      ? 'PT'
      : 'BR';
  const symbol = code === 'PT' ? '€ ' : 'R$ ';
  return symbol + num.toFixed(2).replace('.', ',');
}

function matchesRegion(item) {
  if (state.region === 'ALL') return true;
  const code = (item?.countryCode || 'BR').toUpperCase();
  return code === state.region;
}

function countryBadgeHtml(countryCode) {
  const code = (countryCode || 'BR').toUpperCase() === 'PT' ? 'PT' : 'BR';
  return `<span class="country-chip country-${code.toLowerCase()}">${code === 'PT' ? 'PT • €' : 'BR • R$'}</span>`;
}

function formatPaymentLabel(method) {
  const m = String(method || '').toLowerCase();
  if (m === 'mbway') return 'MB WAY';
  if (m === 'multibanco') return 'Multibanco';
  if (m === 'pix') return 'PIX';
  if (m === 'cartao_credito') return 'Cartão Crédito';
  if (m === 'cartao_debito') return 'Cartão Débito';
  if (m === 'dinheiro') return 'Dinheiro';
  return (method || '').toUpperCase();
}

function formatDate(ts) {
  if (!ts) return '—';
  const d = typeof ts.toDate === 'function' ? ts.toDate() : new Date(ts);
  if (Number.isNaN(d.getTime())) return '—';
  return d.toLocaleString('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  });
}

function round2(n) {
  return Math.round(Number(n || 0) * 100) / 100;
}

function getOrderFinancials(o) {
  const subtotal = Number(o.subtotal || 0);
  const discount = Number(o.discount || 0);
  const itemsBase = Math.max(0, round2(subtotal - discount));
  const feeBase = round2(itemsBase + Math.max(0, Math.min(discount, Number(o.restaurantDiscount || 0))));
  const distanceKm = Number(o.distanceKm || 2.5);
  const deliveryFee =
    o.deliveryFee != null
      ? Number(o.deliveryFee)
      : round2(Math.max(5, 4 + distanceKm * 2));

  const customerPlatformFee =
    o.customerPlatformFee != null
      ? Number(o.customerPlatformFee)
      : round2((feeBase + deliveryFee) * 0.1);
  const restaurantPlatformFee =
    o.restaurantPlatformFee != null
      ? Number(o.restaurantPlatformFee)
      : round2(feeBase * 0.1);
  const courierPlatformFee =
    o.courierPlatformFee != null
      ? Number(o.courierPlatformFee)
      : round2(deliveryFee * 0.1);
  const restaurantNetPayout =
    o.restaurantNetPayout != null
      ? Number(o.restaurantNetPayout)
      : Number(o.restaurantNetAmount ?? round2(Math.max(0, itemsBase - restaurantPlatformFee)));
  const courierTip = Number(o.courierTip || 0);
  const courierNetPayout =
    o.courierNetPayout != null
      ? Number(o.courierNetPayout)
      : round2(Number(o.courierNetAmount ?? Math.max(0, deliveryFee - courierPlatformFee)) + courierTip);
  const platformTotalRevenue =
    o.platformTotalRevenue != null
      ? Number(o.platformTotalRevenue)
      : round2(customerPlatformFee + restaurantPlatformFee + courierPlatformFee);

  return {
    distanceKm,
    deliveryFee,
    customerPlatformFee,
    restaurantPlatformFee,
    courierPlatformFee,
    restaurantNetPayout,
    courierNetPayout,
    platformTotalRevenue,
    total: Number(o.total || round2(itemsBase + deliveryFee + customerPlatformFee)),
  };
}

function getPartnerApprovalStatus(docData) {
  return docData.approvalStatus || 'aprovado';
}

function statusLabel(status) {
  const map = {
    aprovado: 'Aprovado',
    pendente: 'Pendente',
    recusado: 'Recusado',
    suspenso: 'Suspenso',
    aguardando_restaurante: 'Aguardando estabelecimento',
    aceito: 'Aceito',
    preparando: 'Separando pedido',
    pronto_para_entrega: 'Aguardando motoboy',
    a_caminho: 'A caminho',
    entregue: 'Entregue',
    cancelado: 'Cancelado',
    aberto: 'Aberto',
    em_atendimento: 'Em atendimento',
    resolvido: 'Resolvido',
    fechado: 'Fechado',
  };
  return map[status] || status;
}

function showToast(message, type = 'default') {
  const el = document.createElement('div');
  el.className = `toast ${type}`;
  el.textContent = message;
  $('toast-container').appendChild(el);
  if (hasGsap() && !prefersReducedMotion()) {
    window.gsap.fromTo(
      el,
      { x: 24, autoAlpha: 0 },
      { x: 0, autoAlpha: 1, duration: 0.24, ease: 'power3.out' },
    );
  }
  setTimeout(() => {
    if (hasGsap() && !prefersReducedMotion()) {
      window.gsap.to(el, {
        x: 16,
        autoAlpha: 0,
        duration: 0.18,
        ease: 'power2.in',
        onComplete: () => el.remove(),
      });
    } else {
      el.remove();
    }
  }, 3400);
}

// ============================================================
// Audit Logging
// ============================================================
async function writeAuditLog({ action, targetType, targetId, targetName, reason = '' }) {
  if (!state.user) return;
  try {
    await addDoc(collection(db, 'admin_logs'), {
      action: String(action).slice(0, 60),
      targetType,
      targetId: String(targetId).slice(0, 128),
      targetName: String(targetName || 'Sem nome').slice(0, 150),
      reason: String(reason || '').slice(0, 300),
      adminUid: state.user.uid,
      adminEmail: state.user.email || state.user.uid,
      createdAt: serverTimestamp(),
    });
  } catch (err) {
    console.warn('Falha ao registrar log de auditoria:', err);
  }
}

// ============================================================
// Modal Controller
// ============================================================
function openActionModal({
  title,
  description,
  confirmLabel,
  confirmClass = 'btn-primary',
  requireReason = false,
  showReason = false,
  presets = [],
  onConfirm,
}) {
  $('modal-title').textContent = title;
  $('modal-description').textContent = description;

  const confirmBtn = $('modal-confirm');
  confirmBtn.textContent = confirmLabel;
  confirmBtn.className = `btn ${confirmClass}`;

  const reasonWrap = $('modal-reason-wrap');
  const reasonInput = $('modal-reason-input');
  const presetsWrap = $('modal-presets');

  reasonInput.value = '';
  presetsWrap.innerHTML = '';

  if (showReason || requireReason) {
    reasonWrap.classList.remove('hidden');
    presets.forEach((preset) => {
      const chip = document.createElement('button');
      chip.type = 'button';
      chip.className = 'preset-chip';
      chip.textContent = preset;
      chip.addEventListener('click', () => {
        reasonInput.value = preset;
        reasonInput.focus();
      });
      presetsWrap.appendChild(chip);
    });
  } else {
    reasonWrap.classList.add('hidden');
  }

  state.pendingModalAction = { requireReason, onConfirm };
  $('action-modal').classList.remove('hidden');
  animateModalOpen($('action-modal'));
}

function closeActionModal() {
  $('action-modal').classList.add('hidden');
  state.pendingModalAction = null;
}

$('modal-close').addEventListener('click', closeActionModal);
$('modal-cancel').addEventListener('click', closeActionModal);
$('action-modal').addEventListener('click', (e) => {
  if (e.target === $('action-modal')) closeActionModal();
});

$('modal-confirm').addEventListener('click', async () => {
  const pending = state.pendingModalAction;
  if (!pending) return;

  const reason = $('modal-reason-input').value.trim();
  if (pending.requireReason && reason.length < 3) {
    showToast('Informe o motivo antes de confirmar.', 'error');
    $('modal-reason-input').focus();
    return;
  }

  const btn = $('modal-confirm');
  btn.disabled = true;
  try {
    await pending.onConfirm(reason);
    closeActionModal();
  } catch (err) {
    console.error(err);
    showToast('Erro ao executar ação. Verifique suas permissões de admin.', 'error');
  } finally {
    btn.disabled = false;
  }
});

// Restaurant Menu Modal
function openMenuModal(restaurant) {
  const dishes = state.dishes.filter((d) => d.restaurantId === restaurant.id);
  $('menu-modal-title').textContent = `Catálogo • ${restaurant.name}`;
  $('menu-modal-sub').textContent = `${dishes.length} item(ns) cadastrado(s) neste estabelecimento`;

  const container = $('menu-modal-list');
  if (dishes.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <strong>Catálogo vazio</strong>
        Este estabelecimento ainda não cadastrou produtos.
      </div>
    `;
  } else {
    container.innerHTML = dishes
      .map(
        (dish) => `
      <div class="list-row">
        <div class="list-row-main">
          <div class="entity-avatar">
            ${dish.imageUrl ? `<img src="${escapeHtml(dish.imageUrl)}" alt="${escapeHtml(dish.name)}" />` : gIcon('restaurant_menu', 'avatar-icon')}
          </div>
          <div>
            <div class="list-row-title">${escapeHtml(dish.name)}</div>
            <div class="list-row-meta">
              ${escapeHtml(dish.category)} • ${formatPrice(dish.price)} •
              ${dish.available === false ? 'Indisponível' : 'Disponível'}
            </div>
          </div>
        </div>
        <button class="btn btn-danger-outline btn-sm" data-delete-dish="${escapeHtml(dish.id)}" type="button">
          Apagar item
        </button>
      </div>
    `,
      )
      .join('');

    container.querySelectorAll('[data-delete-dish]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const dishId = btn.dataset.deleteDish;
        const dish = state.dishes.find((d) => d.id === dishId);
        if (!dish) return;
        openActionModal({
          title: 'Apagar item do catálogo?',
          description: `O item "${dish.name}" será removido permanentemente do catálogo de ${restaurant.name}.`,
          confirmLabel: 'Apagar item',
          confirmClass: 'btn-danger',
          onConfirm: async () => {
            await deleteDoc(doc(db, 'dishes', dish.id));
            await writeAuditLog({
              action: 'Apagou item do catálogo',
              targetType: 'prato',
              targetId: dish.id,
              targetName: `${dish.name} (${restaurant.name})`,
            });
            showToast(`Item "${dish.name}" apagado.`, 'success');
            openMenuModal(restaurant);
          },
        });
      });
    });
  }

  $('menu-modal').classList.remove('hidden');
  animateModalOpen($('menu-modal'));
}

$('menu-modal-close').addEventListener('click', () => $('menu-modal').classList.add('hidden'));
$('menu-modal').addEventListener('click', (e) => {
  if (e.target === $('menu-modal')) $('menu-modal').classList.add('hidden');
});

// ============================================================
// Moderation Mutations (Firestore)
// ============================================================
async function updatePartnerApproval(userDoc, nextStatus, reason = '') {
  await updateDoc(doc(db, 'users', userDoc.id), {
    approvalStatus: nextStatus,
    approvalReason: reason || null,
    approvalUpdatedAt: serverTimestamp(),
    approvalUpdatedBy: state.user?.email || state.user?.uid || 'admin',
    updatedAt: serverTimestamp(),
  });

  const actionLabels = {
    aprovado: 'Aprovou parceiro',
    recusado: 'Recusou cadastro',
    suspenso: 'Suspendeu parceiro',
    pendente: 'Retornou para análise',
  };

  await writeAuditLog({
    action: actionLabels[nextStatus] || `Alterou status para ${nextStatus}`,
    targetType: userDoc.accountType === 'motoboy' ? 'motoboy' : 'restaurante',
    targetId: userDoc.id,
    targetName: userDoc.name || userDoc.email || userDoc.id,
    reason,
  });

  showToast(`${userDoc.name || 'Parceiro'} atualizado para "${statusLabel(nextStatus)}".`, 'success');
}

async function updateRestaurantStatus(restaurant, nextStatus, reason = '') {
  await updateDoc(doc(db, 'restaurants', restaurant.id), {
    approvalStatus: nextStatus,
    approvalReason: reason || null,
    approvalUpdatedAt: serverTimestamp(),
    approvalUpdatedBy: state.user?.email || state.user?.uid || 'admin',
    updatedAt: serverTimestamp(),
  });

  await writeAuditLog({
    action: nextStatus === 'aprovado' ? 'Ativou estabelecimento' : 'Suspendeu estabelecimento',
    targetType: 'estabelecimento',
    targetId: restaurant.id,
    targetName: restaurant.name,
    reason,
  });

  showToast(`Estabelecimento "${restaurant.name}" marcado como ${statusLabel(nextStatus)}.`, 'success');
}

async function deleteRestaurantCascade(restaurant, reason = '') {
  // 1. Apaga todos os pratos daquele estabelecimento em lote
  const dishSnap = await getDocs(
    query(collection(db, 'dishes'), where('restaurantId', '==', restaurant.id)),
  );
  const batch = writeBatch(db);
  dishSnap.forEach((d) => batch.delete(d.ref));
  batch.delete(doc(db, 'restaurants', restaurant.id));
  await batch.commit();

  await writeAuditLog({
    action: `Apagou estabelecimento (${dishSnap.size} produtos removidos)`,
    targetType: 'estabelecimento',
    targetId: restaurant.id,
    targetName: restaurant.name,
    reason,
  });

  showToast(`Estabelecimento "${restaurant.name}" e ${dishSnap.size} item(ns) apagados.`, 'success');
}

// ============================================================
// Auth Flow
// ============================================================
function setAuthError(msg) {
  const box = $('auth-error');
  if (!msg) {
    box.classList.add('hidden');
    box.textContent = '';
    return;
  }
  box.textContent = msg;
  box.classList.remove('hidden');
  animateErrorShake($('auth-form'));
}

$('tab-login').addEventListener('click', () => {
  state.authMode = 'login';
  $('tab-login').classList.add('active');
  $('tab-register').classList.remove('active');
  $('auth-submit').textContent = 'Entrar no Painel de Gestão';
  setAuthError('');
});

$('tab-register').addEventListener('click', () => {
  state.authMode = 'register';
  $('tab-register').classList.add('active');
  $('tab-login').classList.remove('active');
  $('auth-submit').textContent = 'Criar conta de Administrador';
  setAuthError('');
});

$('auth-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  setAuthError('');
  const email = $('auth-email').value.trim();
  const password = $('auth-password').value;
  const submitBtn = $('auth-submit');

  submitBtn.disabled = true;
  try {
    if (state.authMode === 'register') {
      await createUserWithEmailAndPassword(auth, email, password);
    } else {
      await signInWithEmailAndPassword(auth, email, password);
    }
  } catch (err) {
    const code = err?.code || '';
    if (code === 'auth/invalid-credential' || code === 'auth/wrong-password' || code === 'auth/user-not-found') {
      setAuthError('E-mail ou senha inválidos. Se for o primeiro acesso, use a aba "Primeiro acesso Admin".');
    } else if (code === 'auth/email-already-in-use') {
      setAuthError('Este e-mail já possui conta. Use a aba "Entrar".');
    } else if (code === 'auth/weak-password') {
      setAuthError('A senha deve ter pelo menos 6 caracteres.');
    } else {
      setAuthError(`Não foi possível autenticar (${code || err.message}).`);
    }
  } finally {
    submitBtn.disabled = false;
  }
});

$('btn-auth-google')?.addEventListener('click', async () => {
  setAuthError('');
  const btn = $('btn-auth-google');
  if (btn) btn.disabled = true;
  const provider = new GoogleAuthProvider();
  provider.setCustomParameters({ prompt: 'select_account' });
  try {
    await signInWithPopup(auth, provider);
  } catch (err) {
    const code = err?.code || '';
    if (code === 'auth/popup-blocked') {
      await signInWithRedirect(auth, provider);
      return;
    }
    if (code !== 'auth/popup-closed-by-user' && code !== 'auth/cancelled-popup-request') {
      setAuthError(`Não foi possível entrar com Google (${code || err.message}).`);
    }
  } finally {
    if (btn) btn.disabled = false;
  }
});

$('btn-logout').addEventListener('click', async () => {
  clearSubscriptions();
  await signOut(auth);
});

const mgmt = createManagementController({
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
});

const dashboardCtrl = createDashboardController({
  state,
  $,
  gIcon,
  escapeHtml,
  formatPrice,
  getOrderFinancials,
});

// ============================================================
// Real-time Subscriptions
// ============================================================
function clearSubscriptions() {
  state.unsubscribers.forEach((unsub) => {
    try {
      unsub();
    } catch (_) {}
  });
  state.unsubscribers = [];
}

function startSubscriptions() {
  clearSubscriptions();

  const onPermDenied = async (err) => {
    console.error('Firestore listener error:', err);
    if (err?.code === 'permission-denied') {
      const currentUser = auth.currentUser;
      const unverified = Boolean(currentUser && !currentUser.emailVerified);
      clearSubscriptions();
      await signOut(auth);
      setAuthError(
        unverified
          ? 'Verifique o e-mail da sua conta ou entre com uma conta Google autorizada.'
          : 'Esta conta não tem permissão de administrador. Confirme o e-mail da conta autorizada ou solicite acesso à equipe.',
      );
    }
  };

  state.unsubscribers.push(
    onSnapshot(
      collection(db, 'users'),
      (snap) => {
        state.users = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
        renderAll();
      },
      onPermDenied,
    ),
  );

  state.unsubscribers.push(
    onSnapshot(
      collection(db, 'restaurants'),
      (snap) => {
        state.restaurants = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
        renderAll();
      },
      onPermDenied,
    ),
  );

  state.unsubscribers.push(
    onSnapshot(
      collection(db, 'dishes'),
      (snap) => {
        state.dishes = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
        renderAll();
      },
      onPermDenied,
    ),
  );

  state.unsubscribers.push(
    onSnapshot(
      collection(db, 'orders'),
      (snap) => {
        state.orders = snap.docs
          .map((d) => ({ id: d.id, ...d.data() }))
          .sort((a, b) => {
            const ta = a.createdAt?.toMillis?.() || 0;
            const tb = b.createdAt?.toMillis?.() || 0;
            return tb - ta;
          });
        renderAll();
      },
      onPermDenied,
    ),
  );

  state.unsubscribers.push(
    onSnapshot(
      collection(db, 'support_tickets'),
      (snap) => {
        state.tickets = snap.docs
          .map((d) => ({ id: d.id, ...d.data() }))
          .sort((a, b) => {
            const ta = a.updatedAt?.toMillis?.() || a.createdAt?.toMillis?.() || 0;
            const tb = b.updatedAt?.toMillis?.() || b.createdAt?.toMillis?.() || 0;
            return tb - ta;
          });
        renderKPIsAndBadges();
        renderSupport();
        if (state.activeSupportTicketId) {
          const current = state.tickets.find((t) => t.id === state.activeSupportTicketId);
          if (current) updateSupportModalHeader(current);
        }
      },
      onPermDenied,
    ),
  );

  state.unsubscribers.push(
    onSnapshot(
      query(collection(db, 'admin_logs'), orderBy('createdAt', 'desc'), limit(80)),
      (snap) => {
        state.logs = snap.docs.map((d) => ({ id: d.id, ...d.data() }));
        renderLogs();
      },
      (err) => {
        console.warn('Logs listener warning:', err);
      },
    ),
  );

  mgmt.subscribeAll(state.unsubscribers);
}

const mobileMenu = window.matchMedia('(max-width: 820px)');
const menuToggle = $('btn-toggle-menu');

function setMenuOpen(open) {
  const sidebar = $('sidebar');
  const visible = open && mobileMenu.matches;
  sidebar.classList.toggle('open', visible);
  sidebar.inert = mobileMenu.matches && !visible;
  document.querySelector('.main-area').inert = visible;
  $('menu-backdrop').hidden = !visible;
  menuToggle.setAttribute('aria-expanded', String(visible));
  if (visible) sidebar.querySelector('.nav-item.active')?.focus();
}

function closeMenu() {
  setMenuOpen(false);
  menuToggle.focus();
}

setMenuOpen(false);
mobileMenu.addEventListener('change', () => setMenuOpen(false));
menuToggle.addEventListener('click', () => setMenuOpen(true));
$('menu-backdrop').addEventListener('click', closeMenu);
document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape' && $('sidebar').classList.contains('open')) closeMenu();
});

onAuthStateChanged(auth, (user) => {
  initGsapDefaults();
  state.user = user;
  if (user) {
    $('auth-view').classList.add('hidden');
    $('app-view').classList.remove('hidden');
    $('admin-email-label').textContent = user.email || user.uid;
    startSubscriptions();
    if (sessionStorage.getItem('trazai-section') === 'payouts') navigateTo('payouts');
    requestAnimationFrame(() => {
      ensureDashboardScene();
      if (!state.animatedOnce) {
        state.animatedOnce = true;
        animateDashboardEntrance();
      }
    });
  } else {
    clearSubscriptions();
    setMenuOpen(false);
    state.animatedOnce = false;
    $('app-view').classList.add('hidden');
    $('auth-view').classList.remove('hidden');
    requestAnimationFrame(() => {
      ensureAuthScene();
      animateAuthEntrance();
    });
  }
});

// ============================================================
// Navigation & Filters
// ============================================================
const sectionMeta = {
  dashboard: ['Dashboard', 'Painel executivo em tempo real da operação TrazAi'],
  approvals: ['Fila de Aprovação', 'Aprove, recuse ou suspenda cadastros de estabelecimentos e motoboys'],
  accounts: ['Contas Cadastradas', 'Gestão Master de usuários comuns, motoboys e estabelecimentos (modificar, suspender e excluir)'],
  restaurants: ['Estabelecimentos', 'Ative, suspenda, inspecione catálogos ou apague lojas'],
  motoboys: ['Motoboys', 'Controle de entregadores, veículos, placas e desempenho'],
  customers: ['Clientes & Antifraude', 'Histórico de pedidos, score de cancelamentos e bloqueio preventivo'],
  orders: ['Pedidos ao Vivo', 'Monitoramento completo e intervenção administrativa em pedidos'],
  map: ['Mapa Operacional ao Vivo', 'Localização em tempo real de motoboys em rota, lojas e entregas'],
  finance: ['Ganhos da Plataforma', 'Extrato das comissões sobre cliente, estabelecimento e motoboy'],
  payouts: ['Repasses (PIX / IBAN)', 'Controle de fechamentos e pagamentos líquidos no Brasil e em Portugal'],
  coupons: ['Cupons & Banners', 'Cupons promocionais ativos, banner principal da Home e lojas em destaque'],
  settings: ['Tarifas & Operação', 'Comissões editáveis, frete por km, tarifa dinâmica e modo manutenção'],
  team: ['Equipe & Comunicados', 'Administradores por função (RBAC) e avisos em massa para o aplicativo'],
  reports: ['Relatórios & Exportação', 'Filtros por período, gráficos financeiros, rankings, CSV e PDF'],
  support: ['Suporte / SAC', 'Atendimento aos chamados de ajuda abertos pelos usuários'],
  feedback: ['Avaliações & Feedback', 'Notas em estrelas e checkboxes de satisfação para estabelecimentos e motoboys'],
  logs: ['Auditoria', 'Histórico de decisões tomadas pelos administradores'],
};

function navigateTo(section) {
  state.currentSection = section;
  sessionStorage.setItem('trazai-section', section);
  document.querySelectorAll('.nav-item').forEach((item) => {
    const current = item.dataset.section === section;
    item.classList.toggle('active', current);
    if (current) item.setAttribute('aria-current', 'page');
    else item.removeAttribute('aria-current');
  });
  document.querySelectorAll('.page-section').forEach((sec) => {
    sec.classList.toggle('active', sec.id === `section-${section}`);
  });
  const [title, sub] = sectionMeta[section] || ['Gestão', ''];
  $('page-title').textContent = title;
  $('page-subtitle').textContent = sub;
  const fromMenu = $('sidebar').classList.contains('open');
  setMenuOpen(false);
  document.querySelector('.content-scroll').scrollTop = 0;
  window.scrollTo(0, 0);
  if (fromMenu) $('page-title').focus({ preventScroll: true });
  if (section === 'dashboard') {
    requestAnimationFrame(ensureDashboardScene);
  }
  if (section === 'map') {
    requestAnimationFrame(() => mgmt.ensureOpsMap());
  }
  animateSectionReveal(section);
}

document.querySelectorAll('.nav-item').forEach((btn) => {
  btn.addEventListener('click', () => navigateTo(btn.dataset.section));
});

document.querySelectorAll('[data-goto]').forEach((btn) => {
  btn.addEventListener('click', () => navigateTo(btn.dataset.goto));
});

function bindFilterPills(containerId, key, renderFn) {
  $(containerId).querySelectorAll('.pill').forEach((pill) => {
    pill.addEventListener('click', () => {
      state.filters[key] = pill.dataset.filter;
      $(containerId)
        .querySelectorAll('.pill')
        .forEach((p) => p.classList.toggle('active', p === pill));
      renderFn();
    });
  });
}

bindFilterPills('approval-filters', 'approvals', renderApprovals);
bindFilterPills('restaurant-filters', 'restaurants', renderRestaurants);
$('global-region-select')?.addEventListener('change', (e) => {
  state.region = e.target.value || 'ALL';
  renderAll();
  if (state.currentSection === 'map') {
    $('btn-map-fit')?.click();
  }
});

bindFilterPills('motoboy-filters', 'motoboys', renderMotoboys);
bindFilterPills('order-filters', 'orders', renderOrders);
bindFilterPills('support-filters', 'support', renderSupport);

$('approval-search').addEventListener('input', (e) => {
  state.search.approvals = e.target.value.trim().toLowerCase();
  renderApprovals();
});
$('restaurant-search').addEventListener('input', (e) => {
  state.search.restaurants = e.target.value.trim().toLowerCase();
  renderRestaurants();
});
$('motoboy-search').addEventListener('input', (e) => {
  state.search.motoboys = e.target.value.trim().toLowerCase();
  renderMotoboys();
});
$('order-search').addEventListener('input', (e) => {
  state.search.orders = e.target.value.trim().toLowerCase();
  renderOrders();
});
$('support-search').addEventListener('input', (e) => {
  state.search.support = e.target.value.trim().toLowerCase();
  renderSupport();
});

// ============================================================
// Render Functions
// ============================================================
function getPartners() {
  return state.users
    .filter((u) => u.accountType === 'restaurante' || u.accountType === 'motoboy')
    .sort((a, b) => {
      const sa = getPartnerApprovalStatus(a) === 'pendente' ? 0 : 1;
      const sb = getPartnerApprovalStatus(b) === 'pendente' ? 0 : 1;
      if (sa !== sb) return sa - sb;
      const ta = a.createdAt?.toMillis?.() || a.updatedAt?.toMillis?.() || 0;
      const tb = b.createdAt?.toMillis?.() || b.updatedAt?.toMillis?.() || 0;
      return tb - ta;
    });
}

function renderAll() {
  renderKPIsAndBadges();
  renderDashboard();
  dashboardCtrl.renderExecutiveDashboard();
  renderApprovals();
  renderRestaurants();
  renderMotoboys();
  renderOrders();
  renderFinance();
  renderSupport();
  renderLogs();
  mgmt.renderAllManagement();
}

function renderKPIsAndBadges() {
  const partners = getPartners();
  const pendingPartners = partners.filter((p) => getPartnerApprovalStatus(p) === 'pendente');
  const activeRestaurants = state.restaurants.filter((r) => (r.approvalStatus || 'aprovado') === 'aprovado');
  const motoboys = partners.filter((p) => p.accountType === 'motoboy');
  const approvedMotoboys = motoboys.filter((m) => getPartnerApprovalStatus(m) === 'aprovado');

  const validOrders = state.orders.filter(
    (o) => matchesRegion(o) && o.status !== 'cancelado' && o.status !== 'recusado',
  );
  let gmv = 0;
  let customerFees = 0;
  let restaurantFees = 0;
  let courierFees = 0;
  let platformTotal = 0;

  for (const o of validOrders) {
    const fin = getOrderFinancials(o);
    gmv += fin.total;
    customerFees += fin.customerPlatformFee;
    restaurantFees += fin.restaurantPlatformFee;
    courierFees += fin.courierPlatformFee;
    platformTotal += fin.platformTotalRevenue;
  }

  $('kpi-pending').textContent = String(pendingPartners.length);
  $('kpi-pending-sub').textContent =
    pendingPartners.length === 0
      ? 'Fila zerada! Tudo analisado.'
      : `${pendingPartners.filter((p) => p.accountType === 'restaurante').length} restaurante(s) • ${
          pendingPartners.filter((p) => p.accountType === 'motoboy').length
        } motoboy(s)`;

  $('kpi-restaurants').textContent = String(activeRestaurants.length);
  $('kpi-restaurants-sub').textContent = `${state.restaurants.length} estabelecimento(s) cadastrado(s)`;

  $('kpi-motoboys').textContent = String(approvedMotoboys.length);
  $('kpi-motoboys-sub').textContent = `${motoboys.length} entregador(es) cadastrado(s)`;

  $('kpi-platform-revenue').textContent = formatPrice(platformTotal);
  $('kpi-orders-sub').textContent = `${validOrders.length} pedido(s) • GMV ${formatPrice(gmv)}`;

  $('split-customer-fee').textContent = formatPrice(customerFees);
  $('split-restaurant-fee').textContent = formatPrice(restaurantFees);
  $('split-courier-fee').textContent = formatPrice(courierFees);
  $('split-total-platform').textContent = formatPrice(platformTotal);

  $('fin-customer-fee').textContent = formatPrice(customerFees);
  $('fin-restaurant-fee').textContent = formatPrice(restaurantFees);
  $('fin-courier-fee').textContent = formatPrice(courierFees);
  $('fin-platform-total').textContent = formatPrice(platformTotal);

  const pendingBadge = $('badge-pending');
  if (pendingPartners.length > 0) {
    pendingBadge.textContent = String(pendingPartners.length);
    pendingBadge.classList.remove('hidden');
  } else {
    pendingBadge.classList.add('hidden');
  }

  $('badge-restaurants').textContent = String(state.restaurants.length);
  $('badge-motoboys').textContent = String(motoboys.length);
  $('badge-orders').textContent = String(state.orders.length);

  const openTicketsCount = state.tickets.filter(
    (t) => t.status === 'aberto' || t.status === 'em_atendimento',
  ).length;
  const supportBadge = $('badge-support');
  if (openTicketsCount > 0) {
    supportBadge.textContent = String(openTicketsCount);
    supportBadge.classList.remove('hidden');
  } else {
    supportBadge.classList.add('hidden');
  }
}

function renderDashboard() {
  const pendingPartners = getPartners().filter((p) => getPartnerApprovalStatus(p) === 'pendente');
  const pendingEl = $('dashboard-pending-list');

  if (pendingPartners.length === 0) {
    pendingEl.innerHTML = `
      <div class="empty-state">
        <strong>Nenhum cadastro pendente</strong>
        Novos estabelecimentos e motoboys aparecerão aqui automaticamente em tempo real.
      </div>
    `;
  } else {
    pendingEl.innerHTML = pendingPartners
      .slice(0, 6)
      .map((p) => {
        const isMoto = p.accountType === 'motoboy';
        return `
        <div class="list-row">
          <div class="list-row-main">
            <div class="entity-avatar">
              ${p.photoUrl ? `<img src="${escapeHtml(p.photoUrl)}" alt="" />` : gIcon(isMoto ? 'two_wheeler' : 'storefront', 'avatar-icon')}
            </div>
            <div>
              <div class="list-row-title">${escapeHtml(p.name || 'Sem nome')}</div>
              <div class="list-row-meta">
                <span class="role-chip">${isMoto ? 'Motoboy' : 'Estabelecimento'}</span>
                ${isMoto && p.vehiclePlate ? `• Placa <strong>${escapeHtml(p.vehiclePlate)}</strong>` : ''}
                • ${escapeHtml(p.email || '')}
              </div>
            </div>
          </div>
          <div style="display:flex;gap:6px;flex-shrink:0;">
            <button class="btn btn-success btn-sm" data-quick-approve="${escapeHtml(p.id)}" type="button">Aprovar</button>
            <button class="btn btn-danger-outline btn-sm" data-quick-reject="${escapeHtml(p.id)}" type="button">Recusar</button>
          </div>
        </div>
      `;
      })
      .join('');

    pendingEl.querySelectorAll('[data-quick-approve]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const userDoc = state.users.find((u) => u.id === btn.dataset.quickApprove);
        if (userDoc) promptApprovePartner(userDoc);
      });
    });

    pendingEl.querySelectorAll('[data-quick-reject]').forEach((btn) => {
      btn.addEventListener('click', () => {
        const userDoc = state.users.find((u) => u.id === btn.dataset.quickReject);
        if (userDoc) promptRejectPartner(userDoc);
      });
    });
  }

  const ordersEl = $('dashboard-orders-list');
  if (state.orders.length === 0) {
    ordersEl.innerHTML = `
      <div class="empty-state">
        <strong>Nenhum pedido ainda</strong>
        Os pedidos feitos no app aparecerão aqui ao vivo.
      </div>
    `;
  } else {
    ordersEl.innerHTML = state.orders
      .slice(0, 6)
      .map(
        (o) => `
      <div class="list-row">
        <div>
          <div class="list-row-title">${escapeHtml(o.restaurantName || 'Estabelecimento')} • ${formatPrice(o.total)}</div>
          <div class="list-row-meta">
            Cliente: ${escapeHtml(o.customerName || 'Cliente')}
            ${o.courierName ? ` • Motoboy: ${escapeHtml(o.courierName)}` : ''}
          </div>
        </div>
        <span class="status-badge status-${escapeHtml(o.status)}">${escapeHtml(statusLabel(o.status))}</span>
      </div>
    `,
      )
      .join('');
  }
}

function cnhExpiryAlertHtml(expiryStr, countryCode) {
  if (!expiryStr) return '';
  const trimmed = String(expiryStr).trim();
  let expiryDate = null;
  const mmYyyy = /^(0?[1-9]|1[0-2])\/(20\d{2})$/.exec(trimmed);
  if (mmYyyy) {
    expiryDate = new Date(Number(mmYyyy[2]), Number(mmYyyy[1]), 0, 23, 59, 59);
  } else {
    const ddMmYyyy = /^(0?[1-9]|[12]\d|3[01])\/(0?[1-9]|1[0-2])\/(20\d{2})$/.exec(trimmed);
    if (ddMmYyyy) {
      expiryDate = new Date(Number(ddMmYyyy[3]), Number(ddMmYyyy[2]) - 1, Number(ddMmYyyy[1]), 23, 59, 59);
    }
  }
  if (!expiryDate || Number.isNaN(expiryDate.getTime())) return '';
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const diffDays = Math.floor((expiryDate.getTime() - today.getTime()) / 86400000);
  const label = (countryCode || 'BR').toUpperCase() === 'PT' ? 'Carta' : 'CNH';
  if (diffDays < 0) {
    return `<span class="kyc-badge kyc-badge-reprovado">${gIcon('gpp_bad', 'chip-icon')} ${label} VENCIDA</span>`;
  }
  if (diffDays <= 30) {
    return `<span class="kyc-badge kyc-badge-em_analise">${gIcon('warning', 'chip-icon')} ${label} vence em ${diffDays}d</span>`;
  }
  return '';
}

function kycStatusMeta(userDoc) {
  const s = userDoc?.documentsStatus || 'pendente_envio';
  if (s === 'aprovado') {
    return { key: 'aprovado', label: 'Docs aprovados', icon: 'verified_user' };
  }
  if (s === 'em_analise') {
    return { key: 'em_analise', label: 'Docs em análise', icon: 'hourglass_top' };
  }
  if (s === 'reprovado') {
    return { key: 'reprovado', label: 'Reenvio solicitado', icon: 'error' };
  }
  return { key: 'pendente_envio', label: 'Docs não enviados', icon: 'upload_file' };
}

let activeKycUser = null;
let kycZoomRotation = 0;

function openKycZoom(src, title) {
  kycZoomRotation = 0;
  $('kyc-zoom-title').textContent = title || 'Documento';
  const img = $('kyc-zoom-img');
  img.src = src;
  img.style.transform = 'rotate(0deg)';
  $('kyc-zoom-lightbox').classList.remove('hidden');
}

async function openKycReviewModal(userDoc) {
  activeKycUser = userDoc;
  const modal = $('kyc-review-modal');
  const body = $('kyc-modal-body');
  const controls = $('kyc-review-controls');
  const country = (userDoc.countryCode || 'BR').toUpperCase();
  const kycMeta = kycStatusMeta(userDoc);

  $('kyc-modal-title').textContent = `Documentos (KYC) • ${userDoc.name || userDoc.email || 'Motoboy'}`;
  $('kyc-modal-sub').textContent = `${country === 'PT' ? 'Portugal' : 'Brasil'} • Status atual: ${kycMeta.label}`;
  $('kyc-rejection-reason').value = userDoc.documentsRejectionReason || '';
  document.querySelectorAll('.kyc-check-input').forEach((cb) => {
    cb.checked = kycMeta.key === 'aprovado';
  });

  controls.classList.add('hidden');
  body.innerHTML = `<div class="empty-state"><strong>Carregando documentos privados...</strong>Acesso restrito ao administrador (LGPD / RGPD).</div>`;
  modal.classList.remove('hidden');

  try {
    const snap = await getDoc(doc(db, 'users', userDoc.id, 'kyc', 'documents'));
    if (!snap.exists()) {
      body.innerHTML = `
        <div class="empty-state">
          <strong>Este motoboy ainda não enviou os documentos</strong>
          Assim que o entregador anexar ${country === 'PT' ? 'Cartão de Cidadão, Carta de Condução, Selfie e DUA' : 'RG, CNH, Selfie e CRLV'} pelo aplicativo, os arquivos aparecerão aqui para conferência.
        </div>
      `;
      return;
    }

    const d = snap.data();
    const isPt = (d.countryCode || country) === 'PT';
    const submittedLabel = formatDate(d.submittedAt || d.updatedAt);
    const photos = [
      {
        title: isPt ? 'Carta de Condução — Frente' : 'CNH — Frente',
        src: d.cnhFrontImage,
      },
      {
        title: isPt ? 'Cartão de Cidadão / Verso da Carta' : 'CNH (Verso) ou RG',
        src: d.cnhBackOrRgImage,
      },
      {
        title: 'Selfie segurando o documento',
        src: d.selfieWithDocImage,
      },
      {
        title: isPt ? 'DUA (Documento do Veículo)' : 'CRLV (Documento da Moto)',
        src: d.vehicleDocImage,
      },
    ];

    body.innerHTML = `
      <div class="kyc-meta-grid">
        <div class="kyc-meta-item">
          <span>Nome no documento</span>
          <strong>${escapeHtml(d.fullName || userDoc.name || '—')}</strong>
        </div>
        <div class="kyc-meta-item">
          <span>${isPt ? 'NIF (Contribuinte)' : 'CPF'}</span>
          <strong>${escapeHtml(d.nationalTaxId || '—')}</strong>
        </div>
        <div class="kyc-meta-item">
          <span>${isPt ? 'Cartão de Cidadão / TR' : 'RG'}</span>
          <strong>${escapeHtml(d.identityDocNumber || '—')}</strong>
        </div>
        <div class="kyc-meta-item">
          <span>${isPt ? 'Carta de Condução' : 'CNH'}</span>
          <strong>${escapeHtml(d.driverLicenseNumber || '—')} (Cat. ${escapeHtml(d.driverLicenseCategory || '—')})</strong>
        </div>
        <div class="kyc-meta-item">
          <span>Validade</span>
          <strong>${escapeHtml(d.driverLicenseExpiry || '—')}</strong>
        </div>
        <div class="kyc-meta-item">
          <span>${isPt ? 'Matrícula' : 'Placa'}</span>
          <strong>${escapeHtml(d.vehiclePlate || userDoc.vehiclePlate || '—')}</strong>
        </div>
        <div class="kyc-meta-item">
          <span>Enviado em</span>
          <strong>${escapeHtml(submittedLabel)}</strong>
        </div>
        <div class="kyc-meta-item">
          <span>Privacidade</span>
          <strong style="color:#15803d;">${d.lgpdConsent ? 'LGPD/RGPD autorizado' : 'Não confirmado'}</strong>
        </div>
      </div>

      ${
        userDoc.documentsRejectionReason
          ? `<div class="reason-box"><strong>Último motivo de reenvio:</strong> ${escapeHtml(userDoc.documentsRejectionReason)}</div>`
          : ''
      }

      <div class="kyc-photos-grid">
        ${photos
          .map(
            (p, idx) => `
          <div class="kyc-photo-card" data-kyc-photo-idx="${idx}">
            <div class="kyc-photo-frame">
              ${
                p.src
                  ? `<img src="${escapeHtml(p.src)}" alt="${escapeHtml(p.title)}" />`
                  : `<span style="color:#94a3b8;font-size:12px;">Imagem não enviada</span>`
              }
            </div>
            <div class="kyc-photo-caption">
              <span>${escapeHtml(p.title)}</span>
              <small>Clique p/ ampliar</small>
            </div>
          </div>
        `,
          )
          .join('')}
      </div>
    `;

    body.querySelectorAll('[data-kyc-photo-idx]').forEach((card) => {
      card.addEventListener('click', () => {
        const item = photos[Number(card.dataset.kycPhotoIdx)];
        if (item?.src) openKycZoom(item.src, item.title);
      });
    });

    controls.classList.remove('hidden');
  } catch (err) {
    console.error('Erro ao carregar KYC:', err);
    body.innerHTML = `
      <div class="empty-state">
        <strong>Não foi possível carregar os documentos</strong>
        Verifique se sua conta de administrador está autenticada e se as regras do Firestore estão atualizadas.
      </div>
    `;
  }
}

async function approveCourierKyc() {
  if (!activeKycUser) return;
  const target = activeKycUser;
  const adminActor = state.user?.email || state.user?.uid || 'admin';
  try {
    await updateDoc(doc(db, 'users', target.id), {
      documentsStatus: 'aprovado',
      documentsRejectionReason: '',
      documentsReviewedAt: serverTimestamp(),
      documentsReviewedBy: adminActor,
      approvalStatus: 'aprovado',
      approvalReason: null,
      approvalUpdatedAt: serverTimestamp(),
      approvalUpdatedBy: adminActor,
      updatedAt: serverTimestamp(),
    });
    await writeAuditLog({
      action: 'Aprovou documentos KYC do motoboy',
      targetType: 'motoboy',
      targetId: target.id,
      targetName: target.name || target.email || target.id,
      reason: 'RG/CNH, selfie e documento do veículo conferidos',
    });
    $('kyc-review-modal').classList.add('hidden');
    showToast(`Documentos de ${target.name || 'motoboy'} aprovados e acesso liberado!`, 'success');
  } catch (err) {
    console.error(err);
    showToast('Erro ao aprovar documentos KYC.', 'error');
  }
}

async function requestCourierKycResubmission() {
  if (!activeKycUser) return;
  const target = activeKycUser;
  const reason = $('kyc-rejection-reason').value.trim();
  if (reason.length < 4) {
    showToast('Informe o motivo para o motoboy saber o que corrigir.', 'error');
    $('kyc-rejection-reason').focus();
    return;
  }
  const adminActor = state.user?.email || state.user?.uid || 'admin';
  try {
    await updateDoc(doc(db, 'users', target.id), {
      documentsStatus: 'reprovado',
      documentsRejectionReason: reason,
      documentsReviewedAt: serverTimestamp(),
      documentsReviewedBy: adminActor,
      approvalStatus: 'pendente',
      approvalReason: reason,
      approvalUpdatedAt: serverTimestamp(),
      approvalUpdatedBy: adminActor,
      isOnline: false,
      updatedAt: serverTimestamp(),
    });
    await writeAuditLog({
      action: 'Solicitou reenvio de documentos KYC',
      targetType: 'motoboy',
      targetId: target.id,
      targetName: target.name || target.email || target.id,
      reason,
    });
    $('kyc-review-modal').classList.add('hidden');
    showToast(`Reenvio de documentos solicitado para ${target.name || 'motoboy'}.`, 'success');
  } catch (err) {
    console.error(err);
    showToast('Erro ao solicitar reenvio de documentos.', 'error');
  }
}

function initKycModalEvents() {
  $('kyc-modal-close')?.addEventListener('click', () => {
    $('kyc-review-modal').classList.add('hidden');
  });
  $('kyc-btn-cancel')?.addEventListener('click', () => {
    $('kyc-review-modal').classList.add('hidden');
  });
  $('kyc-review-modal')?.addEventListener('click', (e) => {
    if (e.target === $('kyc-review-modal')) {
      $('kyc-review-modal').classList.add('hidden');
    }
  });
  $('kyc-btn-approve')?.addEventListener('click', approveCourierKyc);
  $('kyc-btn-request-resubmit')?.addEventListener('click', requestCourierKycResubmission);
  document.querySelectorAll('[data-kyc-preset]').forEach((chip) => {
    chip.addEventListener('click', () => {
      $('kyc-rejection-reason').value = chip.dataset.kycPreset || '';
    });
  });
  $('kyc-zoom-close')?.addEventListener('click', () => {
    $('kyc-zoom-lightbox').classList.add('hidden');
  });
  $('kyc-zoom-rotate')?.addEventListener('click', () => {
    kycZoomRotation = (kycZoomRotation + 90) % 360;
    $('kyc-zoom-img').style.transform = `rotate(${kycZoomRotation}deg)`;
  });
  $('kyc-zoom-lightbox')?.addEventListener('click', (e) => {
    if (e.target === $('kyc-zoom-lightbox')) {
      $('kyc-zoom-lightbox').classList.add('hidden');
    }
  });
}

initKycModalEvents();

function promptApprovePartner(userDoc) {
  const roleName = userDoc.accountType === 'motoboy' ? 'motoboy' : 'restaurante';
  openActionModal({
    title: `Aprovar ${roleName}?`,
    description: `${userDoc.name || userDoc.email} será liberado imediatamente para operar no aplicativo TrazAi.`,
    confirmLabel: 'Aprovar parceiro',
    confirmClass: 'btn-success',
    onConfirm: () => updatePartnerApproval(userDoc, 'aprovado', ''),
  });
}

function promptRejectPartner(userDoc) {
  const isMoto = userDoc.accountType === 'motoboy';
  openActionModal({
    title: 'Recusar cadastro',
    description: `Informe o motivo da recusa de ${userDoc.name || userDoc.email}. O parceiro verá esta mensagem no aplicativo.`,
    confirmLabel: 'Confirmar recusa',
    confirmClass: 'btn-danger',
    requireReason: true,
    presets: isMoto
      ? [
          'Placa da moto inválida ou ilegível',
          'Dados cadastrais incompletos',
          'Fora da área de entrega atual',
        ]
      : [
          'Dados do estabelecimento incompletos',
          'Categoria não atendida no momento',
          'Fora da área de operação',
        ],
    onConfirm: (reason) => updatePartnerApproval(userDoc, 'recusado', reason),
  });
}

function promptSuspendPartner(userDoc) {
  openActionModal({
    title: 'Suspender parceiro',
    description: `O acesso de ${userDoc.name || userDoc.email} será pausado imediatamente no app até nova reativação.`,
    confirmLabel: 'Suspender conta',
    confirmClass: 'btn-warning',
    requireReason: true,
    presets: [
      'Revisão cadastral obrigatória',
      'Descumprimento das políticas de qualidade',
      'Pausa administrativa temporária',
    ],
    onConfirm: (reason) => updatePartnerApproval(userDoc, 'suspenso', reason),
  });
}

function renderPartnerCard(userDoc, extraHtml = '') {
  const status = getPartnerApprovalStatus(userDoc);
  const isMoto = userDoc.accountType === 'motoboy';
  const created = formatDate(userDoc.createdAt || userDoc.updatedAt);

  const ownedStores = !isMoto
    ? state.restaurants.filter((r) => r.ownerId === userDoc.id).length
    : 0;

  return `
    <article class="entity-card">
      <div class="entity-head">
        <div class="entity-avatar">
          ${userDoc.photoUrl ? `<img src="${escapeHtml(userDoc.photoUrl)}" alt="" />` : gIcon(isMoto ? 'two_wheeler' : 'storefront', 'avatar-icon')}
        </div>
        <div class="entity-title-wrap">
          <div class="entity-title">${escapeHtml(userDoc.name || 'Sem nome')}</div>
          <div class="entity-sub">${escapeHtml(userDoc.email || 'Sem e-mail')}</div>
          <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
            <span class="role-chip">${gIcon(isMoto ? 'two_wheeler' : 'storefront', 'chip-icon')} ${isMoto ? 'Motoboy' : 'Estabelecimento'}</span>
            ${countryBadgeHtml(userDoc.countryCode)}
            <span class="status-badge status-${escapeHtml(status)}">${escapeHtml(statusLabel(status))}</span>
            ${
              isMoto
                ? (() => {
                    const k = kycStatusMeta(userDoc);
                    return `<span class="kyc-badge kyc-badge-${k.key}">${gIcon(k.icon, 'chip-icon')} ${k.label}</span>${cnhExpiryAlertHtml(userDoc.cnhExpiryDate, userDoc.countryCode)}`;
                  })()
                : ''
            }
          </div>
        </div>
      </div>

      <div class="entity-details">
        <div class="detail-line">
          <span class="detail-label">Telefone</span>
          <span class="detail-value">${escapeHtml(userDoc.phone || 'Não informado')}</span>
        </div>
        ${
          isMoto
            ? `
          <div class="detail-line">
            <span class="detail-label">Veículo</span>
            <span class="detail-value">${escapeHtml(userDoc.vehicle || 'Moto')}</span>
          </div>
          <div class="detail-line">
            <span class="detail-label">Placa da moto</span>
            <span class="detail-value">
              ${
                userDoc.vehiclePlate
                  ? `<span class="plate-badge">${escapeHtml(userDoc.vehiclePlate)}</span>`
                  : '<span style="color:#b45309">Não informada</span>'
              }
            </span>
          </div>
          ${
            userDoc.cnhExpiryDate
              ? `<div class="detail-line">
                  <span class="detail-label">${(userDoc.countryCode || 'BR').toUpperCase() === 'PT' ? 'Validade Carta' : 'Validade CNH'}</span>
                  <span class="detail-value">${escapeHtml(userDoc.cnhExpiryDate)}</span>
                </div>`
              : ''
          }
        `
            : `
          <div class="detail-line">
            <span class="detail-label">Estabelecimentos</span>
            <span class="detail-value">${ownedStores} loja(s)</span>
          </div>
          <div class="detail-line">
            <span class="detail-label">${(userDoc.countryCode || 'BR').toUpperCase() === 'PT' ? 'Contribuinte (NIF)' : 'CNPJ'}</span>
            <span class="detail-value">${userDoc.taxId ? escapeHtml(userDoc.taxId) : '<span style="color:#b45309">Não informado</span>'}</span>
          </div>
          ${
            userDoc.legalName
              ? `<div class="detail-line">
                  <span class="detail-label">${(userDoc.countryCode || 'BR').toUpperCase() === 'PT' ? 'Denominação Social' : 'Razão Social'}</span>
                  <span class="detail-value">${escapeHtml(userDoc.legalName)}</span>
                </div>`
              : ''
          }
          ${
            userDoc.taxRegime
              ? `<div class="detail-line">
                  <span class="detail-label">Regime Fiscal</span>
                  <span class="detail-value">${escapeHtml(userDoc.taxRegime)}</span>
                </div>`
              : ''
          }
        `
        }
        ${extraHtml}
        <div class="detail-line">
          <span class="detail-label">Cadastrado em</span>
          <span class="detail-value">${created}</span>
        </div>
      </div>

      ${
        userDoc.approvalReason
          ? `<div class="reason-box"><strong>Motivo:</strong> ${escapeHtml(userDoc.approvalReason)}</div>`
          : ''
      }

      <div class="card-actions">
        ${
          isMoto
            ? `<button class="btn btn-outline btn-sm" data-review-kyc="${escapeHtml(userDoc.id)}" type="button">${gIcon('badge')} Revisar Documentos</button>`
            : ''
        }
        ${
          status !== 'aprovado'
            ? `<button class="btn btn-success btn-sm" data-approve="${escapeHtml(userDoc.id)}" type="button">${gIcon('check_circle')} Aprovar</button>`
            : ''
        }
        ${
          status === 'pendente'
            ? `<button class="btn btn-danger-outline btn-sm" data-reject="${escapeHtml(userDoc.id)}" type="button">${gIcon('cancel')} Recusar</button>`
            : ''
        }
        ${
          status === 'aprovado'
            ? `<button class="btn btn-warning btn-sm" data-suspend="${escapeHtml(userDoc.id)}" type="button">${gIcon('pause_circle')} Suspender</button>`
            : ''
        }
      </div>
    </article>
  `;
}

function attachPartnerCardEvents(container) {
  container.querySelectorAll('[data-review-kyc]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const u = state.users.find((x) => x.id === btn.dataset.reviewKyc);
      if (u) openKycReviewModal(u);
    });
  });
  container.querySelectorAll('[data-approve]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const u = state.users.find((x) => x.id === btn.dataset.approve);
      if (u) promptApprovePartner(u);
    });
  });
  container.querySelectorAll('[data-reject]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const u = state.users.find((x) => x.id === btn.dataset.reject);
      if (u) promptRejectPartner(u);
    });
  });
  container.querySelectorAll('[data-suspend]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const u = state.users.find((x) => x.id === btn.dataset.suspend);
      if (u) promptSuspendPartner(u);
    });
  });
}

function renderApprovals() {
  const filter = state.filters.approvals;
  const term = state.search.approvals;
  const partners = getPartners().filter((p) => {
    const status = getPartnerApprovalStatus(p);
    if (filter === 'pendente' && status !== 'pendente') return false;
    if (filter === 'aprovado' && status !== 'aprovado') return false;
    if (filter === 'bloqueados' && status !== 'recusado' && status !== 'suspenso') return false;
    if (filter === 'restaurante' && p.accountType !== 'restaurante') return false;
    if (filter === 'motoboy' && p.accountType !== 'motoboy') return false;

    if (term) {
      const hay = `${p.name || ''} ${p.email || ''} ${p.phone || ''} ${p.vehicle || ''} ${p.vehiclePlate || ''}`.toLowerCase();
      if (!hay.includes(term)) return false;
    }
    return true;
  });

  const container = $('approvals-container');
  if (partners.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <strong>Nenhum parceiro encontrado neste filtro</strong>
        Tente mudar o filtro acima ou aguarde novos cadastros pelo aplicativo.
      </div>
    `;
    return;
  }

  container.innerHTML = partners.map((p) => renderPartnerCard(p)).join('');
  attachPartnerCardEvents(container);
}

function renderRestaurants() {
  const filter = state.filters.restaurants;
  const term = state.search.restaurants;

  const list = state.restaurants.filter((r) => {
    const status = r.approvalStatus || 'aprovado';
    if (filter !== 'todos' && status !== filter) return false;
    if (term) {
      const hay = `${r.name || ''} ${r.category || ''} ${r.address || ''}`.toLowerCase();
      if (!hay.includes(term)) return false;
    }
    return true;
  });

  const container = $('restaurants-container');
  if (list.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <strong>Nenhum estabelecimento encontrado</strong>
        Os estabelecimentos cadastrados pelos estabelecimentos aparecerão aqui.
      </div>
    `;
    return;
  }

  container.innerHTML = list
    .map((r) => {
      const status = r.approvalStatus || 'aprovado';
      const owner = state.users.find((u) => u.id === r.ownerId);
      const dishCount = state.dishes.filter((d) => d.restaurantId === r.id).length;
      const storeCountry = (r.countryCode || owner?.countryCode || 'BR').toUpperCase();
      const fiscalId = r.taxId || owner?.taxId || '';
      const fiscalRegime = r.taxRegime || owner?.taxRegime || '';

      return `
      <article class="entity-card">
        <div class="entity-head">
          <div class="entity-avatar">
            ${r.logoUrl ? `<img src="${escapeHtml(r.logoUrl)}" alt="${escapeHtml(r.name)}" />` : gIcon('storefront', 'avatar-icon')}
          </div>
          <div class="entity-title-wrap">
            <div class="entity-title">${escapeHtml(r.name || 'Sem nome')}</div>
            <div class="entity-sub">${escapeHtml(r.category || 'Categoria')} • ${escapeHtml(r.deliveryTime || '25-35 min')}</div>
            <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
              ${countryBadgeHtml(storeCountry)}
              <span class="status-badge status-${escapeHtml(status)}">${escapeHtml(statusLabel(status))}</span>
            </div>
          </div>
        </div>

        <div class="entity-details">
          <div class="detail-line">
            <span class="detail-label">Responsável</span>
            <span class="detail-value">${escapeHtml(owner?.name || owner?.email || r.ownerId)}</span>
          </div>
          <div class="detail-line">
            <span class="detail-label">${storeCountry === 'PT' ? 'Contribuinte (NIF)' : 'CNPJ'}</span>
            <span class="detail-value">${fiscalId ? escapeHtml(fiscalId) : '<span style="color:#b45309">Pendente</span>'}</span>
          </div>
          ${
            fiscalRegime
              ? `<div class="detail-line">
                  <span class="detail-label">Regime Fiscal</span>
                  <span class="detail-value">${escapeHtml(fiscalRegime)}</span>
                </div>`
              : ''
          }
          <div class="detail-line">
            <span class="detail-label">Endereço</span>
            <span class="detail-value">${escapeHtml(r.address || '—')}</span>
          </div>
          <div class="detail-line">
            <span class="detail-label">Entrega</span>
            <span class="detail-value">Calculada por km (TrazAi)</span>
          </div>
          <div class="detail-line">
            <span class="detail-label">Catálogo</span>
            <span class="detail-value">${dishCount} item(ns)</span>
          </div>
        </div>

        ${
          r.approvalReason
            ? `<div class="reason-box"><strong>Observação:</strong> ${escapeHtml(r.approvalReason)}</div>`
            : ''
        }

        <div class="card-actions">
          <button class="btn btn-outline btn-sm" data-menu="${escapeHtml(r.id)}" type="button">${gIcon('restaurant_menu')} Catálogo</button>
          ${
            status === 'aprovado'
              ? `<button class="btn btn-warning btn-sm" data-suspend-rest="${escapeHtml(r.id)}" type="button">${gIcon('pause_circle')} Suspender</button>`
              : `<button class="btn btn-success btn-sm" data-activate-rest="${escapeHtml(r.id)}" type="button">${gIcon('check_circle')} Ativar</button>`
          }
          <button class="btn btn-danger btn-sm" data-delete-rest="${escapeHtml(r.id)}" type="button">${gIcon('delete')} Apagar</button>
        </div>
      </article>
    `;
    })
    .join('');

  container.querySelectorAll('[data-menu]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const r = state.restaurants.find((x) => x.id === btn.dataset.menu);
      if (r) openMenuModal(r);
    });
  });

  container.querySelectorAll('[data-activate-rest]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const r = state.restaurants.find((x) => x.id === btn.dataset.activateRest);
      if (!r) return;
      openActionModal({
        title: 'Ativar estabelecimento?',
        description: `"${r.name}" voltará a aparecer imediatamente para todos os clientes no app.`,
        confirmLabel: 'Ativar loja',
        confirmClass: 'btn-success',
        onConfirm: () => updateRestaurantStatus(r, 'aprovado', ''),
      });
    });
  });

  container.querySelectorAll('[data-suspend-rest]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const r = state.restaurants.find((x) => x.id === btn.dataset.suspendRest);
      if (!r) return;
      openActionModal({
        title: 'Suspender estabelecimento',
        description: `"${r.name}" e todos os seus produtos serão ocultados do aplicativo dos clientes imediatamente.`,
        confirmLabel: 'Suspender loja',
        confirmClass: 'btn-warning',
        requireReason: true,
        presets: [
          'Pausa administrativa temporária',
          'Pendência na documentação do estabelecimento',
          'Múltiplos cancelamentos consecutivos',
        ],
        onConfirm: (reason) => updateRestaurantStatus(r, 'suspenso', reason),
      });
    });
  });

  container.querySelectorAll('[data-delete-rest]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const r = state.restaurants.find((x) => x.id === btn.dataset.deleteRest);
      if (!r) return;
      const dishCount = state.dishes.filter((d) => d.restaurantId === r.id).length;
      openActionModal({
        title: `Apagar "${r.name}" permanentemente?`,
        description: `Esta ação removerá o estabelecimento e seus ${dishCount} item(ns) do catálogo no Firebase. Não é possível desfazer.`,
        confirmLabel: 'Apagar estabelecimento',
        confirmClass: 'btn-danger',
        showReason: true,
        presets: [
          'Encerramento solicitado pelo parceiro',
          'Cadastro duplicado ou irregular',
          'Violação dos termos da plataforma',
        ],
        onConfirm: (reason) => deleteRestaurantCascade(r, reason),
      });
    });
  });
}

function renderMotoboys() {
  const filter = state.filters.motoboys;
  const term = state.search.motoboys;

  const list = getPartners().filter((u) => {
    if (u.accountType !== 'motoboy') return false;
    if (!matchesRegion(u)) return false;
    const status = getPartnerApprovalStatus(u);
    if (filter === 'pendente' && status !== 'pendente') return false;
    if (filter === 'aprovado' && status !== 'aprovado') return false;
    if (filter === 'bloqueados' && status !== 'recusado' && status !== 'suspenso') return false;
    if (term) {
      const hay = `${u.name || ''} ${u.email || ''} ${u.vehicle || ''} ${u.vehiclePlate || ''}`.toLowerCase();
      if (!hay.includes(term)) return false;
    }
    return true;
  });

  const container = $('motoboys-container');
  if (list.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <strong>Nenhum motoboy encontrado</strong>
        Os entregadores cadastrados pelo aplicativo aparecerão aqui com veículo e placa.
      </div>
    `;
    return;
  }

  container.innerHTML = list
    .map((m) => {
      const delivered = state.orders.filter(
        (o) => o.courierId === m.id && o.status === 'entregue',
      );
      const earned = delivered.reduce(
        (sum, o) => sum + getOrderFinancials(o).courierNetPayout,
        0,
      );
      const totalKm = delivered.reduce(
        (sum, o) => sum + getOrderFinancials(o).distanceKm,
        0,
      );
      const isOnline = m.isOnline !== false;
      const extra = `
        <div class="detail-line">
          <span class="detail-label">Disponibilidade</span>
          <span class="detail-value" style="color:${isOnline ? '#16a34a' : '#64748b'};font-weight:700;">
            ${isOnline ? 'Online (recebendo corridas)' : 'Offline'}
          </span>
        </div>
        <div class="detail-line">
          <span class="detail-label">Entregas concluídas</span>
          <span class="detail-value">${delivered.length} corrida(s) • ${totalKm.toFixed(1).replace('.', ',')} km</span>
        </div>
        <div class="detail-line">
          <span class="detail-label">Ganhos líquidos</span>
          <span class="detail-value" style="color:#16a34a;">${formatPrice(earned)}</span>
        </div>
      `;
      return renderPartnerCard(m, extra);
    })
    .join('');

  attachPartnerCardEvents(container);
}

function renderOrders() {
  const filter = state.filters.orders;
  const term = state.search.orders;

  const list = state.orders.filter((o) => {
    if (!matchesRegion(o)) return false;
    if (filter === 'ativos' && ['entregue', 'cancelado', 'recusado'].includes(o.status)) return false;
    if (filter === 'entregue' && o.status !== 'entregue') return false;
    if (filter === 'cancelados' && o.status !== 'cancelado' && o.status !== 'recusado') return false;
    if (term) {
      const hay = `${o.id} ${o.customerName || ''} ${o.restaurantName || ''} ${o.courierName || ''} ${o.courierVehicle || ''}`.toLowerCase();
      if (!hay.includes(term)) return false;
    }
    return true;
  });

  const tbody = $('orders-table-body');
  if (list.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="7" style="text-align:center;padding:32px;color:#666a73;">
          Nenhum pedido encontrado para este filtro.
        </td>
      </tr>
    `;
    return;
  }

  tbody.innerHTML = list
    .map(
      (o) => `
    <tr>
      <td>
        <strong>#${escapeHtml(o.id.slice(0, 6).toUpperCase())}</strong>
        ${countryBadgeHtml(o.countryCode)}
        ${o.isExternalDispatch ? '<span class="role-chip" style="margin-left:4px;background:#fff7ed;color:#c2410c;">Avulsa</span>' : ''}
        <div style="font-size:11px;color:#666a73;">${formatDate(o.createdAt)}</div>
        ${
          o.deliveryCode
            ? `<div style="margin-top:4px;font-size:11px;font-weight:700;display:inline-flex;align-items:center;gap:3px;color:${o.deliveryCodeConfirmed ? '#166534' : '#ea1d2c'};">${gIcon(o.deliveryCodeConfirmed ? 'verified' : 'pin', 'chip-icon')} Cód: ${escapeHtml(o.deliveryCode)}</div>`
            : ''
        }
      </td>
      <td>
        <div>${escapeHtml(o.customerName || 'Cliente')}</div>
        <div style="font-size:11px;color:#666a73;">${escapeHtml(o.customerAddress || '')}</div>
      </td>
      <td><strong>${escapeHtml(o.restaurantName || 'Estabelecimento')}</strong></td>
      <td>
        ${
          o.courierName
            ? `<div>${escapeHtml(o.courierName)}</div><div style="font-size:11px;color:#666a73;">${escapeHtml(o.courierVehicle || '')}</div>`
            : '<span style="color:#666a73;">Não atribuído</span>'
        }
      </td>
      <td>
        <div>${escapeHtml(formatPaymentLabel(o.paymentMethod))}</div>
        <div style="font-size:11px;color:#666a73;">${escapeHtml(o.paymentStatus || '')}</div>
      </td>
      <td><strong>${formatPrice(o.total, o.countryCode)}</strong></td>
      <td><span class="status-badge status-${escapeHtml(o.status)}">${escapeHtml(statusLabel(o.status))}</span></td>
      <td>
        <button class="btn btn-outline btn-sm" data-order-intervene="${escapeHtml(o.id)}" type="button">
          ${gIcon('build')} Intervir
        </button>
      </td>
    </tr>
  `,
    )
    .join('');

  tbody.querySelectorAll('[data-order-intervene]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const ord = state.orders.find((x) => x.id === btn.dataset.orderIntervene);
      if (ord) mgmt.openOrderInterventionModal(ord);
    });
  });
}

function renderFinance() {
  const tbody = $('finance-table-body');
  const validOrders = state.orders.filter(
    (o) => matchesRegion(o) && o.status !== 'cancelado' && o.status !== 'recusado',
  );

  if (validOrders.length === 0) {
    tbody.innerHTML = `
      <tr>
        <td colspan="9" style="text-align:center;padding:32px;color:#666a73;">
          Nenhum pedido faturado ainda.
        </td>
      </tr>
    `;
    return;
  }

  tbody.innerHTML = validOrders
    .map((o) => {
      const fin = getOrderFinancials(o);
      return `
      <tr>
        <td>
          <strong>#${escapeHtml(o.id.slice(0, 6).toUpperCase())}</strong>
          <div style="font-size:11px;color:#666a73;">${escapeHtml(o.restaurantName || '')}</div>
        </td>
        <td>${fin.distanceKm.toFixed(1).replace('.', ',')} km</td>
        <td><strong>${formatPrice(fin.total)}</strong></td>
        <td>${formatPrice(fin.restaurantNetPayout)}</td>
        <td>${formatPrice(fin.courierNetPayout)}</td>
        <td>${formatPrice(fin.customerPlatformFee)}</td>
        <td>${formatPrice(fin.restaurantPlatformFee)}</td>
        <td>${formatPrice(fin.courierPlatformFee)}</td>
        <td><strong style="color:#16a34a;">${formatPrice(fin.platformTotalRevenue)}</strong></td>
      </tr>
    `;
    })
    .join('');
}

// ============================================================
// Support / SAC Module
// ============================================================
function updateSupportModalHeader(ticket) {
  $('support-modal-title').textContent = ticket.subject || 'Chamado SAC';
  $('support-modal-sub').textContent =
    `${ticket.userName || 'Cliente'} (${ticket.userEmail || '—'}) • ${ticket.category || 'Suporte'}` +
    (ticket.orderId ? ` • Pedido #${ticket.orderId.slice(0, 6).toUpperCase()}` : '');
  const badge = $('support-modal-status');
  badge.className = `status-badge status-${ticket.status || 'aberto'}`;
  badge.textContent = statusLabel(ticket.status || 'aberto');
}

function closeSupportModal() {
  if (state.supportMessagesUnsub) {
    try {
      state.supportMessagesUnsub();
    } catch (_) {}
    state.supportMessagesUnsub = null;
  }
  state.activeSupportTicketId = null;
  $('support-modal').classList.add('hidden');
}

function openSupportModal(ticket) {
  if (state.supportMessagesUnsub) {
    try {
      state.supportMessagesUnsub();
    } catch (_) {}
  }
  state.activeSupportTicketId = ticket.id;
  updateSupportModalHeader(ticket);
  const photo = $('support-photo');
  photo.hidden = typeof ticket.photo !== 'string' || !ticket.photo.startsWith('data:image/jpeg;base64,');
  if (photo.hidden) photo.removeAttribute('src');
  else photo.src = ticket.photo;
  $('support-reply-input').value = '';
  $('support-chat-messages').innerHTML =
    '<div style="text-align:center;color:#666a73;padding:24px;">Carregando conversa...</div>';
  $('support-modal').classList.remove('hidden');
  animateModalOpen($('support-modal'));

  state.supportMessagesUnsub = onSnapshot(
    query(collection(db, 'support_tickets', ticket.id, 'messages'), orderBy('createdAt', 'asc')),
    (snap) => {
      const box = $('support-chat-messages');
      if (snap.empty) {
        box.innerHTML = `
          <div class="chat-msg user">
            <div class="chat-msg-meta">${escapeHtml(ticket.userName || 'Cliente')}</div>
            <div>${escapeHtml(ticket.description || '')}</div>
          </div>
        `;
        return;
      }
      box.innerHTML = snap.docs
        .map((d) => {
          const m = d.data();
          const isSupport = m.senderRole === 'suporte';
          return `
          <div class="chat-msg ${isSupport ? 'support' : 'user'}">
            <div class="chat-msg-meta">${escapeHtml(isSupport ? 'Suporte TrazAi' : m.senderName || 'Cliente')} • ${formatDate(m.createdAt)}</div>
            <div>${escapeHtml(m.text || '')}</div>
          </div>
        `;
        })
        .join('');
      box.scrollTop = box.scrollHeight;
    },
  );
}

async function setSupportTicketStatus(ticketId, nextStatus) {
  const ticket = state.tickets.find((t) => t.id === ticketId);
  if (!ticket) return;
  try {
    await updateDoc(doc(db, 'support_tickets', ticketId), {
      status: nextStatus,
      updatedAt: serverTimestamp(),
    });
    await writeAuditLog({
      action: `SAC alterado para ${statusLabel(nextStatus)}`,
      targetType: 'suporte',
      targetId: ticketId,
      targetName: ticket.subject || ticket.userName || ticketId,
    });
    showToast(`Chamado atualizado para "${statusLabel(nextStatus)}".`, 'success');
  } catch (err) {
    console.error(err);
    showToast('Erro ao atualizar chamado SAC.', 'error');
  }
}

$('support-modal-close').addEventListener('click', closeSupportModal);
$('support-modal').addEventListener('click', (e) => {
  if (e.target === $('support-modal')) closeSupportModal();
});
$('support-btn-inprogress').addEventListener('click', () => {
  if (state.activeSupportTicketId) setSupportTicketStatus(state.activeSupportTicketId, 'em_atendimento');
});
$('support-btn-resolve').addEventListener('click', () => {
  if (state.activeSupportTicketId) setSupportTicketStatus(state.activeSupportTicketId, 'resolvido');
});
$('support-btn-close-ticket').addEventListener('click', () => {
  if (state.activeSupportTicketId) setSupportTicketStatus(state.activeSupportTicketId, 'fechado');
});

$('support-reply-form').addEventListener('submit', async (e) => {
  e.preventDefault();
  const ticketId = state.activeSupportTicketId;
  const text = $('support-reply-input').value.trim();
  if (!ticketId || !text || !state.user) return;

  const btn = $('support-reply-submit');
  btn.disabled = true;
  try {
    const ticket = state.tickets.find((t) => t.id === ticketId);
    await addDoc(collection(db, 'support_tickets', ticketId, 'messages'), {
      senderId: state.user.uid,
      senderName: 'Suporte TrazAi',
      senderRole: 'suporte',
      text,
      createdAt: serverTimestamp(),
    });
    await updateDoc(doc(db, 'support_tickets', ticketId), {
      status: ticket?.status === 'aberto' ? 'em_atendimento' : (ticket?.status || 'em_atendimento'),
      adminReply: text.slice(0, 1000),
      updatedAt: serverTimestamp(),
    });
    $('support-reply-input').value = '';
    showToast('Resposta enviada ao cliente!', 'success');
  } catch (err) {
    console.error(err);
    showToast('Erro ao enviar resposta do SAC.', 'error');
  } finally {
    btn.disabled = false;
  }
});

function renderSupport() {
  const filter = state.filters.support;
  const term = state.search.support;

  const list = state.tickets.filter((t) => {
    if (filter === 'abertos' && t.status !== 'aberto' && t.status !== 'em_atendimento') return false;
    if (filter === 'resolvido' && t.status !== 'resolvido') return false;
    if (filter === 'fechado' && t.status !== 'fechado') return false;
    if (term) {
      const hay = `${t.userName || ''} ${t.userEmail || ''} ${t.category || ''} ${t.subject || ''} ${t.description || ''} ${t.orderId || ''}`.toLowerCase();
      if (!hay.includes(term)) return false;
    }
    return true;
  });

  const container = $('support-container');
  if (list.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <strong>Nenhum chamado encontrado</strong>
        Quando clientes solicitarem ajuda na aba Configurações do app, os chamados aparecerão aqui em tempo real.
      </div>
    `;
    return;
  }

  container.innerHTML = list
    .map(
      (t) => `
    <article class="entity-card">
      <div class="entity-head">
        <div class="entity-avatar">${gIcon('support_agent', 'avatar-icon')}</div>
        <div class="entity-title-wrap">
          <div class="entity-title">${escapeHtml(t.subject || 'Sem assunto')}</div>
          <div class="entity-sub">${escapeHtml(t.userName || 'Cliente')} • ${escapeHtml(t.userEmail || '')}</div>
          <div style="margin-top:6px;display:flex;gap:6px;flex-wrap:wrap;align-items:center;">
            <span class="role-chip">${escapeHtml(t.category || 'Suporte')}</span>
            <span class="status-badge status-${escapeHtml(t.status || 'aberto')}">${escapeHtml(statusLabel(t.status || 'aberto'))}</span>
          </div>
        </div>
      </div>

      <div class="entity-details">
        ${
          t.orderId
            ? `<div class="detail-line"><span class="detail-label">Pedido vinculado</span><span class="detail-value">#${escapeHtml(t.orderId.slice(0, 6).toUpperCase())}</span></div>`
            : ''
        }
        <div class="detail-line">
          <span class="detail-label">Atualizado em</span>
          <span class="detail-value">${formatDate(t.updatedAt || t.createdAt)}</span>
        </div>
        <div style="margin-top:6px;font-size:13px;color:#32353d;line-height:1.45;">
          ${escapeHtml(t.description || '')}
        </div>
      </div>

      ${
        t.adminReply
          ? `<div style="background:#e8f5e9;border-radius:10px;padding:9px 12px;font-size:12px;color:#166534;"><strong>Última resposta SAC:</strong> ${escapeHtml(t.adminReply)}</div>`
          : ''
      }

      <div class="card-actions">
        <button class="btn btn-primary btn-sm" data-open-support="${escapeHtml(t.id)}" type="button">${gIcon('chat')} Atender / Responder</button>
        ${
          t.status !== 'resolvido'
            ? `<button class="btn btn-success btn-sm" data-resolve-support="${escapeHtml(t.id)}" type="button">${gIcon('check_circle')} Resolver</button>`
            : ''
        }
      </div>
    </article>
  `,
    )
    .join('');

  container.querySelectorAll('[data-open-support]').forEach((btn) => {
    btn.addEventListener('click', () => {
      const t = state.tickets.find((x) => x.id === btn.dataset.openSupport);
      if (t) openSupportModal(t);
    });
  });

  container.querySelectorAll('[data-resolve-support]').forEach((btn) => {
    btn.addEventListener('click', () => {
      setSupportTicketStatus(btn.dataset.resolveSupport, 'resolvido');
    });
  });
}

function renderLogs() {
  const container = $('logs-container');
  if (state.logs.length === 0) {
    container.innerHTML = `
      <div class="empty-state">
        <strong>Nenhuma ação registrada ainda</strong>
        Todas as aprovações, recusas, suspensões e exclusões serão registradas aqui.
      </div>
    `;
    return;
  }

  container.innerHTML = state.logs
    .map(
      (log) => `
    <div class="list-row">
      <div>
        <div class="list-row-title">${escapeHtml(log.action)} • ${escapeHtml(log.targetName)}</div>
        <div class="list-row-meta">
          Tipo: ${escapeHtml(log.targetType)} • Admin: ${escapeHtml(log.adminEmail)}
          ${log.reason ? ` • Motivo: "${escapeHtml(log.reason)}"` : ''}
        </div>
      </div>
      <span style="font-size:12px;color:#666a73;white-space:nowrap;">${formatDate(log.createdAt)}</span>
    </div>
  `,
    )
    .join('');
}
