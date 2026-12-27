import { initStudioBag3D } from './scene3d.js';

// ============================================================
// TrazAi Editorial Motion & Interactive Product Demos
// Built with GSAP Core + ScrollTrigger + Motion Design restraint
// ============================================================
const hasGsap = typeof window.gsap !== 'undefined';
const hasScrollTrigger = typeof window.ScrollTrigger !== 'undefined';

if (hasGsap && hasScrollTrigger) {
  window.gsap.registerPlugin(window.ScrollTrigger);
  window.gsap.defaults({ duration: 0.45, ease: 'power3.out' });
}

// 1. Clean Studio 3D Thermal Delivery Bag (Three.js)
initStudioBag3D(document.getElementById('studio-bag-canvas'));

// 2. Disciplined GSAP Choreography (respects prefers-reduced-motion)
if (hasGsap) {
  const mm = window.gsap.matchMedia();

  mm.add('(prefers-reduced-motion: no-preference)', () => {
    if (hasScrollTrigger) {
      window.gsap.to('#scroll-progress', {
        scaleX: 1,
        ease: 'none',
        scrollTrigger: {
          trigger: document.body,
          start: 'top top',
          end: 'bottom bottom',
          scrub: 0.2,
        },
      });
    }

    // Crisp editorial hero entrance (no bouncy/gimmicky overshoot)
    const heroTl = window.gsap.timeline({ defaults: { ease: 'power3.out' } });
    heroTl
      .from('.gs-hero', {
        y: 18,
        autoAlpha: 0,
        duration: 0.52,
        stagger: 0.08,
        clearProps: 'transform',
      })
      .from(
        '.gs-hero-media',
        {
          y: 22,
          autoAlpha: 0,
          duration: 0.62,
          clearProps: 'transform',
        },
        '-=0.38',
      );

    if (hasScrollTrigger) {
      window.gsap.utils.toArray('.gs-reveal').forEach((el) => {
        window.gsap.from(el, {
          y: 20,
          autoAlpha: 0,
          duration: 0.52,
          clearProps: 'transform',
          scrollTrigger: {
            trigger: el,
            start: 'top 86%',
            once: true,
          },
        });
      });
    }
  });
}

// ============================================================
// 3. Global Region State (Brasil <-> Portugal)
// ============================================================
let activeRegion = 'BR';

const REGION_CFG = {
  BR: {
    courier: 'motoboy',
    dispatch: 'despacho de motoboy avulso',
    tag: 'Brasil • Operação ativa',
    currencyLabel: 'todo o Brasil',
    payBadge: 'Pago via PIX',
  },
  PT: {
    courier: 'estafeta',
    dispatch: 'pedido de estafeta para uma entrega',
    tag: 'Portugal • Operação ativa',
    currencyLabel: 'todo Portugal',
    payBadge: 'Pago via MB WAY',
  },
};

function setRegion(code) {
  activeRegion = code === 'PT' ? 'PT' : 'BR';
  document.querySelectorAll('.country-btn').forEach((b) => {
    b.classList.toggle('active', b.dataset.region === activeRegion);
    b.setAttribute('aria-pressed', String(b.dataset.region === activeRegion));
  });

  const cfg = REGION_CFG[activeRegion];
  document.querySelectorAll('.dyn-courier').forEach((el) => {
    el.textContent = cfg.courier;
  });
  document.querySelectorAll('.dyn-couriers').forEach((el) => {
    el.textContent = cfg.courier + 's';
  });
  document.querySelectorAll('.dyn-dispatch').forEach((el) => {
    el.textContent = cfg.dispatch;
  });
  document.querySelectorAll('.dyn-currency-label').forEach((el) => {
    el.textContent = cfg.currencyLabel;
  });
  document.querySelectorAll('.dyn-pay-badge').forEach((el) => {
    el.textContent = cfg.payBadge;
  });
  const tag = document.getElementById('studio-region-tag');
  if (tag) tag.textContent = cfg.tag;

  renderRoleStage(activeRole, false);
  renderKdsBoard();
}

document.querySelectorAll('.country-btn').forEach((btn) => {
  btn.addEventListener('click', () => setRegion(btn.dataset.region));
});

// ============================================================
// 4. Interactive Role Tabs Showcase
// ============================================================
let activeRole = 'cliente';

