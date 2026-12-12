import 'package:dio/dio.dart';

import '../../../../core/api_config.dart';
import '../../domain/repositories/session_access.dart';

/// Request terikat pemilik; 401 diulang sekali setelah satu rotasi bersama.
class AuthenticatedApi {
  AuthenticatedApi(this.sessions, {Dio? dio, this.onExpired})
      : dio = dio ?? Dio(BaseOptions(baseUrl: apiBaseUrl,
          connectTimeout: const Duration(seconds: 15),
          receiveTimeout: const Duration(seconds: 25)));
  final SessionAccess sessions;
  final Dio dio;
  final void Function(String owner)? onExpired;

  Future<Map<String, dynamic>> post(String path, Map<String, dynamic> data,
      {required String owner}) async {
    try {
      var session = await sessions.sessionForRequest();
      if (session == null || sessionOwner(session) != owner) throw const SessionExpired();
      for (var attempt = 0; attempt < 2; attempt++) {
        try {
          final response = await dio.post(path, data: data,
            options: Options(headers: {'Authorization': 'Bearer ${session!.accessToken}'}));
          final current = await sessions.sessionForRequest();
          if (current == null || sessionOwner(current) != owner) throw const SessionExpired();
          return Map<String, dynamic>.from(response.data as Map);
        } on DioException catch (e) {
          if (e.response?.statusCode != 401) rethrow;
          if (attempt == 1) {
            await sessions.invalidateSession(
              expectedAccessToken: session!.accessToken,
            );
            throw const SessionExpired();
          }
          session = await sessions.sessionForRequest(forceRefresh: true);
          if (session == null || sessionOwner(session) != owner) throw const SessionExpired();
        }
      }
      throw const SessionExpired();
    } on SessionExpired {
      onExpired?.call(owner);
      rethrow;
    }
  }
}
