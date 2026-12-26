/// Configuração pública (client-side) do Stripe Payment Element embutido no app.
/// Contém apenas a Publishable Key (`pk_...`), nunca chaves secretas.
class StripeClientConfig {
  StripeClientConfig._();

  static const String publishableKey = String.fromEnvironment(
    'STRIPE_PUBLISHABLE_KEY',
    defaultValue:
        'pk_live_51UquITDes0WCMUISbvTaAQy88A3j8gJppJJPBnHuMnTeNiskCl32csLdyxfJKLeGLubShwU5jY0euvZpcJ0ZnaFx00gr2fYG8p',
  );

  static const String functionsBaseUrl = String.fromEnvironment(
    'FUNCTIONS_URL',
    defaultValue:
        'https://southamerica-east1-saborja-delivery-582.cloudfunctions.net',
  );

  static String get elementHostUrl =>
      '${functionsBaseUrl.replaceAll(RegExp(r'/+$'), '')}/stripeElement';

  static String get returnUrl =>
      '${functionsBaseUrl.replaceAll(RegExp(r'/+$'), '')}/stripeReturn?result=return';
}
