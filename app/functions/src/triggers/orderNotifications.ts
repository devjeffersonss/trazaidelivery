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
import {
  PushLocale,
  PushPayload,
  sendLocalizedPushToUser,
  sendPushToTopic,
  sendPushToUsers,
} from '../utils/fcm';

export interface OrderStatusPushContext {
  orderId: string;
  shortCode: string;
  restaurantName: string;
  courierName?: string;
  deliveryCode?: string;
  rejectionReason?: string;
}

export const ARRIVING_RADIUS_KM = 0.3;

export function buildCourierArrivingNotification(
  ctx: OrderStatusPushContext,
  locale: PushLocale = 'pt-BR',
): PushPayload {
  const { orderId, shortCode } = ctx;
  const deliveryCode = (ctx.deliveryCode || '').trim();
  const courierName =
    (ctx.courierName || '').trim() ||
    (locale === 'en' ? 'Your courier' : locale === 'pt-PT' ? 'O seu estafeta' : 'Seu entregador');

  if (locale === 'en') {
    return {
      title: `Courier arriving • #${shortCode}`,
      body: deliveryCode
        ? `${courierName} is less than 300 m away! Have code ${deliveryCode} ready.`
        : `${courierName} is less than 300 m away!`,
      channelId: 'trazai_orders',
      tag: `order_arriving_${orderId}`,
      data: { type: 'courier_arriving', orderId, deliveryCode },
    };
  }
  if (locale === 'pt-PT') {
    return {
      title: `Estafeta a chegar • #${shortCode}`,
      body: deliveryCode
        ? `${courierName} está a menos de 300 m! Tenha o código ${deliveryCode} à mão.`
        : `${courierName} está a menos de 300 m da sua morada!`,
      channelId: 'trazai_orders',
      tag: `order_arriving_${orderId}`,
      data: { type: 'courier_arriving', orderId, deliveryCode },
    };
  }
  return {
    title: `Entregador chegando • #${shortCode}`,
    body: deliveryCode
      ? `${courierName} está a menos de 300 m! Tenha o código ${deliveryCode} em mãos.`
      : `${courierName} está a menos de 300 m do seu endereço!`,
    channelId: 'trazai_orders',
    tag: `order_arriving_${orderId}`,
    data: { type: 'courier_arriving', orderId, deliveryCode },
  };
}

/**
 * Monta título e corpo localizados (`pt-BR`, `pt-PT`, `en`) para cada mudança de status
 * do pedido, incluindo o código seguro de 4 dígitos no aceite e na saída para entrega.
 */
