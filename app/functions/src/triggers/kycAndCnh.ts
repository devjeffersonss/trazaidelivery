import * as admin from 'firebase-admin';
import { logger } from 'firebase-functions/v2';
import { onDocumentUpdated } from 'firebase-functions/v2/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';

import { REGION, isLicenseExpired } from '../config';
import { sendPushToUser } from '../utils/fcm';

/**
 * Envia push FCM imediato para Estabelecimentos e Motoboys sempre que o Gestor
 * aprovar, suspender, recusar a conta ou revisar os documentos KYC.
 */
export const onUserApprovalOrKycUpdated = onDocumentUpdated(
  { document: 'users/{uid}', region: REGION },
  async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after) return;

    const uid = event.params.uid;

    // 1. Mudança de aprovação da conta
    if (before.approvalStatus !== after.approvalStatus) {
      const status = String(after.approvalStatus || '');
      const reason = String(after.approvalReason || '').trim();
      if (status === 'aprovado') {
        await sendPushToUser(uid, {
          title: 'Sua conta TrazAi foi aprovada!',
          body: 'Você já pode operar normalmente no aplicativo.',
          data: { type: 'approval_updated', status },
        });
      } else if (status === 'suspenso' || status === 'recusado') {
        await sendPushToUser(uid, {
          title:
            status === 'suspenso'
              ? 'Conta temporariamente suspensa'
              : 'Cadastro não aprovado',
          body: reason || 'Abra o aplicativo para ver detalhes ou falar com o suporte.',
          data: { type: 'approval_updated', status },
        });
      }
    }

    // 2. Mudança de status dos documentos KYC do motoboy
    if (before.documentsStatus !== after.documentsStatus) {
      const kycStatus = String(after.documentsStatus || '');
      const reason = String(after.documentsRejectionReason || '').trim();
      if (kycStatus === 'aprovado') {
        await sendPushToUser(uid, {
          title: 'Documentos KYC aprovados!',
          body: 'Sua CNH/Carta e seus documentos foram validados. Você já pode ficar online!',
          data: { type: 'kyc_updated', status: kycStatus },
        });
      } else if (kycStatus === 'reprovado') {
        await sendPushToUser(uid, {
          title: 'Reenvio de documentos necessário',
          body: reason || 'Verifique os detalhes na tela de Documentos (KYC) e reenvie.',
          data: { type: 'kyc_updated', status: kycStatus },
        });
      }
    }
  },
);

/**
 * Varredura diária de CNH / Carta de Condução vencida:
 * Coloca motoboys com habilitação expirada em modo offline automaticamente
 * e dispara notificação push pedindo renovação.
 */
export const checkExpiredCourierLicenses = onSchedule(
  {
    schedule: 'every 24 hours',
    region: REGION,
    timeZone: 'America/Sao_Paulo',
  },
  async () => {
    const db = admin.firestore();
    const now = new Date();

    const snap = await db
      .collection('users')
      .where('accountType', '==', 'motoboy')
      .where('isOnline', '==', true)
      .get();

    let blockedCount = 0;
    for (const doc of snap.docs) {
      const data = doc.data();
      if (!isLicenseExpired(data.cnhExpiryDate, now)) continue;

      await doc.ref.update({
        isOnline: false,
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      });

      await sendPushToUser(doc.id, {
        title: 'Habilitação vencida • Modo offline ativado',
        body: 'Envie sua CNH / Carta de Condução renovada em Documentos (KYC) para voltar a rodar.',
        data: { type: 'cnh_expired' },
      });

      blockedCount++;
    }

    if (blockedCount > 0) {
      logger.info(`CNH Expiry Guard colocou ${blockedCount} motoboy(s) offline.`);
    }
  },
);
