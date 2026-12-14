int _clientIdCounter = 0;

/// Identitas lokal unik per entri riwayat: kunci idempoten sinkronisasi akun.
///
/// Microseconds saja bisa tabrakan (dua prediksi cepat); counter menambah
/// jaminan tanpa bergantung jam perangkat. Tinggal di domain karena
/// [Prediction] (termasuk hasil konversi rekomendasi budget) perlu punya
/// identitas sejak dibuat, bukan saat diserialisasi.
String generateClientId() =>
    'local:${DateTime.now().microsecondsSinceEpoch}:${_clientIdCounter++}';
