/// Configuración inyectada en compilación vía `--dart-define` (OWASP MASVS:
/// prohibido empaquetar `.env` en `assets/` dentro del APK).
///
/// Ejemplo de ejecución:
/// flutter run \
///   --dart-define=SUPABASE_URL=https://unlerugkbhdrsfrkalxa.supabase.co \
///   --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_eK_ISGXAwg-mX4FXekPqHQ_OFENUjSw
class AppConfig {
  AppConfig._();

  static const String appName = 'CisneGo';
  static const String projectSubtitle = 'Ruta Segura El Cisne · Catamayo–Loja';

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://unlerugkbhdrsfrkalxa.supabase.co',
  );

  /// Clave pública (publishable). Nunca colocar `service_role` en el cliente móvil.
  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_eK_ISGXAwg-mX4FXekPqHQ_OFENUjSw',
  );

  static String get syncBundleUrl => '$supabaseUrl/functions/v1/sync-bundle';
  static String get syncBatchUrl => '$supabaseUrl/functions/v1/sync-batch';
  static String get verifyQrStampUrl => '$supabaseUrl/functions/v1/verify-qr-stamp';
}
