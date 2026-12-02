/// Alamat backend web (auth, riwayat, statistik).
///
/// Bukan cloud ML: prediksi tetap memakai `ML_URL` di
/// `prediction_remote_datasource.dart`. Nilai bawaan cocok untuk desktop
/// atau perangkat dengan `adb reverse tcp:8080 tcp:8080`; emulator Android
/// memakai `--dart-define=API_URL=http://10.0.2.2:8080`.
const String apiBaseUrl = String.fromEnvironment(
  'API_URL',
  defaultValue: 'http://127.0.0.1:8080',
);