export function buildOrderStatusNotification(
  status: string,
  ctx: OrderStatusPushContext,
  locale: PushLocale = 'pt-BR',
): PushPayload | null {
  const { orderId, shortCode, restaurantName } = ctx;
  const deliveryCode = (ctx.deliveryCode || '').trim();
  const courierName =
    (ctx.courierName || '').trim() ||
    (locale === 'en' ? 'Partner courier' : 'Entregador parceiro');
  const reason = (ctx.rejectionReason || '').trim();

  switch (status) {
    case 'aceito':
      if (locale === 'en') {
        return {
          title: `Order #${shortCode} accepted!`,
          body: deliveryCode
            ? `${restaurantName} accepted your order. Delivery code: ${deliveryCode}.`
            : `${restaurantName} accepted your order.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status, deliveryCode },
        };
      }
      if (locale === 'pt-PT') {
        return {
          title: `Pedido #${shortCode} aceite!`,
          body: deliveryCode
            ? `${restaurantName} aceitou o seu pedido. Código de entrega: ${deliveryCode}.`
            : `${restaurantName} aceitou o seu pedido.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status, deliveryCode },
        };
      }
      return {
        title: `Pedido #${shortCode} aceito!`,
        body: deliveryCode
          ? `${restaurantName} aceitou seu pedido. Código de entrega: ${deliveryCode}.`
          : `${restaurantName} aceitou seu pedido.`,
        channelId: 'trazai_orders',
        tag: `order_${orderId}`,
        data: { type: 'order_status', orderId, status, deliveryCode },
      };

    case 'preparando':
      if (locale === 'en') {
        return {
          title: `Preparing order #${shortCode}`,
          body: `${restaurantName} started preparing your items.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status },
        };
      }
      if (locale === 'pt-PT') {
        return {
          title: `A preparar pedido #${shortCode}`,
          body: `${restaurantName} iniciou a preparação dos seus artigos.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status },
        };
      }
      return {
        title: `Preparando pedido #${shortCode}`,
        body: `${restaurantName} iniciou a separação/preparo dos seus itens.`,
        channelId: 'trazai_orders',
        tag: `order_${orderId}`,
        data: { type: 'order_status', orderId, status },
      };

    case 'pronto_para_entrega':
      if (locale === 'en') {
        return {
          title: `Order #${shortCode} is ready!`,
          body: `Calling a nearby courier to pick up at ${restaurantName}.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status },
        };
      }
      if (locale === 'pt-PT') {
        return {
          title: `Pedido #${shortCode} pronto!`,
          body: `Estamos a chamar um estafeta perto de ${restaurantName}.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status },
        };
      }
      return {
        title: `Pedido #${shortCode} pronto!`,
        body: `Estamos chamando um entregador próximo a ${restaurantName}.`,
        channelId: 'trazai_orders',
        tag: `order_${orderId}`,
        data: { type: 'order_status', orderId, status },
      };

    case 'a_caminho':
      if (locale === 'en') {
        return {
          title: `Courier on the way! (#${shortCode})`,
          body: deliveryCode
            ? `${courierName} picked up your order. Share code ${deliveryCode} on arrival.`
            : `${courierName} picked up your order. Track live on the map.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status, deliveryCode },
        };
      }
      if (locale === 'pt-PT') {
        return {
          title: `Estafeta a caminho! (#${shortCode})`,
          body: deliveryCode
            ? `${courierName} recolheu o pedido. Informe o código ${deliveryCode} na entrega.`
            : `${courierName} recolheu o seu pedido. Acompanhe o trajeto ao vivo no mapa.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_status', orderId, status, deliveryCode },
        };
      }
      return {
        title: `Motoboy a caminho! (#${shortCode})`,
        body: deliveryCode
          ? `${courierName} retirou seu pedido. Informe o código ${deliveryCode} na entrega.`
          : `${courierName} retirou seu pedido. Acompanhe o trajeto ao vivo no mapa.`,
        channelId: 'trazai_orders',
        tag: `order_${orderId}`,
        data: { type: 'order_status', orderId, status, deliveryCode },
      };

    case 'entregue':
      if (locale === 'en') {
        return {
          title: `Order #${shortCode} delivered!`,
          body: `Thanks for ordering with TrazAi! Rate your experience in the app.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_delivered', orderId, status },
        };
      }
      if (locale === 'pt-PT') {
        return {
          title: `Pedido #${shortCode} entregue!`,
          body: `Obrigado por pedir no TrazAi! Avalie a sua experiência na aplicação.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_delivered', orderId, status },
        };
      }
      return {
        title: `Pedido #${shortCode} entregue!`,
        body: `Obrigado por pedir no TrazAi! Conte para nós como foi sua experiência.`,
        channelId: 'trazai_orders',
        tag: `order_${orderId}`,
        data: { type: 'order_delivered', orderId, status },
      };

    case 'recusado':
    case 'cancelado':
      if (locale === 'en') {
        return {
          title:
            status === 'recusado'
              ? `Order #${shortCode} declined`
              : `Order #${shortCode} cancelled`,
          body: reason
            ? `Reason: ${reason}`
            : `Check order details and refund status in the app.`,
          channelId: 'trazai_orders',
          tag: `order_${orderId}`,
          data: { type: 'order_cancelled', orderId, status },
        };
      }
      return {
        title:
          status === 'recusado'
            ? `Pedido #${shortCode} recusado`
            : `Pedido #${shortCode} cancelado`,
        body: reason
          ? `Motivo: ${reason}`
          : locale === 'pt-PT'
            ? `Consulte os detalhes e o estado do reembolso na aplicação.`
            : `Consulte os detalhes e o status do reembolso no aplicativo.`,
        channelId: 'trazai_orders',
        tag: `order_${orderId}`,
        data: { type: 'order_cancelled', orderId, status },
      };

    default:
      return null;
  }
}

/**
 * Resolve qual participante deve receber o push de uma nova mensagem de chat do pedido.
 * Garante que o remetente nunca receba auto-notificação.
 */
export function resolveOrderChatRecipient(
  order: {
    customerId?: unknown;
    restaurantOwnerId?: unknown;
    courierId?: unknown;
  },
  message: {
    senderId?: unknown;
    senderRole?: unknown;
    channel?: unknown;
  },
): string | null {
  const senderId = String(message.senderId || '').trim();
  const senderRole = String(message.senderRole || '').trim();
  const channel = String(message.channel || 'loja').trim() || 'loja';

  const customerId = String(order.customerId || '').trim();
  const restaurantOwnerId = String(order.restaurantOwnerId || '').trim();
  const courierId = String(order.courierId || '').trim();

  let recipient = '';
  if (channel === 'motoboy') {
    recipient = senderRole === 'cliente' ? courierId : customerId;
  } else {
    recipient = senderRole === 'cliente' ? restaurantOwnerId : customerId;
  }

  if (!recipient || recipient === senderId || recipient === 'demo') {
    return null;
  }
  return recipient;
}

/**
 * Dispara automaticamente quando um novo pedido é criado:
 * 1) Audita o cálculo financeiro no servidor contra `platform_config/default`
 * 2) Desativa cupom se atingiu `maxUses`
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
        restaurantDiscount: Number(order.restaurantDiscount ?? 0),
        freeShipping: order.isPlusOrder === true && cfg?.plusEnabled !== false &&
          Number(order.distanceKm) <= (cfg?.plusFreeDeliveryMaxKm ?? 6),
        zeroCustomerFee: order.isPlusOrder === true && cfg?.plusEnabled !== false &&
          cfg?.plusZeroPlatformFee !== false,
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
    if (ownerId && ownerId !== 'demo') {
      const totalStr = formatMoney(Number(order.total || 0), cc);
      const customerName = String(order.customerName || 'Cliente');
      const storeName = String(order.restaurantName || 'sua loja');
      await sendLocalizedPushToUser(
        ownerId,
        (locale) => ({
          title:
            locale === 'en'
              ? `New order #${code}!`
              : `Novo pedido #${code}!`,
          body:
            locale === 'en'
              ? `${customerName} ordered ${totalStr} at ${storeName}.`
              : `${customerName} pediu ${totalStr} em ${storeName}.`,
          channelId: 'trazai_new_order',
          tag: `new_order_${orderId}`,
          data: {
            type: 'new_order',
            orderId,
            status: String(order.status || 'aguardando_restaurante'),
          },
        }),
        cc,
      );
    }
  },
);

/**
 * Dispara automaticamente em cada mudança de status ou nova avaliação de `orders/{orderId}`:
 * - Notifica Cliente (localizado em pt-BR / pt-PT / en, com código de 4 dígitos no aceite e na rota)
 * - Notifica Motoboys online próximos quando status muda para `pronto_para_entrega`
 * - Notifica Estabelecimento quando o cliente cancela ou avalia o pedido
 */
export const onOrderUpdated = onDocumentUpdated(
  { document: 'orders/{orderId}', region: REGION },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;

    const orderId = event.params.orderId;
    const code = shortOrderCode(orderId);
    const cc = String(after.countryCode || 'BR');
    const restaurantName = String(after.restaurantName || 'Estabelecimento');
    const ownerId = String(after.restaurantOwnerId || '');

    // 1. Mudança de status do pedido
    if (before.status !== after.status) {
      const status = String(after.status || '');
      const customerId = String(after.customerId || '');

      const tasks: Promise<unknown>[] = [];

      if (customerId) {
        tasks.push(
          sendLocalizedPushToUser(
            customerId,
            (locale) =>
              buildOrderStatusNotification(
                status,
                {
                  orderId,
                  shortCode: code,
                  restaurantName,
                  courierName: String(after.courierName || ''),
                  deliveryCode: String(after.deliveryCode || ''),
                  rejectionReason: String(after.rejectionReason || ''),
                },
                locale,
              ),
            cc,
          ),
        );
      }

      if (status === 'pronto_para_entrega') {
        tasks.push(notifyNearbyCouriers(orderId, after));
      }

      // Avisa o lojista se o pedido foi cancelado pelo cliente
      if (status === 'cancelado' && ownerId && ownerId !== 'demo' && ownerId !== customerId) {
        tasks.push(
          sendLocalizedPushToUser(
            ownerId,
            (locale) => ({
              title:
                locale === 'en'
                  ? `Order #${code} cancelled`
                  : `Pedido #${code} cancelado`,
              body:
                locale === 'en'
                  ? `The order at ${restaurantName} was cancelled.`
                  : `O pedido em ${restaurantName} foi cancelado.`,
              channelId: 'trazai_orders',
              tag: `order_cancel_${orderId}`,
              data: { type: 'order_cancelled', orderId, status },
            }),
            cc,
          ),
        );
      }

      await Promise.allSettled(tasks);
      return;
    }

    // 2. Nova avaliação enviada pelo cliente após a entrega
    if (before.rating == null && typeof after.rating === 'number' && ownerId && ownerId !== 'demo') {
      const stars = Math.round(after.rating);
      await sendLocalizedPushToUser(
        ownerId,
        (locale) => ({
          title:
            locale === 'en'
              ? `New ${stars}/5 rating on #${code}`
              : `Nova avaliação ${stars}/5 no pedido #${code}`,
          body:
            locale === 'en'
              ? `${after.customerName || 'A customer'} rated ${restaurantName}.`
              : `${after.customerName || 'Um cliente'} avaliou ${restaurantName}.`,
          channelId: 'trazai_orders',
          tag: `order_rating_${orderId}`,
          data: { type: 'order_rated', orderId },
        }),
        cc,
      );
      return;
    }

    // 3. Aviso automático "Entregador chegando" quando o GPS entra no raio de 300 m
    if (
      after.status === 'a_caminho' &&
      after.arrivingNotified !== true &&
      typeof after.courierLat === 'number' &&
      typeof after.courierLng === 'number' &&
      typeof after.destinationLat === 'number' &&
      typeof after.destinationLng === 'number'
    ) {
      const distKm = haversineKm(
        after.courierLat,
        after.courierLng,
        after.destinationLat,
        after.destinationLng,
      );
      const customerId = String(after.customerId || '');
      if (distKm <= ARRIVING_RADIUS_KM && customerId) {
        const orderRef = admin.firestore().collection('orders').doc(orderId);
        const claimed = await admin.firestore().runTransaction(async (tx) => {
          const snap = await tx.get(orderRef);
          const cur = snap.data();
          if (!cur || cur.status !== 'a_caminho' || cur.arrivingNotified === true) {
            return false;
          }
          tx.update(orderRef, { arrivingNotified: true });
          return true;
        }).catch(() => false);

        if (claimed) {
          await sendLocalizedPushToUser(
            customerId,
            (locale) =>
              buildCourierArrivingNotification(
                {
                  orderId,
                  shortCode: code,
                  restaurantName,
                  courierName: String(after.courierName || ''),
                  deliveryCode: String(after.deliveryCode || ''),
                },
                locale,
              ),
            cc,
          );
        }
      }
    }
  },
);

/**
 * Push FCM em tempo real para mensagens do chat do pedido (Loja ↔ Cliente e Motoboy ↔ Cliente).
 */
export const onOrderMessageCreated = onDocumentCreated(
  { document: 'orders/{orderId}/messages/{messageId}', region: REGION },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const orderId = event.params.orderId;
    const msg = snap.data();
    const text = String(msg.text || '').trim();
    if (!text) return;

    const db = admin.firestore();
    const orderSnap = await db.collection('orders').doc(orderId).get();
    if (!orderSnap.exists) return;

    const order = orderSnap.data()!;
    const recipientUid = resolveOrderChatRecipient(order, msg);
    if (!recipientUid) return;

    const channel = String(msg.channel || 'loja').trim() || 'loja';
    const senderName = String(msg.senderName || 'TrazAi').trim();
    const preview = text.length > 140 ? `${text.slice(0, 137)}...` : text;
    const shortCode = shortOrderCode(orderId);
    const cc = String(order.countryCode || 'BR');

    await sendLocalizedPushToUser(
      recipientUid,
      (locale) => ({
        title:
          channel === 'motoboy'
            ? locale === 'en'
              ? `Courier chat • #${shortCode}`
              : `Chat da entrega • #${shortCode}`
            : locale === 'en'
              ? `Message from ${senderName} (#${shortCode})`
              : `Mensagem de ${senderName} (#${shortCode})`,
        body: preview,
        channelId: 'trazai_chat',
        tag: `chat_${orderId}_${channel}`,
        data: {
          type: 'order_chat',
          orderId,
          channel,
        },
      }),
      cc,
    );
  },
);

/**
 * Push FCM quando a equipe de SAC responde um chamado em `support_tickets/{ticketId}/messages`.
 */
export const onSupportMessageCreated = onDocumentCreated(
  { document: 'support_tickets/{ticketId}/messages/{messageId}', region: REGION },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const msg = snap.data();
    if (String(msg.senderRole || '') !== 'suporte') return;

    const ticketId = event.params.ticketId;
    const text = String(msg.text || '').trim();
    if (!text) return;

    const db = admin.firestore();
    const ticketSnap = await db.collection('support_tickets').doc(ticketId).get();
    if (!ticketSnap.exists) return;

    const ticket = ticketSnap.data()!;
    const userId = String(ticket.userId || '').trim();
    if (!userId) return;

    const preview = text.length > 140 ? `${text.slice(0, 137)}...` : text;
    await sendLocalizedPushToUser(userId, (locale) => ({
      title:
        locale === 'en'
          ? 'TrazAi Support replied'
          : 'Nova resposta do SAC TrazAi',
      body: preview,
      channelId: 'trazai_support',
      tag: `support_${ticketId}`,
      data: {
        type: 'support_reply',
        ticketId,
      },
    }));
  },
);

/**
 * Push FCM automático para comunicados publicados pelo Gestor em `announcements/{announcementId}`.
 */
export const onAnnouncementCreated = onDocumentCreated(
  { document: 'announcements/{announcementId}', region: REGION },
  async (event) => {
    const snap = event.data;
    if (!snap) return;

    const data = snap.data();
    if (data.active === false) return;

    const title = String(data.title || 'Comunicado TrazAi').trim();
    const message = String(data.message || '').trim();
    if (!message) return;

    const targetRole = String(data.targetRole || 'todos').trim();
    const topic = targetRole === 'todos' ? 'all_users' : `role_${targetRole}`;

    await sendPushToTopic(topic, {
      title,
      body: message.length > 180 ? `${message.slice(0, 177)}...` : message,
      channelId: 'trazai_announcements',
      tag: `announcement_${event.params.announcementId}`,
      data: {
        type: 'announcement',
        announcementId: event.params.announcementId,
        targetRole,
      },
    });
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
    tag: `dispatch_${orderId}`,
    data: {
      type: 'delivery_offer',
      orderId,
      countryCode: cc,
    },
  });
}
