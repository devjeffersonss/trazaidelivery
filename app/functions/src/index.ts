import * as admin from 'firebase-admin';

admin.initializeApp();

export {
  stripeCheckout,
  stripeCheckoutWebhook,
  stripeReturn,
  stripeElement,
  refundStripeOrder,
} from './payments/stripeCheckout';

// Triggers de pedidos, chat, SAC, comunicados & notificações FCM em tempo real
export {
  onOrderCreated,
  onOrderUpdated,
  onOrderMessageCreated,
  onSupportMessageCreated,
  onAnnouncementCreated,
} from './triggers/orderNotifications';

// Timeout automático de pedidos não aceitos
export { expireUnacceptedOrders } from './triggers/orderTimeouts';

// Notificações de aprovação / KYC & bloqueio automático de CNH vencida
export {
  onUserApprovalOrKycUpdated,
  checkExpiredCourierLicenses,
} from './triggers/kycAndCnh';

// Pagamentos server-side (Asaas BR / Stripe PT / Sandbox) + Webhook + Validação de código
export {
  createPaymentCharge,
  paymentWebhook,
  confirmDeliveryCodeServer,
} from './payments/paymentApi';

// Assinatura recorrente TrazAi Plus (Stripe Billing)
export { managePlusSubscription } from './payments/plusSubscription';

// Carteira e solicitações de saque (Lojas e Motoboys) + aprovação Admin
export { requestPayout, processPayoutRequest } from './payments/payouts';

export { storeMenu } from './storeMenu';
export { acceptDelivery } from './courierDispatch';
export { manageRegisteredAccount } from './adminAccounts';
export {
  getAdminSession,
  exportMyData,
  deleteMyAccount,
  getSignedDocumentUrl,
} from './security';
