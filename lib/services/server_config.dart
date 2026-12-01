import 'package:flutter/foundation.dart' show kDebugMode, kIsWeb;

/// Базовый URL продакшн-сервера викторины.
class ServerConfig {
  ServerConfig._();

  /// Supply the customer's HTTPS endpoint at compile time, for example:
  /// flutter build appbundle --dart-define=API_BASE_URL=https://your-domain.example
  static String get baseUrl {
    const definedUrl = String.fromEnvironment('API_BASE_URL');
    // On web the page and the API come from the same server, so the page's own
    // origin is the default. A value passed with --dart-define still wins.
    final configuredUrl = definedUrl.isNotEmpty
        ? definedUrl
        : (kIsWeb ? Uri.base.origin : '');
    if (configuredUrl.isEmpty) {
      throw StateError('Set API_BASE_URL to the verified HTTPS server domain');
    }

    final base = Uri.tryParse(configuredUrl);
    final isLocalWebDevelopment =
        kDebugMode &&
        kIsWeb &&
        base != null &&
        base.scheme == 'http' &&
        const ['localhost', '127.0.0.1', '::1'].contains(base.host) &&
        base.userInfo.isEmpty &&
        !base.hasQuery &&
        !base.hasFragment;
    final isTemporaryIpWebPreview =
        kIsWeb &&
        base != null &&
        base.scheme == 'http' &&
        base.host == '159.194.220.7' &&
        (base.port == 80) &&
        (base.path.isEmpty || base.path == '/') &&
        base.userInfo.isEmpty &&
        !base.hasQuery &&
        !base.hasFragment;

    if (base == null ||
        !base.hasAuthority ||
        (base.scheme != 'https' &&
            !isTemporaryIpWebPreview &&
            !isLocalWebDevelopment)) {
      throw StateError(
        'API_BASE_URL must use HTTPS. HTTP is permitted only for the temporary web preview at http://159.194.220.7',
      );
    }

    return configuredUrl.replaceFirst(RegExp(r'/+$'), '');
  }

  static Uri uri(String path) {
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl$p');
  }
}
