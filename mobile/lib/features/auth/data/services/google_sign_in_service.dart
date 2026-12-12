import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../../core/api_config.dart';

class GoogleAuthException implements Exception {
  const GoogleAuthException(this.message);

  final String message;
}

/// Ambil ID token Google untuk ditukar backend. Domain/auth tidak menyentuh
/// package Google; repository hanya menerima token hasil service ini.
class GoogleSignInService {
  bool _siap = false;

  /// `null` berarti pengguna membatalkan dialog, bukan kegagalan.
  Future<String?> idToken() async {
    final clientId = kIsWeb ? googleWebClientId : googleServerClientId;
    if (clientId.isEmpty) {
      throw const GoogleAuthException(
        'Masuk dengan Google belum tersedia untuk versi ini. '
        'Coba lagi nanti atau gunakan email dan kata sandi.',
      );
    }
    try {
      if (!_siap) {
        await GoogleSignIn.instance.initialize(
          clientId: kIsWeb ? googleWebClientId : null,
          serverClientId: kIsWeb ? null : googleServerClientId,
        );
        _siap = true;
      }
      if (!GoogleSignIn.instance.supportsAuthenticate()) {
        throw const GoogleAuthException(
          'Google Sign-In di browser belum didukung build ini. '
          'Gunakan aplikasi Android.',
        );
      }
      final akun = await GoogleSignIn.instance.authenticate();
      final token = akun.authentication.idToken;
      if (token == null || token.isEmpty) {
        throw const GoogleAuthException(
          'Google tidak dapat menyelesaikan proses masuk. Coba lagi.',
        );
      }
      return token;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        return null;
      }
      throw GoogleAuthException(
        'Google Sign-In gagal: ${e.description ?? e.code}',
      );
    } on UnsupportedError {
      throw const GoogleAuthException(
        'Google Sign-In tidak didukung di platform ini.',
      );
    }
  }
}