function getRoleData(region) {
  const isPt = region === 'PT';
  return {
    cliente: {
      title: 'Experiência limpa para pedir e acompanhar sem ansiedade',
      desc: 'O cliente encontra lojas por categoria, monta o pedido com adicionais, paga em segundos e acompanha o estafeta no mapa até confirmar o código na porta.',
      points: [
        'Detecção automática de Brasil ou Portugal pela localização GPS.',
        `Checkout com ${isPt ? 'MB WAY, Multibanco, Cartão e Dinheiro' : 'PIX instantâneo, Cartão e Dinheiro'} + cupons ativos.`,
        'Código de 4 dígitos para liberação segura e avaliação com checkboxes ao finalizar.',
      ],
      cardTitle: 'Acompanhamento do Pedido #4829',
      badge: 'Em rota',
      badgeClass: 'green',
      rows: [
        ['Estabelecimento', isPt ? 'Mercado Chiado Express' : 'Mercado Express 24h'],
        ['Pagamento', isPt ? 'MB WAY • Confirmado' : 'PIX • Confirmado'],
        ['Código de confirmação', '4829'],
        ['Avaliação pós-entrega', 'Estrelas Loja + Motoboy + Checkboxes'],
      ],
    },
    loja: {
      title: 'Controle total do balcão no celular ou no computador',
      desc: 'Receba pedidos com aviso sonoro contínuo, imprima comandas térmicas de 58/80mm, pause a loja em 1 toque e chame um motoboy avulso para vendas fora do app.',
      points: [
        'Monitor de balcão em 3 colunas (Novos, Em Preparo e Em Rota).',
        `Dados fiscais na nota do pedido: ${isPt ? 'Nº de Contribuinte (NIF/NIPC) e Regime de IVA' : 'CNPJ, Razão Social e Regime Tributário'}.`,
        'Controle de estoque por produto, horários semanais automáticos e gestão de catálogo.',
      ],
      cardTitle: 'Painel do Estabelecimento',
      badge: 'Loja Aberta',
      badgeClass: 'green',
      rows: [
        ['Documento fiscal', isPt ? 'NIF 509 442 013 (Ativo)' : 'CNPJ 11.222.333/0001-81'],
        ['Impressora térmica', '58mm / 80mm • Auto-impressão'],
        ['Entrega avulsa', 'Chamar motoboy para vendas por telefone'],
        ['Operação', 'Horário automático e estoque ao vivo'],
      ],
    },
    motoboy: {
      title: 'Rotas diretas no Waze e autonomia total na sua rotina',
      desc: 'O entregador fica online quando quiser, aceita novas corridas arrastando o dedo na notificação e já abre o Waze automaticamente para a retirada e entrega.',
      points: [
        'Botão Online/Offline para pausar novas chamadas a qualquer momento.',
        'Notificação de corrida com cronômetro e deslize rápido para aceitar.',
        'Waze em 2 etapas (Retirada na loja → Endereço do cliente) e rastreio ao vivo.',
      ],
      cardTitle: 'Corrida Disponível • Coleta Próxima',
      badge: 'Online',
      badgeClass: 'green',
      rows: [
        ['Roteamento', 'Traçado real pelas ruas + ETA ao vivo'],
        ['Navegação', 'Waze / Google Maps automático'],
        ['Veículo', isPt ? 'Honda PCX • AA-00-AA' : 'Honda CG 160 • ABC-1D23'],
        ['Finalização', 'Validação de código de 4 dígitos'],
      ],
    },
  };
}

function renderRoleStage(roleKey, animate = true) {
  activeRole = roleKey;
  const stage = document.getElementById('role-stage');
  if (!stage) return;

  const data = getRoleData(activeRegion)[roleKey];
  if (!data) return;

  document.querySelectorAll('.role-tab').forEach((t) => {
    const isActive = t.dataset.role === roleKey;
    t.classList.toggle('active', isActive);
    t.setAttribute('aria-selected', String(isActive));
  });

  stage.innerHTML = `
    <div class="role-copy">
      <h3>${data.title}</h3>
      <p>${data.desc}</p>
      <ul class="role-points">
        ${data.points
          .map(
            (p) =>
              `<li><span class="material-symbols-rounded">check_circle</span><span>${p}</span></li>`,
          )
          .join('')}
      </ul>
    </div>
    <div class="role-ui-card">
      <div class="ui-card-head">
        <strong>${data.cardTitle}</strong>
        <span class="ui-badge ${data.badgeClass}">${data.badge}</span>
      </div>
      <div class="ui-rows">
        ${data.rows
          .map(([k, v]) => `<div class="ui-row"><span>${k}</span><strong>${v}</strong></div>`)
          .join('')}
      </div>
    </div>
  `;

  if (animate && hasGsap && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
    window.gsap.from(stage.children, {
      y: 12,
      autoAlpha: 0,
      duration: 0.34,
      stagger: 0.06,
      ease: 'power2.out',
      clearProps: 'transform',
    });
  }
}

