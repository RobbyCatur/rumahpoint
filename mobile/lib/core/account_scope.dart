import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/providers/auth_providers.dart';

/// Identitas pemilik cache. Null berarti belum ada akun terautentikasi.
/// ID server dipertahankan di sesi; email hanya untuk sesi lama tanpa ID.
/// Sesi yang masuk scope `id:` dan `email:` untuk akun sama harus menghasilkan
/// kunci yang sama, jadi fallback email memakai base64-url TANPA padding
/// (kunci SharedPreference + regex backend menolak karakter `-`/`_` tak aman).
final accountScopeProvider = Provider<String?>((ref) {
  final user = ref.watch(authControllerProvider.select((s) => s.user));
  if (user == null) return null;
  if (user.id != null && user.id!.isNotEmpty) return 'id:${user.id}';
  return 'email:${sessionOwnerEmail(user.email)}';
});

String sessionOwnerEmail(String email) {
  final raw = email.trim().toLowerCase();
  if (raw.isEmpty) return '';
  return _safeBase64(raw);
}

const _b64Alphabet =
    'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

/// Base64-url tanpa padding, hanya memakai karakter yang diterima kunci
/// penyimpanan dan validasi backend (`[A-Za-z0-9:_-]`).
String _safeBase64(String value) {
  final bytes = value.codeUnits;
  final out = StringBuffer();
  for (var i = 0; i < bytes.length; i += 3) {
    final b = bytes[i] << 16 |
        (i + 1 < bytes.length ? bytes[i + 1] << 8 : 0) |
        (i + 2 < bytes.length ? bytes[i + 2] : 0);
    final chunks = (i + 1 < bytes.length ? 4 : 2);
    for (var c = 0; c < chunks; c++) {
      out.write(_b64Alphabet[(b >> (18 - 6 * c)) & 63]);
    }
  }
  return out.toString();
}
