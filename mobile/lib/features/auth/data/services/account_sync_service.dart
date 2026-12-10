import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/api_config.dart';
import '../../../../core/account_sync.dart';
import '../../../../core/storage_keys.dart';
import '../../../prediction/data/models/prediction_model.dart';
import '../../domain/repositories/session_access.dart';

/// Antrean operasi sinkronisasi per akun: history, foto profil, draft, dan
/// preferensi wilayah. Operasi disimpan lokal supaya tetap dikirim saat
/// offline; respons server (ack + change feed) diterapkan ke cache akun.
class AccountSyncService implements AccountSyncPort {
  AccountSyncService({
    required this.accountScope,
    required this.sessions,
    Dio? dio,
  }) : _dio = dio ?? Dio();

  final String? accountScope;
  final SessionAccess sessions;
  final Dio _dio;
  Future<void>? _running;

  String? get _opsKey => accountStorageKey('rp_sync_ops', accountScope);
  String? get _cursorKey => accountStorageKey('rp_sync_cursor', accountScope);
  String? get _historyKey =>
      accountStorageKey('rp_history', accountScope);
  String? get _photoKey =>
      accountStorageKey(StorageKeys.profilePhoto, accountScope);
  String? get _draftKey => accountStorageKey('rp_draft', accountScope);
  String? get _regionKey =>
      accountStorageKey('rp_preferensi_wilayah', accountScope);

  @override
  Future<void> enqueueHistory(PredictionModel value) {
    final clientId = value.clientId;
    if (clientId == null) return Future<void>.value();
    return _enqueue(
      kind: 'history',
      key: clientId,
      value: value.toMap(),
      deleted: false,
    );
  }

  @override
  Future<void> enqueueHistoryDelete(String clientId) => _enqueue(
        kind: 'history',
        key: clientId,
        value: null,
        deleted: true,
      );

  @override
  Future<void> enqueueProfile(String key, Object? value) => _enqueue(
        kind: 'profile',
        key: key,
        value: value,
        deleted: false,
      );

  @override
  Future<void> enqueueProfileDelete(String key) => _enqueue(
        kind: 'profile',
        key: key,
        value: null,
        deleted: true,
      );

  Future<void> _enqueue({
    required String kind,
    required String key,
    required Object? value,
    required bool deleted,
  }) async {
    final opsKey = _opsKey;
    if (opsKey == null) return;
    final prefs = await SharedPreferences.getInstance();
    final operations = _readOps(prefs.getStringList(opsKey));
    operations.removeWhere((op) => op['kind'] == kind && op['key'] == key);
    operations.add({
      'id':
          'op:${DateTime.now().microsecondsSinceEpoch}:${operations.length}',
      'kind': kind,
      'key': key,
      'value': value,
      'deleted': deleted,
    });
    await prefs.setStringList(
      opsKey,
      operations.map(jsonEncode).toList(),
    );
  }

  @override
  Future<void> start() {
    final running = _running ??= _run();
    return running.whenComplete(() {
      if (identical(_running, running)) _running = null;
    });
  }

