import * as admin from 'firebase-admin';
import { logger } from 'firebase-functions/v2';

export interface PushPayload {
  title: string;
  body: string;
  data?: Record<string, string>;
  channelId?: string;
}

/**
 * Envia push notification FCM para um usuário (lendo `users/{uid}.fcmToken`)
 * e limpa automaticamente tokens expirados/inválidos.
 */
export async function sendPushToUser(uid: string, payload: PushPayload): Promise<boolean> {
  if (!uid) return false;
  const db = admin.firestore();
  const userSnap = await db.collection('users').doc(uid).get();
  if (!userSnap.exists) return false;

  const token = String(userSnap.data()?.fcmToken || '').trim();
  if (!token) return false;

  try {
    await admin.messaging().send({
      token,
      notification: {
        title: payload.title,
        body: payload.body,
      },
      data: payload.data,
      android: {
        priority: 'high',
        notification: {
          channelId: payload.channelId || 'trazai_orders',
          sound: 'default',
        },
      },
      apns: {
        payload: {
          aps: {
            sound: 'default',
            badge: 1,
          },
        },
      },
    });
    return true;
  } catch (err: unknown) {
    const code = (err as { code?: string })?.code || '';
    if (
      code === 'messaging/registration-token-not-registered' ||
      code === 'messaging/invalid-registration-token'
    ) {
      logger.info(`Removendo fcmToken inválido do usuário ${uid}`);
      await db.collection('users').doc(uid).update({ fcmToken: '' }).catch(() => {});
    } else {
      logger.warn(`Falha ao enviar push FCM para ${uid}`, { code, err });
    }
    return false;
  }
}

/**
 * Envia multicast FCM para até 500 tokens de uma só vez (ex.: motoboys próximos).
 */
export async function sendPushToUsers(
  targets: Array<{ uid: string; token: string }>,
  payload: PushPayload,
): Promise<number> {
  const valid = targets.filter((t) => t.token && t.token.trim().length > 10).slice(0, 500);
  if (valid.length === 0) return 0;

  const response = await admin.messaging().sendEachForMulticast({
    tokens: valid.map((t) => t.token),
    notification: {
      title: payload.title,
      body: payload.body,
    },
    data: payload.data,
    android: {
      priority: 'high',
      notification: {
        channelId: payload.channelId || 'trazai_dispatch',
        sound: 'default',
      },
    },
    apns: {
      payload: {
        aps: {
          sound: 'default',
          badge: 1,
        },
      },
    },
  });

  const db = admin.firestore();
  const cleanupTasks: Promise<unknown>[] = [];
  response.responses.forEach((res, idx) => {
    if (!res.success) {
      const code = res.error?.code || '';
      if (
        code === 'messaging/registration-token-not-registered' ||
        code === 'messaging/invalid-registration-token'
      ) {
        cleanupTasks.push(
          db.collection('users').doc(valid[idx].uid).update({ fcmToken: '' }).catch(() => {}),
        );
      }
    }
  });
  if (cleanupTasks.length > 0) {
    await Promise.allSettled(cleanupTasks);
  }
  return response.successCount;
}
