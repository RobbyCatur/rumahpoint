import 'dart:async';

/// Serializes local account writes, including sync acknowledgements. Network
/// requests run outside this lock so an offline server cannot block local edits.
abstract final class AccountStorageLock {
  static final _tails = <String, Future<void>>{};
  static final _zoneKey = Object();

  static Future<T> run<T>(String? scope, Future<T> Function() action) async {
    if (scope == null || Zone.current[_zoneKey] == scope) return action();
    final previous = _tails[scope] ?? Future<void>.value();
    final done = Completer<void>();
    _tails[scope] = done.future;
    await previous;
    try {
      return await runZoned(action, zoneValues: {_zoneKey: scope});
    } finally {
      done.complete();
      if (identical(_tails[scope], done.future)) _tails.remove(scope);
    }
  }
}
