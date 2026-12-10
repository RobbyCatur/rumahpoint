/// Failure domain: representasi kegagalan yang ramah UI.
///
/// Murni Dart (tanpa Flutter/Dio) sehingga bisa dipakai di semua layer.
/// Repository mengembalikan Failure sebagai NILAI (via record), bukan
/// melempar exception mentah ke presentation.
sealed class Failure {
  const Failure(this.message, {this.code});

  final String? code;

  /// Pesan yang aman ditampilkan ke pengguna.
  final String message;
}

/// Kegagalan sumber data lokal (SharedPreferences, storage, cache).
class LocalFailure extends Failure {
  const LocalFailure(super.message, {super.code});
}

/// Kegagalan jaringan / server cloud.
class NetworkFailure extends Failure {
  const NetworkFailure(super.message, {super.code});

  /// Kode mesin dari backend, mis. `email_belum_diverifikasi`.
}
