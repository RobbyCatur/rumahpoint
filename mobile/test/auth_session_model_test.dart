import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/auth/data/models/auth_session_model.dart';

void main() {
  test('fromApiJson membaca username, token, family, dan masa berlaku', () {
    final sesi = AuthSessionModel.fromApiJson({
      'user': {
        'id': 7,
        'username': 'budi.santoso',
        'email': 'budi@rumahpoint.id',
        'role': 'user',
        'is_active': true,
        'created_at': '2026-12-02 10:00:00',
      },
      'token_type': 'Bearer',
      'access_token': 'akses-abc',
      'expires_in': 900,
      'refresh_token': 'refresh-def',
      'family_id': 'keluarga-1',
    });

    expect(sesi.user.id, '7');
    expect(sesi.user.nama, 'budi.santoso');
    expect(sesi.user.email, 'budi@rumahpoint.id');
    expect(sesi.accessToken, 'akses-abc');
    expect(sesi.refreshToken, 'refresh-def');
    expect(sesi.familyId, 'keluarga-1');
    expect(sesi.accessExpiresAt.isAfter(DateTime.now().toUtc()), isTrue);
  });

  test('toStorageJson/fromStorageJson mempertahankan sesi', () {
    final asli = AuthSessionModel.fromApiJson({
      'user': {'id': 7, 'username': 'budi', 'email': 'budi@rumahpoint.id'},
      'access_token': 'akses-abc',
      'expires_in': 60,
      'refresh_token': 'refresh-def',
      'family_id': 'keluarga-1',
    });

    final salinan = AuthSessionModel.fromStorageJson(asli.toStorageJson());

    expect(salinan.user.id, '7');
    expect(salinan.user.nama, 'budi');
    expect(salinan.user.email, 'budi@rumahpoint.id');
    expect(salinan.accessToken, 'akses-abc');
    expect(salinan.refreshToken, 'refresh-def');
    expect(salinan.familyId, 'keluarga-1');
    expect(salinan.accessExpiresAt, asli.accessExpiresAt);
  });

  test('respons tanpa token ditolak, bukan disimpan sebagai sesi kosong', () {
    expect(
      () => AuthSessionModel.fromApiJson({
        'user': {'id': 7, 'username': 'budi', 'email': 'budi@rumahpoint.id'},
        'expires_in': 900,
      }),
      throwsFormatException,
    );
  });

  test(
    'withUpdatedProfile memperbarui user & accessToken tanpa mengubah refreshToken/familyId dan bertahan saat roundtrip storage',
    () {
      final awal = AuthSessionModel.fromApiJson({
        'user': {'id': 7, 'username': 'budi', 'email': 'budi@rumahpoint.id'},
        'access_token': 'akses-lama',
        'expires_in': 60,
        'refresh_token': 'refresh-tetap',
        'family_id': 'fam-tetap',
      });

      final baru = awal.withUpdatedProfile({
        'user': {'id': 7, 'username': 'Budi.Baru', 'email': 'budi@rumahpoint.id'},
        'token_type': 'Bearer',
        'access_token': 'akses-baru',
        'expires_in': 900,
      });

      expect(baru.user.id, '7');
      expect(baru.user.nama, 'Budi.Baru');
      expect(baru.user.email, 'budi@rumahpoint.id');
      expect(baru.accessToken, 'akses-baru');
      expect(baru.refreshToken, 'refresh-tetap');
      expect(baru.familyId, 'fam-tetap');
      expect(baru.accessExpiresAt.isAfter(awal.accessExpiresAt), isTrue);

      final roundtrip = AuthSessionModel.fromStorageJson(baru.toStorageJson());
      expect(roundtrip.user.nama, 'Budi.Baru');
      expect(roundtrip.accessToken, 'akses-baru');
      expect(roundtrip.refreshToken, 'refresh-tetap');
      expect(roundtrip.familyId, 'fam-tetap');
      expect(roundtrip.accessExpiresAt, baru.accessExpiresAt);
    },
  );

  test(
    'withUpdatedProfile mempertahankan accessToken lama bila kosong dan membaca access_kedaluarsa',
    () {
      final awal = AuthSessionModel.fromApiJson({
        'user': {'id': 7, 'username': 'budi', 'email': 'budi@rumahpoint.id'},
        'access_token': 'akses-lama',
        'expires_in': 60,
        'refresh_token': 'refresh-tetap',
        'family_id': 'fam-tetap',
      });

      final baru = awal.withUpdatedProfile({
        'user': {'id': 7, 'username': 'Budi', 'email': 'budi@rumahpoint.id'},
        'access_token': '',
        'access_kedaluarsa': '2030-01-01 12:30:00',
      });

      expect(baru.user.nama, 'Budi');
      expect(baru.accessToken, 'akses-lama');
      expect(baru.refreshToken, 'refresh-tetap');
      expect(baru.familyId, 'fam-tetap');
      expect(baru.accessExpiresAt, DateTime.utc(2030, 1, 1, 12, 30));
    },
  );
}
