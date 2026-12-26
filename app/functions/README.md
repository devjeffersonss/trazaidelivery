# TrazAi Cloud Functions v2 (Back-end Server-Side)

Back-end serverless em **Node 22 + TypeScript + Firebase Cloud Functions v2** (`southamerica-east1` — São Paulo) conectado ao projeto `saborja-delivery-582`.

## Funções Implementadas

| Função | Tipo | O que faz |
| :--- | :--- | :--- |
| `onOrderCreated` | Firestore Trigger (`orders/{id}`) | Audita cálculo financeiro contra `platform_config/default`, incrementa uso de cupom atomicamente e envia **Push FCM** de alta prioridade para o estabelecimento (ou motoboys em entregas avulsas). |
| `onOrderUpdated` | Firestore Trigger (`orders/{id}`) | Dispara **Push FCM** para o cliente em cada etapa (`aceito` + código 4 dígitos, `em_preparo`, `pronto_para_entrega`, `a_caminho`, `entregue`, `cancelado`) e convoca até 15 **motoboys online mais próximos** (filtrando país, aprovação, KYC e CNH vigente). |
| `expireUnacceptedOrders` | Agendada (`a cada 2 min`) | Cancela automaticamente pedidos em `aguardando_restaurante` acima de `restaurantAcceptTimeoutMinutes`, marca reembolso, grava `audit_logs` e notifica o cliente. |
| `onUserApprovalOrKycUpdated` | Firestore Trigger (`users/{uid}`) | Envia **Push FCM** imediato ao parceiro quando o Admin aprova, suspende ou solicita reenvio de documentos KYC. |
| `checkExpiredCourierLicenses` | Agendada (`a cada 24h`) | Coloca automaticamente motoboys com CNH / Carta de Condução vencida em `isOnline = false` e envia alerta push para renovação. |
| `createPaymentCharge` | Callable HTTPS (autenticada) | Gera cobrança server-side: **Asaas PIX** (Brasil) ou **Stripe PaymentIntent** (Portugal) em modo `live`, ou **Sandbox PIX EMV (CRC16) / Referência Multibanco** em modo `sandbox`. |
| `paymentWebhook` | Webhook HTTPS (`POST`) | Valida assinatura (`asaas-access-token` / HMAC `stripe-signature`), confirma `paymentStatus = 'pago'` de forma idempotente em transação Firestore e notifica o cliente. |
| `confirmDeliveryCodeServer` | Callable HTTPS (autenticada) | Valida o código de 4 dígitos em transação server-side garantindo que apenas o motoboy atribuído finalize a entrega. |

## Comandos

```powershell
cd app\functions
npm install
npm run build   # Compila TypeScript -> lib/
npm test        # Executa todos os testes unitários do back-end
```

## Publicação no Firebase (Requer Plano Blaze)

1. Copie `.env.example` para `.env` e preencha suas chaves (ou mantenha `PAYMENT_MODE=sandbox` para homologação).
2. No terminal dentro de `app/`:
```powershell
npx firebase-tools deploy --only functions
```
3. Configure no painel do **Asaas** ou **Stripe** a URL do webhook gerada após o deploy:
```text
https://southamerica-east1-saborja-delivery-582.cloudfunctions.net/paymentWebhook
```
