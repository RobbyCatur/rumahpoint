/// Alamat backend web (auth, riwayat, statistik).
///
/// Bukan cloud ML: prediksi memakai [mlBaseUrl]. Nilai bawaan cocok untuk
/// desktop atau perangkat dengan `adb reverse tcp:8080 tcp:8080`; emulator
/// Android memakai `--dart-define=API_URL=http://10.0.2.2:8080`. Kalau port
/// 8080 di mesin pengembang sudah dipakai layanan lain, jalankan backend di
/// port lain (`PORT=8085 python web/app.py`) dan sesuaikan `API_URL`.
const String apiBaseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8080',
);

/// Alamat cloud ML (`POST /predict`).
///
/// Emulator Android memakai `--dart-define=ML_URL=http://10.0.2.2:8081`;
/// perangkat fisik cukup `adb reverse tcp:8081 tcp:8081`.
const String mlBaseUrl = String.fromEnvironment(
  'ML_URL',
  defaultValue: 'http://127.0.0.1:8081',
);

/// Ringkasan alamat yang benar-benar dipakai build ini.
///
/// Dicetak sekali saat debug supaya salah-alamat (mis. lupa `--dart-define`
/// lalu menembak `127.0.0.1` dari emulator) langsung kelihatan di terminal,
/// bukan hanya jadi pesan "tidak bisa menghubungi server" di layar.
String alamatBackendRingkas() => 'API_URL=$apiBaseUrl · ML_URL=$mlBaseUrl';
