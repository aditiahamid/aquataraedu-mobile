import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import '../config/app_config.dart';

class SecurityCheckResult {
  final bool isCompromised;
  final String? reason;

  const SecurityCheckResult({required this.isCompromised, this.reason});
}

class SecurityService {
  static const MethodChannel _channel =
      MethodChannel('id.poyyoutech.aquataraedu/security');
  static final LocalAuthentication _localAuth = LocalAuthentication();

  /// Periksa apakah perangkat di-root, memakai test-keys, atau terpasang debugger.
  static Future<SecurityCheckResult> checkDeviceIntegrity() async {
    try {
      final result = await _channel.invokeMapMethod<String, dynamic>('checkIntegrity');
      if (result == null) {
        return const SecurityCheckResult(isCompromised: false);
      }
      final rooted = result['isRooted'] == true;
      final debugger = result['isDebuggerAttached'] == true;
      if (rooted) {
        return const SecurityCheckResult(
          isCompromised: true,
          reason: 'Perangkat terdeteksi dalam kondisi Root / tidak aman.',
        );
      }
      if (debugger) {
        return const SecurityCheckResult(
          isCompromised: true,
          reason: 'Debugger terdeteksi aktif pada perangkat.',
        );
      }
    } catch (_) {
      // Fallback aman bila platform channel belum tersedia
    }
    return const SecurityCheckResult(isCompromised: false);
  }

  /// Autentikasi biometrik / kunci layar perangkat (sidik jari, Face ID, PIN).
  static Future<bool> authenticateUser() async {
    try {
      final canCheck = await _localAuth.canCheckBiometrics;
      final isSupported = await _localAuth.isDeviceSupported();
      if (!canCheck && !isSupported) {
        return true; // Perangkat tanpa kunci layar tetap bisa masuk
      }
      return await _localAuth.authenticate(
        localizedReason: 'Verifikasi identitas untuk membuka AquataraEDU',
        options: const AuthenticationOptions(
          stickyAuth: true,
          biometricOnly: false,
        ),
      );
    } on PlatformException {
      return true;
    }
  }

  /// Validasi URL ketat: hanya HTTPS dan domain resmi AquataraEDU.
  static bool isAllowedWebViewUrl(Uri uri) {
    if (uri.scheme != 'https') return false;
    return AppConfig.allowedHosts.contains(uri.host.toLowerCase());
  }

  /// Validasi tautan eksternal yang boleh dibuka di aplikasi luar (WA, Xendit, tel, mailto).
  static bool isAllowedExternalUrl(Uri uri) {
    if (uri.scheme == 'tel' || uri.scheme == 'mailto' || uri.scheme == 'whatsapp') {
      return true;
    }
    if (uri.scheme == 'https') {
      return AppConfig.externalAllowedHosts.contains(uri.host.toLowerCase());
    }
    return false;
  }
}
