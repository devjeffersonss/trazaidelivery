import * as admin from 'firebase-admin';
import { logger } from 'firebase-functions/v2';
import { onSchedule } from 'firebase-functions/v2/scheduler';

import { DEFAULT_BR_CONFIG, REGION, shortOrderCode } from '../config';

/**
 * Executa a cada 2 minutos para cancelar automaticamente pedidos que ficaram
 * em `aguardando_restaurante` acima do limite configurado no Painel Gestor
 * (`platform_config/default.restaurantAcceptTimeoutMinutes`, padrão 15 min).
 * O estorno automático e o push para o cliente são disparados na transição de status.
 */
export const expireUnacceptedOrders = onSchedule(
  {
    schedule: 'every 2 minutes',
    region: REGION,
    timeZone: 'America/Sao_Paulo',
  },
  async () => {
    const db = admin.firestore();

    const cfgSnap = await db.collection('platform_config').doc('default').get();
    const timeoutMinutes = Math.max(
      3,
      Number(
        cfgSnap.data()?.restaurantAcceptTimeoutMinutes ??
          DEFAULT_BR_CONFIG.restaurantAcceptTimeoutMinutes,
      ),
    );

    const cutoff = admin.firestore.Timestamp.fromMillis(
      Date.now() - timeoutMinutes * 60 * 1000,
    );

    const staleSnap = await db
      .collection('orders')
      .where('status', '==', 'aguardando_restaurante')
      .where('createdAt', '<=', cutoff)
      .limit(50)
      .get();

    if (staleSnap.empty) return;

    let expiredCount = 0;
    for (const orderDoc of staleSnap.docs) {
      const data = orderDoc.data();
      const nextPaymentStatus =
        data.paymentStatus === 'pago' ? 'reembolso_pendente' : data.paymentStatus || 'cancelado';

      const batch = db.batch();
      batch.update(orderDoc.ref, {
        status: 'cancelado',
        paymentStatus: nextPaymentStatus,
        rejectionReason: `Tempo limite de aceite (${timeoutMinutes} min) excedido — cancelamento automático.`,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      const auditRef = db.collection('audit_logs').doc();
      batch.set(auditRef, {
        action: 'Cancelamento automático por timeout de aceite',
        targetType: 'pedido',
        targetId: orderDoc.id,
        targetName: `#${shortOrderCode(orderDoc.id)} • ${data.restaurantName || 'Loja'}`,
        reason: `Sem resposta da loja após ${timeoutMinutes} minutos`,
        adminEmail: 'system@trazai.cloud',
        createdAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      await batch.commit();
      expiredCount++;
    }

    logger.info(`Timeout automático processado: ${expiredCount} pedido(s) cancelado(s).`);
  },
);
