import '../features/prediction/data/models/prediction_model.dart';

abstract interface class AccountSyncPort {
  Future<void> enqueueHistory(PredictionModel value);
  Future<void> enqueueHistoryDelete(String clientId);
  Future<void> enqueueProfile(String key, Object? value);
  Future<void> enqueueProfileDelete(String key);
  Future<void> start();
}

/// Implemented by the auth repository so sync never reads tokens directly.
abstract interface class AccountSyncSession {
  Future<AccountSyncToken?> token({bool forceRefresh = false});
  Future<void> invalidate();
}

class AccountSyncToken {
  const AccountSyncToken({required this.owner, required this.accessToken});
  final String owner;
  final String accessToken;
}
