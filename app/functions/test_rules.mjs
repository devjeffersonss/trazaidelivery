import { readFileSync } from 'node:fs';
import { initializeTestEnvironment, assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { doc, setDoc, getDoc, updateDoc, deleteDoc, runTransaction, serverTimestamp } from 'firebase/firestore';
import { createRequire } from 'node:module';
import assert from 'node:assert/strict';

const env = await initializeTestEnvironment({
  projectId: 'demo-trazai',
  firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
});
try {
  const client = env.authenticatedContext('client').firestore();
  const order = {
    customerId: 'client', customerName: 'Cliente', customerAddress: 'Rua 1',
    restaurantId: 'store', restaurantName: 'Loja', restaurantOwnerId: 'demo',
    items: [{ dishId: 'item', name: 'Café', quantity: 1, unitPrice: 10 }],
    subtotal: 10, deliveryFee: 5, discount: 0, total: 15, notes: '', paymentDetails: '',
    createdAt: serverTimestamp(), updatedAt: serverTimestamp(), status: 'aguardando_restaurante',
    paymentMethod: 'dinheiro', paymentStatus: 'pendente_entrega',
  };
  await assertFails(setDoc(doc(client, 'orders/cash'), order));
  const profile = doc(client, 'users/client');
  const profileData = { name: 'Cliente', accountType: 'cliente', updatedAt: serverTimestamp() };
  await assertFails(setDoc(profile, { ...profileData, isPlusMember: true }));
  await assertFails(setDoc(profile, { ...profileData, referralBonusBalance: 10 }));
  await assertFails(setDoc(profile, { ...profileData, stripeCustomerId: 'cus_fake' }));
  await assertFails(setDoc(profile, { ...profileData, plusSubscriptionId: 'sub_fake' }));
  await assertFails(setDoc(profile, { ...profileData, plusStatus: 'active' }));
  await assertFails(setDoc(profile, { ...profileData, plusCancelAtPeriodEnd: true }));
  await assertFails(setDoc(profile, { ...profileData, plusUpdatedAt: serverTimestamp() }));
  await assertFails(setDoc(profile, { ...profileData, phoneVerified: true }));
  await assertSucceeds(setDoc(profile, profileData));
  await assertSucceeds(updateDoc(profile, { name: 'Cliente Novo', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { isPlusMember: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { referralBonusBalance: 10, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { plusExpiresAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  // Server-managed Stripe/Plus fields blocked for non-admin owner on update
  await assertFails(updateDoc(profile, { stripeCustomerId: 'cus_fake', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { plusSubscriptionId: 'sub_fake', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { plusStatus: 'active', updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { plusCancelAtPeriodEnd: true, updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { plusUpdatedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  // Owner can update fcmToken + fcmPlatform (<=32) + fcmUpdatedAt, blocked when >32 chars
  await assertSucceeds(updateDoc(profile, { fcmToken: 'tok_123', fcmPlatform: 'web', fcmUpdatedAt: serverTimestamp(), updatedAt: serverTimestamp() }));
  await assertFails(updateDoc(profile, { fcmPlatform: 'x'.repeat(33), updatedAt: serverTimestamp() }));
  // phoneVerified requires verified phone_number in Firebase Auth token (or admin)
  await assertFails(updateDoc(profile, { phoneVerified: true, updatedAt: serverTimestamp() }));
  const phoneClient = env.authenticatedContext('phone_user', { phone_number: '+5511999999999' }).firestore();
  await assertSucceeds(setDoc(doc(phoneClient, 'users/phone_user'), {
    name: 'Com Telefone', accountType: 'cliente', phoneVerified: true, updatedAt: serverTimestamp(),
  }));
  const unverified = env.authenticatedContext('other', {
    email: 'admin@saborja.com', email_verified: false,
  }).firestore();
  await assertFails(getDoc(doc(unverified, 'admins/other')));
  const verified = env.authenticatedContext('admin', {
    email: 'admin@saborja.com', email_verified: true,
  }).firestore();
  await assertSucceeds(getDoc(doc(verified, 'admins/admin')));
  const tariff = doc(verified, 'platform_config/default');
  await assertSucceeds(setDoc(tariff, {
    customerFeeMode: 'percent', restaurantFeeMode: 'percent', courierFeeMode: 'percent',
    customerFeePercent: 5, restaurantFeePercent: 5, courierFeePercent: 5,
    customerFeeFixed: 0, restaurantFeeFixed: 0, courierFeeFixed: 0,
    baseDeliveryFee: 4, perKmFee: 2, minDeliveryFee: 5, minOrderValue: 0,
    surgeLabel: '', surgeMultiplier: 1, maxDeliveryKm: 25, restaurantAcceptTimeoutMinutes: 15,
    heroTitle: 'Entrega', heroSubtitle: 'Ofertas', heroBadge: 'Plus',
    featuredRestaurantIds: [], showMotoboyBanner: false,
    dailyGoalDeliveries: 10, dailyGoalBonusBr: 10, dailyGoalBonusPt: 5,
    maintenanceMode: false, maintenanceMessage: 'Em manutenção',
    updatedAt: serverTimestamp(), updatedBy: 'admin@saborja.com',
  }));
  await assertSucceeds(runTransaction(verified, async tx => {
    const current = (await tx.get(tariff)).data();
    const { heroTitle, heroSubtitle, heroBadge, featuredRestaurantIds, showMotoboyBanner,
      restaurantAcceptTimeoutMinutes, ...settings } = current;
    tx.set(tariff, {
      ...settings, baseDeliveryFee: 2, perKmFee: 2.01, minDeliveryFee: 2,
      baseDeliveryFeePt: 2.5, perKmFeePt: 0.9, minDeliveryFeePt: 3, minOrderValuePt: 0,
      plusEnabled: true, plusFreeDeliveryMaxKm: 6, plusZeroPlatformFee: false,
      plusMonthlyPriceBr: 19.9, plusMonthlyPricePt: 4.99,
      referralBonusBr: 10, referralBonusPt: 5, updatedAt: serverTimestamp(),
    }, { merge: true });
  }));
  const savedTariff = (await getDoc(tariff)).data();
  assert.equal(savedTariff.perKmFee, 2.01);
  assert.equal(savedTariff.heroTitle, 'Entrega');
  await assertFails(updateDoc(tariff, { perKmFeePt: -1 }));
  await assertFails(updateDoc(tariff, { customerFeePercent: 51 }));
  await assertFails(updateDoc(tariff, { baseDeliveryFee: null }));
  await assertFails(updateDoc(tariff, { maintenanceMode: 'false' }));
  await assertFails(updateDoc(tariff, { unexpectedField: 1 }));
  await assertFails(updateDoc(doc(client, 'platform_config/default'), { perKmFeePt: 1 }));

  await assertSucceeds(updateDoc(doc(verified, 'users/client'), { phoneVerified: true, updatedAt: serverTimestamp() }));
  for (const paymentMethod of ['pix', 'mbway', 'multibanco', 'cartao_credito', 'cartao_debito']) {
    await assertFails(setDoc(doc(client, 'orders/' + paymentMethod),
      { ...order, paymentMethod, paymentStatus: 'pago' }));
  }
  await assertFails(setDoc(doc(client, 'stripe_checkouts/attempt'), { state: 'paid' }));
  await assertFails(getDoc(doc(client, 'stripe_checkouts/attempt')));
  const require = createRequire(import.meta.url);
  const admin = require('firebase-admin');
  const app = admin.initializeApp({ projectId: 'demo-trazai', storageBucket: 'demo-trazai.appspot.com' });
  const db = admin.firestore();
  try {
    const { settle, recordRefund } = require('./lib/payments/stripeCheckout.js');
    const id = 'a'.repeat(64);
    const ref = db.collection('stripe_checkouts').doc(id);
    const session = {
      id: 'cs_test_mock', metadata: { checkoutId: id }, client_reference_id: id,
      livemode: false, mode: 'payment', currency: 'eur', amount_total: 1500,
      status: 'complete', payment_status: 'unpaid', payment_intent: 'pi_mock',
    };
    await db.doc('restaurants/store').set({ isOpen: true, ownerId: 'demo', latitude: -23.55, longitude: -46.63 });
    const { acceptDelivery } = require('./lib/courierDispatch.js');
    const rider = env.authenticatedContext('rider').firestore();
    await db.doc('users/rider').set({ accountType: 'motoboy', approvalStatus: 'aprovado', countryCode: 'BR' });
    const ready = { ...order, status: 'pronto_para_entrega', countryCode: 'BR',
      destinationLat: -23.55, destinationLng: -46.63, deliveryCode: '1234' };
    for (const id of ['a', 'b', 'c']) {
      await db.doc('orders/' + id).set({ ...ready, createdAt: new Date(), updatedAt: new Date() });
    }
    await assertFails(updateDoc(doc(rider, 'orders/a'), {
      status: 'a_caminho', courierId: 'rider', updatedAt: serverTimestamp(),
    }));
    const accept = orderId => acceptDelivery.run({
      auth: {uid: 'rider', token: {}}, data: {orderId, courierLat: -23.55, courierLng: -46.63},
    });
    const results = await Promise.allSettled(['a', 'b', 'c'].map(accept));
    assert.equal(results.filter(r => r.status === 'fulfilled').length, 2, results.map(r => r.reason?.message).join(' | '));
    const assigned = (await db.collection('orders').where('courierId', '==', 'rider').get()).docs;
    assert.equal(assigned.length, 2);
    const assignedRef = doc(rider, 'orders/' + assigned[0].id);
    await assertFails(updateDoc(assignedRef, {status: 'entregue', deliveryCodeConfirmed: '1234', updatedAt: serverTimestamp()}));
    await assertSucceeds(updateDoc(assignedRef, {pickedUpAt: serverTimestamp(), updatedAt: serverTimestamp()}));
    await assertFails(updateDoc(assignedRef, {pickedUpAt: serverTimestamp(), updatedAt: serverTimestamp()}));
    await assertFails(getDoc(doc(rider, 'courier_dispatch/rider')));
    const ticket = {userId: 'client', userName: 'Cliente', userEmail: '', userRole: 'cliente',
      category: 'Atraso', subject: 'Atraso', description: 'Pedido atrasado', status: 'aberto',
      createdAt: serverTimestamp(), updatedAt: serverTimestamp(), orderId: 'a',
      photo: 'data:image/jpeg;base64,AAAA'};
    await assertSucceeds(setDoc(doc(client, 'support_tickets/own'), ticket));
    await assertFails(getDoc(doc(rider, 'support_tickets/own')));
    await assertFails(setDoc(doc(client, 'support_tickets/invalid'), {...ticket, orderId: 'other'}));
    await assertFails(setDoc(doc(client, 'support_tickets/remote'), {...ticket, photo: 'https://example.org/a.jpg'}));
    await db.doc('dishes/window').set({ownerId: 'demo', restaurantId: 'store', restaurantName: 'Loja',
      name: 'Café', description: '', category: 'Bebidas', price: 5, prepTime: '10 min', rating: 5,
      available: true, createdAt: new Date(), updatedAt: new Date()});
    const owner = env.authenticatedContext('demo').firestore();
    await db.doc('users/demo').set({ accountType: 'restaurante', approvalStatus: 'aprovado' });
    const dishRef = doc(owner, 'dishes/window');
    await assertSucceeds(updateDoc(dishRef, {saleWindow: '23:00-03:00', updatedAt: serverTimestamp()}));
    await assertFails(updateDoc(dishRef, {saleWindow: '25:00-03:00', updatedAt: serverTimestamp()}));
    await assertFails(updateDoc(doc(client, 'dishes/window'), {saleWindow: null, updatedAt: serverTimestamp()}));
    await db.doc('coupons/offer').set({ usedCount: 0, maxUses: 10 });
    await db.doc('users/merchant').set({ accountType: 'restaurante', approvalStatus: 'aprovado' });
    await db.doc('restaurants/merchant-store').set({ ownerId: 'merchant', isOpen: true });
    const merchant = env.authenticatedContext('merchant').firestore();
    const offer = { code: 'LOJA10', type: 'percent', value: 10, fundedBy: 'restaurante',
      restaurantId: 'merchant-store', ownerId: 'merchant', active: true, minOrderValue: 0,
      maxUses: 20, usedCount: 0, createdAt: serverTimestamp(), updatedAt: serverTimestamp() };
    const offerDoc = doc(merchant, 'coupons/merchant-offer');
    await assertFails(setDoc(doc(merchant, 'coupons/unowned'), { ...offer, restaurantId: 'store' }));
    await assertFails(setDoc(doc(merchant, 'coupons/invalid'), { ...offer, value: 101 }));
    await assertSucceeds(setDoc(offerDoc, offer));
    await assertSucceeds(updateDoc(offerDoc, { active: false, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(offerDoc, { usedCount: 1, updatedAt: serverTimestamp() }));
    await db.doc('orders/review').set({ ...order, createdAt: new Date(), updatedAt: new Date(),
      restaurantOwnerId: 'merchant', restaurantId: 'merchant-store', rating: 5, status: 'entregue' });
    await assertSucceeds(updateDoc(doc(merchant, 'orders/review'), { restaurantReply: 'Obrigado!' }));
    await assertFails(updateDoc(doc(merchant, 'orders/review'), { rating: 1, restaurantReply: 'Alteração' }));
    await assertFails(updateDoc(doc(client, 'orders/review'), { restaurantReply: 'Teste' }));
    await ref.set({ uid: 'client', state: 'creating', sessionId: session.id, couponId: 'offer',
      order: { restaurantId: 'store', restaurantOwnerId: 'demo', countryCode: 'PT',
        customerId: 'client', total: 15, paymentMethod: 'mbway' } });
    assert.equal(await settle(db, id, session), 'pending');
    assert.equal((await db.doc('orders/' + id).get()).exists, false);
    session.payment_status = 'paid';
    await assert.rejects(settle(db, id, { ...session, amount_total: 1499 }));
    await assert.rejects(settle(db, id, { ...session, currency: 'brl' }));
    await assert.rejects(settle(db, id, { ...session, livemode: true }));
    await Promise.all([settle(db, id, session), settle(db, id, session)]);
    assert.equal((await db.doc('orders/' + id).get()).get('paymentStatus'), 'pago');
    assert.equal((await db.doc('coupons/offer').get()).get('usedCount'), 1);
    await assertFails(updateDoc(doc(client, 'coupons/offer'), { usedCount: 2, updatedAt: serverTimestamp() }));
    const refund = { id: 're_mock', currency: 'eur', payment_intent: 'pi_mock', amount: 1500 };
    await recordRefund(id, { ...refund, status: 'pending' });
    await recordRefund(id, { ...refund, status: 'succeeded' });
    await recordRefund(id, { ...refund, status: 'pending' });
    assert.equal((await db.doc('orders/' + id).get()).get('paymentStatus'), 'reembolsado');
    await db.doc('users/client').update({ countryCode: 'BR', referralBonusBalance: 5 });
    const cashIds = ['cash1', 'cash2'];
    for (const cashId of cashIds) {
      await db.doc('stripe_checkouts/' + cashId).set({ state: 'creating', uid: 'client',
        order: { restaurantId: 'store', restaurantOwnerId: 'demo', customerId: 'client',
          countryCode: 'BR', paymentMethod: 'dinheiro', total: 15, cashbackUsed: 5 } });
    }
    const states = await Promise.all(cashIds.map(cashId => settle(db, cashId, null)));
    assert.deepEqual(states.sort(), ['expired', 'placed']);
    const cash = await db.collection('orders').where('paymentMethod', '==', 'dinheiro')
      .where('status', '==', 'aguardando_restaurante').get();
    assert.equal(cash.size, 1);
    assert.equal(cash.docs[0].get('paymentStatus'), 'pendente_entrega');

    // Server writes Stripe/Plus fields to user; owner must still be able to update own non-privileged fields
    await db.doc('users/client').set({
      stripeCustomerId: 'cus_srv_1',
      plusSubscriptionId: 'sub_srv_1',
      plusStatus: 'active',
      plusCancelAtPeriodEnd: false,
      plusUpdatedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });
    await assertSucceeds(updateDoc(profile, { name: 'Cliente Plus', updatedAt: serverTimestamp() }));

    // payout_requests security rules tests
    await db.doc('payout_requests/pr1').set({
      requesterUid: 'partnerA',
      requesterRole: 'motoboy',
      requesterName: 'Parceiro A',
      requesterEmail: 'a@example.com',
      countryCode: 'BR',
      currency: 'BRL',
      amount: 120.5,
      payoutMethod: 'pix',
      payoutDestination: 'a@example.com',
      status: 'pendente',
      note: '',
      adminNote: '',
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
      processedBy: null,
      processedAt: null,
    });
    const partnerA = env.authenticatedContext('partnerA').firestore();
    const partnerB = env.authenticatedContext('partnerB').firestore();
    await assertSucceeds(getDoc(doc(partnerA, 'payout_requests/pr1')));
    await assertFails(getDoc(doc(partnerB, 'payout_requests/pr1')));
    await assertFails(setDoc(doc(partnerA, 'payout_requests/pr_direct'), {
      requesterUid: 'partnerA', requesterRole: 'motoboy', amount: 50, countryCode: 'BR',
      currency: 'BRL', payoutMethod: 'pix', payoutDestination: 'a@example.com', status: 'pendente',
    }));
    await assertFails(updateDoc(doc(partnerA, 'payout_requests/pr1'), { status: 'aprovado' }));
    await assertFails(deleteDoc(doc(partnerA, 'payout_requests/pr1')));
    await assertFails(updateDoc(doc(verified, 'payout_requests/pr1'), {
      status: 'aprovado', adminNote: 'Aprovado no lote', updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(verified, 'payout_requests/pr1'), {
      status: 'pago', amount: 9999, updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(verified, 'payout_requests/pr1'), {
      status: 'invalido', updatedAt: serverTimestamp(),
    }));
    await assertFails(updateDoc(doc(verified, 'payout_requests/pr1'), {
      status: 'rejeitado', adminNote: 'x'.repeat(241), updatedAt: serverTimestamp(),
    }));
    await assertFails(deleteDoc(doc(verified, 'payout_requests/pr1')));

    const { requestPayout, processPayoutRequest, computePartnerWallet } = require('./lib/payments/payouts.js');
    const partner = uid => ({ uid, token: {} });
    const adminAuth = { uid: 'admin', token: { email_verified: true, email: 'admin@saborja.com' } };
    const processRequest = (payoutId, status) =>
      processPayoutRequest.run({ auth: adminAuth, data: { payoutId, status } });
    await db.doc('users/driver').set({ accountType: 'motoboy', approvalStatus: 'aprovado' });
    await db.doc('users/storeOwner').set({ accountType: 'restaurante', approvalStatus: 'aprovado' });
    const delivered = {
      status: 'entregue', paymentStatus: 'pago', paymentMethod: 'pix',
      countryCode: 'BR', courierId: 'driver', restaurantOwnerId: 'storeOwner',
      courierNetPayout: 20, courierTip: 5, restaurantNetPayout: 50,
    };
    await db.doc('orders/walletBR').set(delivered);
    await db.doc('orders/walletPT').set({
      ...delivered, countryCode: 'PT', paymentMethod: 'mbway', restaurantNetPayout: 15,
    });
    await db.doc('orders/cash').set({ ...delivered, paymentMethod: 'dinheiro' });
    await db.doc('orders/unpaid').set({ ...delivered, paymentStatus: 'pendente' });
    await db.doc('payouts/legacy').set({
      recipientId: 'driver', recipientRole: 'motoboy', status: 'pago', amount: 5,
    });
    assert.equal((await computePartnerWallet(db, 'driver', 'motoboy', 'BR')).availableBalance, 15);
    const br = { amount: 15, countryCode: 'BR', payoutDestination: 'test@example.com' };
    const submit = (uid, data) => requestPayout.run({ auth: partner(uid), data });
    const concurrent = await Promise.allSettled([
      submit('driver', { ...br, requestId: 'request_00000001' }),
      submit('driver', { ...br, requestId: 'request_00000002' }),
    ]);
    assert.equal(concurrent.filter(x => x.status === 'fulfilled').length, 1);
    const first = concurrent.find(x => x.status === 'fulfilled').value;
    assert.equal((await submit('driver', { ...br, requestId: first.id.slice('driver_'.length) })).id, first.id);
    await assert.rejects(processPayoutRequest.run({
      auth: partner('driver'), data: { payoutId: first.id, status: 'pago' },
    }));
    await assert.rejects(processPayoutRequest.run({
      auth: { uid: 'other', token: { email: 'admin@saborja.com', email_verified: false } },
      data: { payoutId: first.id, status: 'pago' },
    }));
    await processRequest(first.id, 'aprovado');
    await processRequest(first.id, 'rejeitado');
    assert.equal((await computePartnerWallet(db, 'driver', 'motoboy', 'BR')).availableBalance, 15);
    const pt = { amount: 10, countryCode: 'PT', payoutDestination: 'PT50000201231234567890154' };
    await assert.rejects(submit('storeOwner', { ...pt, payoutDestination: 'PT50' + '0'.repeat(21) }));
    const second = await submit('storeOwner', pt);
    await processRequest(second.id, 'aprovado');
    await processRequest(second.id, 'pago');
    await assert.rejects(processRequest(second.id, 'rejeitado'));
    assert.equal((await computePartnerWallet(db, 'storeOwner', 'restaurante', 'PT')).availableBalance, 5);
    assert.equal((await computePartnerWallet(db, 'storeOwner', 'restaurante', 'BR')).availableBalance, 50);
    const paid = (await db.doc('payout_requests/' + second.id).get()).data();
    assert.deepEqual(paid.orderShares, [{ orderId: 'walletPT', amount: 10 }]);
    const attach = data => processPayoutRequest.run({ auth: adminAuth, data: {
      action: 'attachReceipt', payoutId: second.id, base64: data,
    } });
    await assert.rejects(attach('bad'));
    if (process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
      const file = Buffer.from('%PDF-1.4\n% test fixture\n%%EOF').toString('base64');
      await attach(file);
      await assert.rejects(attach(file));
      const read = uid => submit(uid, { action: 'readReceipt', payoutId: second.id });
      assert.equal((await read('storeOwner')).base64, file);
      await assert.rejects(read('driver'));
    }
    const manual = await processPayoutRequest.run({ auth: adminAuth, data: {
      ...br, action: 'manual', recipientId: 'storeOwner', periodLabel: 'Teste', status: 'pendente',
    } });
    assert.equal((await computePartnerWallet(db, 'storeOwner', 'restaurante', 'BR')).availableBalance, 35);
    await processPayoutRequest.run({ auth: adminAuth, data: {
      action: 'settleManual', status: 'pago', payoutId: manual.id,
    } });
    await assert.rejects(processPayoutRequest.run({ auth: adminAuth, data: {
      ...br, action: 'manual', recipientId: 'storeOwner', periodLabel: 'Teste', status: 'pago',
    } }), error => error.code === 'already-exists');
    await assertFails(updateDoc(doc(verified, 'payouts/' + manual.id), { amount: 99 }));
    const previous = (await db.doc('payouts/' + manual.id).get()).data();
    await db.doc('payouts/dup').set(previous);
    const correction = {
      action: 'correctDuplicate', manual: true, payoutId: 'dup', keepId: manual.id,
      keepManual: true, reason: 'Mesma transferência registrada duas vezes', confirmed: true,
    };
    const correct = data => processPayoutRequest.run({ auth: adminAuth, data });
    await assert.rejects(correct({ ...correction, confirmed: false }));
    await assert.rejects(correct({ ...correction, keepId: 'legacy' }));
    await correct(correction);
    await assert.rejects(correct(correction));
    const fixed = (await db.doc('payouts/dup').get()).data();
    assert.equal(fixed.status, 'duplicado');
    assert.equal(fixed.correction.previousStatus, 'pago');
    assert.equal(fixed.correction.keptPath, 'payouts/' + manual.id);
    assert.equal((await computePartnerWallet(db, 'storeOwner', 'restaurante', 'BR')).availableBalance, 35);
    assert.equal((await db.collection('admin_logs').where('targetId', '==', 'dup').get()).size, 1);
    await assertFails(deleteDoc(doc(verified, 'payouts/' + manual.id)));

    console.log('Regras, confirmação pendente, moeda, valor, ambiente, payout_requests e campos de usuário validados.');
  } finally {
    await app.delete();
  }
} finally {
  await env.cleanup();
}
