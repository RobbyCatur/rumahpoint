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
}
