/// Bagian layar yang ditunjuk panduan pengguna baru.
///
/// Panduan tidak lagi berupa kartu di tengah layar: tiap langkah menunjuk satu
/// widget nyata (lihat `TutorialAnchors`) supaya popup bisa muncul di dekat
/// fitur yang sedang dijelaskan. Enum ini murni Dart agar lapisan data tetap
/// bebas dari Flutter.
enum TutorialTarget {
  // Beranda
  formWilayah,
  luasTanah,
  tombolHitung,

  // Riwayat
  riwayatCari,
  riwayatFilter,
  riwayatKartu,

  // Profil
  profilInfoPribadi,
  profilPanduan,
  profilBantuan,
}
