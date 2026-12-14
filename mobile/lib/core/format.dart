/// Helper format angka & tanggal (tanpa dependensi intl).
library;

/// 1520000000 -> "Rp 1.520.000.000"
String formatRupiah(num value) {
  final digits = value.round().toString();
  final buffer = StringBuffer('Rp ');
  for (var i = 0; i < digits.length; i++) {
    buffer.write(digits[i]);
    final remaining = digits.length - i - 1;
    if (remaining > 0 && remaining % 3 == 0) buffer.write('.');
  }
  return buffer.toString();
}

/// 500000000 -> "Rp 500 jt", 1250000000 -> "Rp 1,25 M".
///
/// Dipakai di tempat sempit (baris ringkas riwayat) yang tidak muat untuk
/// nominal penuh. Bukan pengganti [formatRupiah] di kartu hasil.
String formatRupiahRingkas(num value) {
  final abs = value.abs();
  String satuan(double pembagi, String akhiran) {
    final n = value / pembagi;
    var teks = n.abs() >= 100
        ? n.toStringAsFixed(0)
        : n.toStringAsFixed(2);
    if (teks.contains('.')) {
      teks = teks.replaceAll(RegExp(r'0+$'), '');
      if (teks.endsWith('.')) teks = teks.substring(0, teks.length - 1);
    }
    return 'Rp ${teks.replaceAll('.', ',')} $akhiran';
  }

  if (abs >= 1e12) return satuan(1e12, 'T');
  if (abs >= 1e9) return satuan(1e9, 'M');
  if (abs >= 1e6) return satuan(1e6, 'jt');
  if (abs >= 1e3) return satuan(1e3, 'rb');
  return formatRupiah(value);
}

const _bulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

const _bulanPenuh = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

/// 2025-09-12 -> "12 Sep 2025"
String formatTanggal(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

/// 2025-09-12 -> "Sep 2025"
String formatBulanSingkat(DateTime d) => '${_bulan[d.month - 1]} ${d.year}';

/// 2025-09-12 -> "September 2025"
String formatBulanPenuh(DateTime d) => '${_bulanPenuh[d.month - 1]} ${d.year}';

/// 0.952 -> "95,2%"
String formatPersen(double value) =>
    '${(value * 100).toStringAsFixed(1).replaceAll('.', ',')}%';

/// 120.0 -> "120", 120.5 -> "120,5" (maks 2 desimal, koma gaya Indonesia).
/// Dipakai untuk luas tanah/bangunan yang kini mendukung nilai float.
String formatLuas(num value) {
  var s = value.toStringAsFixed(2);
  if (s.contains('.')) {
    s = s.replaceAll(RegExp(r'0+$'), '');
    if (s.endsWith('.')) s = s.substring(0, s.length - 1);
  }
  return s.replaceAll('.', ',');
}
