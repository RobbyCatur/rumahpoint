import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Menjalankan transformasi respons dan validasi HTTP Dio tanpa jaringan luar.
class StubHttpAdapter implements HttpClientAdapter {
  StubHttpAdapter(this.respond);

  final FutureOr<ResponseBody> Function(RequestOptions options) respond;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => respond(options);
}
