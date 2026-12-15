class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'SVARAM_API_BASE_URL',
    defaultValue: 'https://svaram-api.vercel.app',
  );

  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  static const String proMonthlyProductId = String.fromEnvironment(
    'PRO_PLAN_PRODUCT_ID',
    defaultValue: 'svaram_pro_monthly',
  );

  static const Duration apiTimeout = Duration(seconds: 20);
  static const Duration uploadTimeout = Duration(seconds: 60);
}
