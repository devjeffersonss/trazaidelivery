import * as admin from 'firebase-admin';
import { logger } from 'firebase-functions/v2';

export type PushLocale = 'pt-BR' | 'pt-PT' | 'en';

export interface PushPayload {
  title: string;
  body: string;
  data?: Record<string, string>;
  channelId?: string;
  tag?: string;
  link?: string;
}

export function resolvePushLocale(
  preferredLanguage?: unknown,
  countryCode?: unknown,
): PushLocale {
  const raw = String(preferredLanguage || '').trim().toLowerCase();
  if (raw === 'en' || raw.startsWith('en-') || raw.startsWith('en_')) return 'en';
  if (raw === 'pt-pt' || raw === 'pt_pt') return 'pt-PT';
  if (raw === 'pt-br' || raw === 'pt_br') return 'pt-BR';
  const cc = String(countryCode || '').trim().toUpperCase();
  if (cc === 'PT') return 'pt-PT';
  return 'pt-BR';
}

function buildFcmCommonOptions(payload: PushPayload) {
  const channelId = payload.channelId || 'trazai_orders';
  const tag = payload.tag || payload.data?.orderId || channelId;
  return {
    notification: {
      title: payload.title,
      body: payload.body,
    },
    data: payload.data,
    android: {
      priority: 'high' as const,
      notification: {
        channelId,
        sound: 'default',
        tag,
      },
    },
    apns: {
      headers: {
        'apns-priority': '10',
      },
      payload: {
        aps: {
          sound: 'default',
          badge: 1,
        },
      },
    },
    webpush: {
      headers: {
        Urgency: 'high',
      },
      notification: {
        title: payload.title,
        body: payload.body,
        icon: '/trazai-favicon.png',
        badge: '/trazai-favicon.png',
        tag,
      },
      fcmOptions: {
        link: payload.link || '/',
      },
    },
  };
}

/**
 * Envia push notification FCM para um usuário (lendo `users/{uid}.fcmToken`)
 * e limpa automaticamente tokens expirados/inválidos.
 */
export async function sendPushToUser(uid: string, payload: PushPayload): Promise<boolean> {
  return sendLocalizedPushToUser(uid, () => payload);
}

/**
 * Lê `users/{uid}` uma única vez, resolve o idioma preferido (`pt-BR`, `pt-PT`, `en`)
 * e envia push FCM (Android, iOS/APNs e Web Push), limpando tokens inválidos.
 */
export async function sendLocalizedPushToUser(
  uid: string,
  buildPayload: (locale: PushLocale) => PushPayload | null,
  fallbackCountryCode?: string,
): Promise<boolean> {
  if (!uid) return false;
  const db = admin.firestore();
  const userSnap = await db.collection('users').doc(uid).get();
  if (!userSnap.exists) return false;

  const userData = userSnap.data() || {};
  const token = String(userData.fcmToken || '').trim();
  if (!token) return false;

  const locale = resolvePushLocale(
    userData.preferredLanguage,
    userData.countryCode || fallbackCountryCode,
  );
  const payload = buildPayload(locale);
  if (!payload) return false;

  try {
    await admin.messaging().send({
      token,
      ...buildFcmCommonOptions(payload),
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
    ...buildFcmCommonOptions({
      ...payload,
      channelId: payload.channelId || 'trazai_dispatch',
    }),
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

/**
 * Envia notificação FCM para um tópico (ex.: `all_users`, `role_cliente`, `role_restaurante`, `role_motoboy`).
 */
export async function sendPushToTopic(topic: string, payload: PushPayload): Promise<boolean> {
  const cleanTopic = topic.trim().replace(/[^a-zA-Z0-9-_.~%]/g, '');
  if (!cleanTopic) return false;
  try {
    await admin.messaging().send({
      topic: cleanTopic,
      ...buildFcmCommonOptions({
        ...payload,
        channelId: payload.channelId || 'trazai_announcements',
      }),
    });
    return true;
  } catch (err) {
    logger.warn(`Falha ao enviar push FCM para tópico ${cleanTopic}`, { err });
    return false;
  }
}
