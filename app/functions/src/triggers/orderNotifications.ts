import * as admin from 'firebase-admin';
import { logger } from 'firebase-functions/v2';
import { onDocumentCreated, onDocumentUpdated } from 'firebase-functions/v2/firestore';

import {
  REGION,
  calculateAuthoritativePricing,
  formatMoney,
  haversineKm,
  isLicenseExpired,
  shortOrderCode,
} from '../config';
import { sendPushToUser, sendPushToUsers } from '../utils/fcm';

/**
 * Dispara automaticamente quando um novo pedido é criado:
 * 1) Audita o cálculo financeiro no servidor contra `platform_config/default`
 * 2) Incrementa atomicamente `usedCount` do cupom (se aplicado)
 * 3) Envia push FCM em alta prioridade para o dono do estabelecimento (ou motoboys se entrega avulsa)
 */
export const onOrderCreated = onDocumentCreated(
  { document: 'orders/{orderId}', region: REGION },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const orderId = event.params.orderId;
    const order = snap.data();
    const db = admin.firestore();
    const code = shortOrderCode(orderId);
    const cc = String(order.countryCode || 'BR');

    // 1. Auditoria server-side de integridade financeira
    try {
      const cfgSnap = await db.collection('platform_config').doc('default').get();
      const cfg = cfgSnap.exists ? cfgSnap.data() : undefined;
      const expected = calculateAuthoritativePricing({
        subtotal: Number(order.subtotal || 0),
        distanceKm: Number(order.distanceKm || 2.5),
        discount: Number(order.discount || 0),
        cashbackUsed: Number(order.cashbackUsed || 0),
        courierTip: Number(order.courierTip || 0),
        countryCode: cc,
        config: cfg,
      });

      const reportedTotal = Number(order.total || 0);
      if (Math.abs(reportedTotal - expected.customerTotal) > 1.5) {
        logger.warn('Divergência de preço detectada em novo pedido', {
          orderId,
          reportedTotal,
          expectedTotal: expected.customerTotal,
        });
        await db.collection('audit_logs').add({
          action: 'Alerta: divergência no cálculo do pedido',
          targetType: 'pedido',
          targetId: orderId,
          targetName: `#${code} • ${order.restaurantName || 'Loja'}`,
          reason: `Informado ${formatMoney(reportedTotal, cc)} vs Esperado ${formatMoney(expected.customerTotal, cc)}`,
          adminEmail: 'system@trazai.cloud',
          createdAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
    } catch (err) {
      logger.warn('Falha na auditoria financeira do pedido', { orderId, err });
    }

    // 2. Auditoria do cupom (o incremento é feito pelo fluxo de checkout)
    const couponCode = String(order.couponCode || '').trim().toUpperCase();
    if (couponCode) {
      const couponSnap = await db.collection('coupons').doc(couponCode).get().catch(() => null);
      if (couponSnap?.exists) {
        const cData = couponSnap.data()!;
        const maxUses = Number(cData.maxUses || 0);
        const usedCount = Number(cData.usedCount || 0);
        if (maxUses > 0 && usedCount >= maxUses && cData.active !== false) {
          await couponSnap.ref
            .update({ active: false, updatedAt: admin.firestore.FieldValue.serverTimestamp() })
            .catch(() => {});
        }
      }
    }

    // 3. Push FCM imediato
    if (order.isExternalDispatch === true || order.status === 'pronto_para_entrega') {
      await notifyNearbyCouriers(orderId, order);
      return;
    }

    const ownerId = String(order.restaurantOwnerId || '');
    if (ownerId) {
      await sendPushToUser(ownerId, {
        title: `Novo pedido #${code}!`,
        body: `${order.customerName || 'Cliente'} pediu ${formatMoney(Number(order.total || 0), cc)} em ${order.restaurantName || 'sua loja'}.`,
        channelId: 'trazai_new_order',
        data: {
          type: 'new_order',
          orderId,
          status: String(order.status || 'aguardando_restaurante'),
        },
      });
    }
  },
);

/**
 * Dispara automaticamente em cada mudança de status de `orders/{orderId}`:
 * - Notifica Cliente (aceito com código 4 dígitos, em preparo, a caminho, entregue, cancelado/recusado)
 * - Notifica Motoboys online próximos quando status muda para `pronto_para_entrega`
 */
export const onOrderUpdated = onDocumentUpdated(
  { document: 'orders/{orderId}', region: REGION },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;

    if (before.status === after.status) return;

    const orderId = event.params.orderId;
    const code = shortOrderCode(orderId);
    const status = String(after.status || '');
    const customerId = String(after.customerId || '');
    const restaurantName = String(after.restaurantName || 'Estabelecimento');

    switch (status) {
      case 'aceito': {
        const deliveryCode = String(after.deliveryCode || '');
        await sendPushToUser(customerId, {
          title: `Pedido #${code} aceito!`,
          body: deliveryCode
            ? `${restaurantName} aceitou seu pedido. Código de entrega: ${deliveryCode}.`
            : `${restaurantName} aceitou seu pedido.`,
          data: { type: 'order_status', orderId, status },
        });
        break;
      }

      case 'preparando': {
        await sendPushToUser(customerId, {
          title: `Preparando pedido #${code}`,
          body: `${restaurantName} iniciou a separação/preparo dos seus itens.`,
          data: { type: 'order_status', orderId, status },
        });
        break;
      }

      case 'pronto_para_entrega': {
        await Promise.allSettled([
          sendPushToUser(customerId, {
            title: `Pedido #${code} pronto!`,
            body: `Estamos chamando um entregador próximo a ${restaurantName}.`,
            data: { type: 'order_status', orderId, status },
          }),
          notifyNearbyCouriers(orderId, after),
        ]);
        break;
      }

      case 'a_caminho': {
        const courierName = String(after.courierName || 'Entregador parceiro');
        await sendPushToUser(customerId, {
          title: `Motoboy a caminho! (#${code})`,
          body: `${courierName} retirou seu pedido. Acompanhe o trajeto ao vivo no mapa.`,
          data: { type: 'order_status', orderId, status },
        });
        break;
      }

      case 'entregue': {
        await sendPushToUser(customerId, {
          title: `Pedido #${code} entregue!`,
          body: `Obrigado por pedir no TrazAi! Conte para nós como foi sua experiência.`,
          data: { type: 'order_delivered', orderId, status },
        });
        break;
      }

      case 'recusado':
      case 'cancelado': {
        const reason = String(after.rejectionReason || '').trim();
        await sendPushToUser(customerId, {
          title:
            status === 'recusado'
              ? `Pedido #${code} recusado`
              : `Pedido #${code} cancelado`,
          body: reason
            ? `Motivo: ${reason}`
            : `Consulte os detalhes e o status do reembolso no aplicativo.`,
          data: { type: 'order_cancelled', orderId, status },
        });
        break;
      }

      default:
        break;
    }
  },
);

async function notifyNearbyCouriers(
  orderId: string,
  order: admin.firestore.DocumentData,
): Promise<void> {
  const db = admin.firestore();
  const cc = String(order.countryCode || 'BR').toUpperCase();
  const declined = new Set<string>(
    Array.isArray(order.declinedCourierIds) ? order.declinedCourierIds : [],
  );

  // Busca coordenadas do estabelecimento para priorizar motoboys mais próximos
  let storeLat: number | null = null;
  let storeLng: number | null = null;
  const restaurantId = String(order.restaurantId || '');
  if (restaurantId) {
    const storeSnap = await db.collection('restaurants').doc(restaurantId).get();
    if (storeSnap.exists) {
      const sData = storeSnap.data();
      if (typeof sData?.latitude === 'number' && typeof sData?.longitude === 'number') {
        storeLat = sData.latitude;
        storeLng = sData.longitude;
      }
    }
  }

  const couriersSnap = await db
    .collection('users')
    .where('accountType', '==', 'motoboy')
    .where('isOnline', '==', true)
    .get();

  const candidates: Array<{ uid: string; token: string; distKm: number }> = [];
  for (const doc of couriersSnap.docs) {
    if (declined.has(doc.id)) continue;
    const u = doc.data();
    if ((u.approvalStatus || 'aprovado') !== 'aprovado') continue;
    if (u.documentsStatus && u.documentsStatus !== 'aprovado') continue;
    if (isLicenseExpired(u.cnhExpiryDate)) continue;
    if (u.countryCode && String(u.countryCode).toUpperCase() !== cc) continue;

    const token = String(u.fcmToken || '').trim();
    if (!token) continue;

    let distKm = 5.0;
    if (
      storeLat !== null &&
      storeLng !== null &&
      typeof u.lastLat === 'number' &&
      typeof u.lastLng === 'number'
    ) {
      distKm = haversineKm(storeLat, storeLng, u.lastLat, u.lastLng);
      if (distKm > 25) continue;
    }
    candidates.push({ uid: doc.id, token, distKm });
  }

  candidates.sort((a, b) => a.distKm - b.distKm);
  const topTargets = candidates.slice(0, 15);
  if (topTargets.length === 0) return;

  const kmLabel = `${Number(order.distanceKm || 2.5).toFixed(1).replace('.', ',')} km`;
  const payout = formatMoney(Number(order.courierNetPayout || order.deliveryFee || 0), cc);

  await sendPushToUsers(topTargets, {
    title: `Nova corrida disponível • ${payout}`,
    body: `Coleta em ${order.restaurantName || 'Estabelecimento'} • Rota de ${kmLabel}. Arraste para aceitar!`,
    channelId: 'trazai_dispatch',
    data: {
      type: 'delivery_offer',
      orderId,
      countryCode: cc,
    },
  });
}
