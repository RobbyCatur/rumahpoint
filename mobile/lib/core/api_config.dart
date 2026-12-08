/// Alamat backend web (auth, riwayat, statistik).
///
/// Bukan cloud ML: prediksi memakai [mlBaseUrl]. Nilai bawaan kini menunjuk
/// ke server deploy `https://rumahpoint.soraven.web.id`. Untuk pengembangan
/// lokal, timpa dengan `--dart-define=API_URL=http://127.0.0.1:8080`
/// (device fisik + `adb reverse tcp:8080 tcp:8080`) atau
/// `--dart-define=API_URL=http://10.0.2.2:8080` (emulator).
const String apiBaseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'https://rumahpoint.soraven.web.id',
);

/// Alamat cloud ML (`POST /predict`).
///
/// Nilai bawaan kini menunjuk ke server deploy `https://ml.soraven.web.id`.
/// Untuk pengembangan lokal, timpa dengan
/// `--dart-define=ML_URL=http://127.0.0.1:8081` (device fisik +
/// `adb reverse tcp:8081 tcp:8081`) atau
/// `--dart-define=ML_URL=http://10.0.2.2:8081` (emulator).
const String mlBaseUrl = String.fromEnvironment(
  'ML_URL',
  defaultValue: 'https://ml.soraven.web.id',
);

/// Client ID Web OAuth Google. Di Android nilai ini dipakai sebagai
/// `serverClientId` supaya Google mengembalikan ID token yang bisa diverifikasi
/// backend. Di Flutter Web nilai ini dipakai sebagai `clientId`.
const String googleServerClientId = String.fromEnvironment(
  'GOOGLE_SERVER_CLIENT_ID',
  defaultValue: '',
);

const String googleWebClientId = String.fromEnvironment(
  'GOOGLE_WEB_CLIENT_ID',
  defaultValue: '',
);

/// Ringkasan alamat yang benar-benar dipakai build ini.
///
/// Dicetak sekali saat debug supaya salah-alamat (mis. lupa `--dart-define`
/// lalu menembak `127.0.0.1` dari emulator) langsung kelihatan di terminal,
/// bukan hanya jadi pesan "tidak bisa menghubungi server" di layar.
String alamatBackendRingkas() => 'API_URL=$apiBaseUrl · ML_URL=$mlBaseUrl';
