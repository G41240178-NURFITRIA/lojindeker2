import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Konfigurasi koneksi SATUSEHAT Kemenkes (HL7 FHIR R4).
///
/// Membaca variabel dari `.env`:
/// - `SATUSEHAT_ENV` (`sandbox` | `dev` | `production`, default `sandbox`)
/// - `SATUSEHAT_AUTH_URL` (opsional, override endpoint OAuth2)
/// - `SATUSEHAT_BASE_URL` (opsional, override endpoint FHIR R4)
/// - `SATUSEHAT_CLIENT_ID` (dari Portal SATUSEHAT Platform / dosen)
/// - `SATUSEHAT_CLIENT_SECRET` (dari Portal SATUSEHAT Platform / dosen)
/// - `SATUSEHAT_ORG_ID` (Organization ID Fasyankes)
/// - `SATUSEHAT_PROXY_URL` (opsional, contoh: `http://localhost:8085` untuk Flutter Web agar bebas CORS)
class SatuSehatConfig {
  SatuSehatConfig._();

  static String _envValue(String key, {String defaultValue = ''}) {
    try {
      final val = dotenv.env[key];
      if (val != null && val.trim().isNotEmpty) {
        return val.trim();
      }
    } catch (_) {
      // Aman saat dipanggil di unit test tanpa dotenv.load()
    }
    return defaultValue;
  }

  /// Environment target: `sandbox` (staging), `dev`, atau `production`.
  static String get environment =>
      _envValue('SATUSEHAT_ENV', defaultValue: 'sandbox').toLowerCase();

  /// Base URL OAuth2 SATUSEHAT.
  static String get authUrl {
    final custom = _envValue('SATUSEHAT_AUTH_URL');
    if (custom.isNotEmpty) return _trimTrailingSlash(custom);
    switch (environment) {
      case 'production':
      case 'prod':
        return 'https://api-satusehat.kemkes.go.id/oauth2/v1';
      case 'dev':
      case 'development':
        return 'https://api-satusehat-dev.dto.kemkes.go.id/oauth2/v1';
      default:
        return 'https://api-satusehat-stg.dto.kemkes.go.id/oauth2/v1';
    }
  }

  /// Base URL FHIR R4 SATUSEHAT.
  static String get baseUrl {
    final custom = _envValue('SATUSEHAT_BASE_URL');
    if (custom.isNotEmpty) return _trimTrailingSlash(custom);
    switch (environment) {
      case 'production':
      case 'prod':
        return 'https://api-satusehat.kemkes.go.id/fhir-r4/v1';
      case 'dev':
      case 'development':
        return 'https://api-satusehat-dev.dto.kemkes.go.id/fhir-r4/v1';
      default:
        return 'https://api-satusehat-stg.dto.kemkes.go.id/fhir-r4/v1';
    }
  }

  static String get clientId => _envValue('SATUSEHAT_CLIENT_ID');
  static String get clientSecret => _envValue('SATUSEHAT_CLIENT_SECRET');
  static String get organizationId => _envValue('SATUSEHAT_ORG_ID');

  /// URL backend proxy lokal/server (disarankan untuk Flutter Web agar bebas CORS
  /// dan menjaga Client Secret tidak terekspos di browser).
  static String get proxyUrl =>
      _trimTrailingSlash(_envValue('SATUSEHAT_PROXY_URL'));

  /// True jika proxy terkonfigurasi ATAU Client ID + Client Secret sudah diisi di `.env`.
  static bool get isLiveConfigured =>
      proxyUrl.isNotEmpty || (clientId.isNotEmpty && clientSecret.isNotEmpty);

  static String get environmentLabel {
    if (!isLiveConfigured) return 'Mode Simulasi Sandbox';
    switch (environment) {
      case 'production':
      case 'prod':
        return 'SATUSEHAT Production';
      case 'dev':
      case 'development':
        return 'SATUSEHAT Dev Live';
      default:
        return 'SATUSEHAT Sandbox Live';
    }
  }

  static String _trimTrailingSlash(String url) {
    var result = url.trim();
    while (result.endsWith('/')) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }
}