document.querySelectorAll('.role-tab').forEach((tab) => {
  tab.addEventListener('click', () => renderRoleStage(tab.dataset.role, true));
});

// ============================================================
// 5. Interactive Clickable Monitor KDS Demo
// ============================================================
const INITIAL_KDS = [
  {
    id: 'A4829',
    customer: 'Mariana Costa',
    items: '2x Combo Artesanal • 1x Bebida 1,5L',
    eta: 'Agora',
    status: 'new',
    code: '4829',
  },
  {
    id: 'B3910',
    customer: 'Pedro Almeida',
    items: '1x Kit Farmácia Express',
    eta: '6 min',
    status: 'prep',
    code: '3910',
  },
  {
    id: 'C7104',
    customer: 'Carla Mendes',
    items: '1x Pack Bebidas + Gelo',
    eta: 'Em rota',
    status: 'route',
    code: '7104',
  },
];

let kdsOrders = INITIAL_KDS.map((o) => ({ ...o }));

function showKdsToast(text) {
  const el = document.getElementById('kds-toast');
  if (!el) return;
  el.textContent = text;
  if (hasGsap) {
    window.gsap.fromTo(el, { autoAlpha: 0, y: -4 }, { autoAlpha: 1, y: 0, duration: 0.25 });
  }
}

function advanceKdsOrder(id) {
  const ord = kdsOrders.find((o) => o.id === id);
  if (!ord) return;
  const autoPrint = document.getElementById('demo-autoprint')?.checked;

  if (ord.status === 'new') {
    ord.status = 'prep';
    showKdsToast(
      autoPrint
        ? `Pedido #${ord.id} aceito • Comanda térmica 58mm enviada para impressão • Código ${ord.code} gerado.`
        : `Pedido #${ord.id} aceito e movido para Em preparo • Código ${ord.code} gerado.`,
    );
  } else if (ord.status === 'prep') {
    ord.status = 'route';
    showKdsToast(`Pedido #${ord.id} pronto • Motoboy acionado com rota automática no Waze.`);
  } else {
    kdsOrders = kdsOrders.filter((o) => o.id !== id);
    showKdsToast(`Pedido #${ord.id} concluído com validação do código ${ord.code}.`);
  }
  renderKdsBoard(id);
}

function renderKdsBoard(highlightId = null) {
  const cols = {
    new: document.getElementById('col-new'),
    prep: document.getElementById('col-prep'),
    route: document.getElementById('col-route'),
  };
  if (!cols.new) return;

  ['new', 'prep', 'route'].forEach((status) => {
    const items = kdsOrders.filter((o) => o.status === status);
    const countEl = document.getElementById(`count-${status}`);
    if (countEl) countEl.textContent = String(items.length);

    if (items.length === 0) {
      cols[status].innerHTML = `<div class="kds-empty">Nenhum pedido nesta etapa.</div>`;
      return;
    }

    cols[status].innerHTML = items
      .map((o) => {
        const btnLabel =
          status === 'new'
            ? 'Aceitar pedido'
            : status === 'prep'
              ? 'Chamar motoboy'
              : 'Confirmar entrega';
        const btnClass =
          status === 'new' ? 'accept' : status === 'prep' ? 'dispatch' : 'done';
        return `
          <div class="kds-ticket" data-ticket-id="${o.id}">
            <div class="kt-head">
              <strong>#${o.id}</strong>
              <span class="kt-price">${o.eta}</span>
            </div>
            <div class="kt-customer">${o.customer}</div>
            <div class="kt-items">${o.items}</div>
            ${status !== 'new' ? `<span class="kt-code">Código: ${o.code}</span>` : ''}
            <button class="kt-btn ${btnClass}" data-advance="${o.id}" type="button">${btnLabel}</button>
          </div>
        `;
      })
      .join('');
  });

  document.querySelectorAll('[data-advance]').forEach((btn) => {
    btn.addEventListener('click', () => advanceKdsOrder(btn.dataset.advance));
  });

  if (highlightId && hasGsap) {
    const el = document.querySelector(`[data-ticket-id="${highlightId}"]`);
    if (el) {
      window.gsap.from(el, { y: 10, autoAlpha: 0, duration: 0.3, clearProps: 'transform' });
    }
  }
}

document.getElementById('btn-reset-kds')?.addEventListener('click', () => {
  kdsOrders = INITIAL_KDS.map((o) => ({ ...o }));
  showKdsToast('Demonstração reiniciada.');
  renderKdsBoard();
});

// Initial render
setRegion('BR');
