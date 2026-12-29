import 'dart:typed_data';

/// Local queue of offline operations waiting for upload (FR-SYNC-02..04).
/// Each operation carries the exact payload the server's /sync/operations endpoint replays.
class OutboxOperation {
  const OutboxOperation({
    required this.opId,
    required this.type,
    required this.payload,
    required this.createdAt,
  });

  final String opId;
  final String type;
  final Map<String, Object?> payload;
  final DateTime createdAt;
}

/// Server verdict for one operation: SYNCED (also for duplicates), PENDING (retry later) or FAILED.
class OutboxOutcome {
  const OutboxOutcome({required this.opId, required this.status, this.errorId});

  final String opId;
  final String status;
  final String? errorId;
}

abstract interface class SyncOutbox {
  Future<List<OutboxOperation>> pendingOperations(String shopId, {int limit});
  Future<void> recordOutcomes(String shopId, List<OutboxOutcome> outcomes);

  /// Replaces the cached shop records with the server's [snapshot] (`GET /sync/snapshot`).
  /// Returns false and changes nothing while any local operation is not yet accepted by the server,
  /// so unsent work is never overwritten.
  Future<bool> applySnapshot(String shopId, Map<String, dynamic> snapshot);

  /// Products whose current photo is on the server but not on this device yet.
  Future<List<String>> productsMissingPhoto(String shopId);
  Future<void> savePhoto(
    String shopId,
    String productId,
    String imageId,
    Uint8List image,
  );
}
