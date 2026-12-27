(function () {
  var instances = {};

  function emit(viewId, payload) {
    window.postMessage(
      JSON.stringify({
        source: 'trazai_stripe',
        viewId: viewId,
        payload: payload,
      }),
      '*',
    );
  }

  function waitForStripe(callback, attempts) {
    if (typeof window.Stripe === 'function') {
      callback();
      return;
    }
    if ((attempts || 0) > 60) {
      callback(new Error('Não foi possível carregar o formulário de pagamento.'));
      return;
    }
    setTimeout(function () {
      waitForStripe(callback, (attempts || 0) + 1);
    }, 150);
  }

  window.TrazAiStripe = {
    mount: function (viewId, configJson) {
      var cfg = typeof configJson === 'string' ? JSON.parse(configJson) : configJson;
      var container = document.getElementById(viewId);
      if (!container) {
        setTimeout(function () {
          window.TrazAiStripe.mount(viewId, cfg);
        }, 80);
        return;
      }

      waitForStripe(function (loadErr) {
        if (loadErr) {
          emit(viewId, { type: 'error', message: loadErr.message });
          return;
        }
        try {
          window.TrazAiStripe.unmount(viewId);
          var isDark = !!cfg.isDark;
          var stripe = window.Stripe(cfg.publishableKey, {
            locale: cfg.locale || 'pt-BR',
          });
          var elements = stripe.elements({
            clientSecret: cfg.clientSecret,
            appearance: {
              theme: isDark ? 'night' : 'stripe',
              variables: {
                colorPrimary: '#EA1D2C',
                colorBackground: isDark ? '#1E2433' : '#F7F7F9',
                colorText: isDark ? '#F3F4F6' : '#14171F',
                colorTextSecondary: isDark ? '#9CA3AF' : '#646978',
                colorDanger: '#EA1D2C',
                fontFamily: 'Plus Jakarta Sans, -apple-system, BlinkMacSystemFont, sans-serif',
                borderRadius: '12px',
                spacingUnit: '4px',
              },
            },
          });

          container.innerHTML = '';
          var mountNode = document.createElement('div');
          mountNode.style.width = '100%';
          mountNode.style.padding = '2px';
          mountNode.style.boxSizing = 'border-box';
          container.appendChild(mountNode);

          if (cfg.savedCardId) {
            instances[viewId] = { stripe: stripe, elements: elements, cfg: cfg, reportHeight: function () {} };
            emit(viewId, { type: 'ready' });
            return;
          }
          var paymentElement = elements.create('payment', {
            layout: 'tabs',
            defaultValues: {
              billingDetails: {
                name: cfg.customerName || '',
                email: cfg.customerEmail || '',
              },
            },
          });

          function reportHeight() {
            var h = Math.max(190, Math.ceil(mountNode.scrollHeight + 16));
            emit(viewId, { type: 'height', height: h });
          }

          var observer =
            typeof ResizeObserver !== 'undefined'
              ? new ResizeObserver(reportHeight)
              : null;
          if (observer) observer.observe(mountNode);

          paymentElement.on('ready', function () {
            reportHeight();
            emit(viewId, { type: 'ready' });
          });
          paymentElement.on('change', function () {
            setTimeout(reportHeight, 120);
          });
          paymentElement.mount(mountNode);

          instances[viewId] = {
            stripe: stripe,
            elements: elements,
            paymentElement: paymentElement,
            observer: observer,
            cfg: cfg,
            reportHeight: reportHeight,
          };
        } catch (err) {
          emit(viewId, {
            type: 'error',
            message: (err && err.message) || 'Erro ao inicializar pagamento.',
          });
        }
      });
    },

    confirm: async function (viewId) {
      var inst = instances[viewId];
      if (!inst) {
        emit(viewId, {
          type: 'confirm_error',
          message: 'Formulário de pagamento ainda carregando.',
        });
        return;
      }
      try {
        var result = inst.cfg.savedCardId
          ? await inst.stripe.confirmCardPayment(inst.cfg.clientSecret, {payment_method: inst.cfg.savedCardId})
          : await inst.stripe.confirmPayment({
          elements: inst.elements,
          confirmParams: {
            return_url: inst.cfg.returnUrl || window.location.href,
            payment_method_data: {
              billing_details: {
                name: inst.cfg.customerName || undefined,
                email: inst.cfg.customerEmail || undefined,
              },
            },
          },
          redirect: 'if_required',
        });
        inst.reportHeight();
        if (result.error) {
          emit(viewId, {
            type: 'confirm_error',
            message: result.error.message || 'Não foi possível confirmar o pagamento.',
          });
          return;
        }
        var pi = result.paymentIntent;
        emit(viewId, {
          type: 'confirmed',
          status: pi ? pi.status : 'processing',
        });
      } catch (err) {
        emit(viewId, {
          type: 'confirm_error',
          message: (err && err.message) || 'Erro ao confirmar o pagamento.',
        });
      }
    },

    unmount: function (viewId) {
      var inst = instances[viewId];
      if (!inst) return;
      try {
        if (inst.observer) inst.observer.disconnect();
        if (inst.paymentElement) inst.paymentElement.unmount();
      } catch (e) {}
      delete instances[viewId];
    },
  };
})();
