/// Bagian layar yang ditunjuk panduan pengguna baru.
///
/// Panduan tidak berupa kartu di tengah layar: tiap langkah menunjuk satu
/// widget nyata (lihat `TutorialAnchors`) supaya kartu bisa muncul di dekat
/// fitur yang sedang dijelaskan. Enum ini murni Dart agar lapisan data tetap
/// bebas dari Flutter.
enum TutorialTarget {
  // Beranda — kartu fitur, bukan isi form (form ada di halaman terpisah).
  kartuBudget,
  kartuPrediksi,
  riwayatTerbaru,

  // Riwayat
  riwayatCari,
  riwayatFilter,
  riwayatKartu,

  // Profil
  profilInfoPribadi,
  profilPengaturan,
  profilBantuan,
}