  Future<void> _run() async {
    for (var page = 0; page < 10; page++) {
      final opsKey = _opsKey;
      final cursorKey = _cursorKey;
      if (opsKey == null || cursorKey == null) return;
      final prefs = await SharedPreferences.getInstance();
      final operations = _readOps(prefs.getStringList(opsKey));
      var session = await sessions.sessionForRequest();
      if (session == null) return;
      final cursor = prefs.getInt(cursorKey) ?? 0;
      Map<String, dynamic>? response;
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final r = await _dio.post(
            '$apiBaseUrl/account/sync',
            data: {'cursor': cursor, 'limit': 100, 'operations': operations},
            options: Options(
              headers: {'Authorization': 'Bearer ${session!.accessToken}'},
            ),
          );
          response = Map<String, dynamic>.from(r.data as Map);
          break;
        } on DioException catch (e) {
          if (e.response?.statusCode != 401 || attempt == 1) return;
          final segar = await sessions.sessionForRequest(forceRefresh: true);
          if (segar == null) return;
          session = segar;
        }
      }
      if (response == null) return;
      final ack = (response['ack'] as List? ?? const [])
          .map((e) => e.toString())
          .toSet();
      if (ack.isNotEmpty) {
        await prefs.setStringList(
          opsKey,
          operations.where((op) => !ack.contains(op['id'])).map(jsonEncode).toList(),
        );
      }
      await _applyChanges(
        prefs,
        response['changes'] as List? ?? const [],
        operations,
      );
      final nextCursor = (response['cursor'] as num?)?.toInt();
      if (nextCursor != null) await prefs.setInt(cursorKey, nextCursor);
      final more = response['has_more'] == true;
      final remaining =
          _readOps(prefs.getStringList(opsKey)).isNotEmpty;
      if (!more && !remaining) return;
    }
  }

  Future<void> _applyChanges(
    SharedPreferences prefs,
    List changes,
    List<Map<String, dynamic>> localOps,
  ) async {
    final blocked =
        localOps.map((op) => '${op['kind']}:${op['key']}').toSet();
    final historyKey = _historyKey;
    final history =
        historyKey == null ? <PredictionModel>[] : _readHistory(prefs.getStringList(historyKey));
    var touched = false;
    for (final item in changes) {
      if (item is! Map) continue;
      final kind = item['kind']?.toString();
      final key = item['key']?.toString();
      if (kind == null || key == null) continue;
      if (blocked.contains('$kind:$key')) continue;
      final deleted = item['deleted'] == true;
      if (kind == 'history' && historyKey != null) {
        final existing =
            history.indexWhere((p) => p.clientId == key);
        if (deleted) {
          if (existing >= 0) history.removeAt(existing);
          touched = true;
        } else if (item['value'] is Map) {
          try {
            final incoming = PredictionModel.fromMap(
              Map<String, dynamic>.from(item['value'] as Map),
            );
            if (existing >= 0) {
              history[existing] = incoming;
            } else {
              history.add(incoming);
            }
            touched = true;
          } catch (_) {}
        }
      } else if (kind == 'profile') {
        final value = item['value'];
        if (key == 'photo' && _photoKey != null) {
          if (deleted || value == null) {
            await prefs.remove(_photoKey!);
          } else {
            await prefs.setString(_photoKey!, value.toString());
          }
        } else if (key == 'draft' && _draftKey != null) {
          if (deleted || value == null) {
            await prefs.remove(_draftKey!);
          } else {
            await prefs.setString(_draftKey!, jsonEncode(value));
          }
        } else if (key == 'region' && _regionKey != null) {
          if (deleted || value == null) {
            await prefs.remove(_regionKey!);
          } else {
            await prefs.setString(_regionKey!, jsonEncode(value));
          }
        }
      }
    }
    if (touched && historyKey != null) {
      history.sort(
        (a, b) => a.createdAt.compareTo(b.createdAt),
      );
      await prefs.setStringList(
        historyKey,
        history.map((p) => jsonEncode(p.toMap())).toList(),
      );
    }
  }

  List<Map<String, dynamic>> _readOps(List<String>? raw) =>
      (raw ?? const []).map((e) {
        try {
          return Map<String, dynamic>.from(jsonDecode(e) as Map);
        } catch (_) {
          return <String, dynamic>{};
        }
      }).where((e) => e['id'] != null).toList();

  List<PredictionModel> _readHistory(List<String>? raw) {
    final items = <PredictionModel>[];
    for (final row in raw ?? const <String>[]) {
      try {
        items.add(
          PredictionModel.fromMap(
            Map<String, dynamic>.from(jsonDecode(row) as Map),
          ),
        );
      } catch (_) {}
    }
    return items;
  }
}