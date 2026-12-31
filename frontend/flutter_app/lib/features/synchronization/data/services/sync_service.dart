import 'dart:convert';

import '../../../../core/network/api_client.dart';
import '../../../../shared/services/sync_outbox.dart';

/// FR-SYNC-03/04: uploads pending local operations oldest first. The server applies each one once
/// (idempotent by operation and record IDs), so retrying after a lost response is safe.
/// When everything is uploaded it downloads the shop's records, so owner and worker devices see each
/// other's entries (AR-GAP-06).
class SyncService {
  SyncService(this._client, this._outbox);

  final ApiClient _client;
  final SyncOutbox _outbox;
  bool _running = false;

  /// Returns null when everything pending was accepted and the shop records were refreshed,
  /// otherwise an SRS error ID.
  Future<String?> syncNow(String shopId) async {
    if (_running) return null;
    _running = true;
    try {
      final upload = await _upload(shopId);
      if (upload != null && upload != 'ERR-SYNC-006') return upload;
      // An entry the server refused stays in the outbox for review; it must not stop new data coming down.
      return await _download(shopId) ?? upload;
    } finally {
      _running = false;
    }
  }

  Future<String?> _download(String shopId) async {
    final Map<String, dynamic> snapshot;
    try {
      snapshot = (await _client.get('/sync/snapshot') as Map)
          .cast<String, dynamic>();
    } on ApiException catch (error) {
      return error.errorId == 'ERR-SYNC-002' ? 'ERR-SYNC-002' : 'ERR-SYNC-003';
    }
    // False only if a new local entry arrived meanwhile; it uploads (and refreshes) next time.
    if (!await _outbox.applySnapshot(shopId, snapshot)) return 'ERR-SYNC-003';
    await _downloadPhotos(shopId);
    return null;
  }

  /// A photo that fails to load never fails the sync: it is tried again next time.
  Future<void> _downloadPhotos(String shopId) async {
    for (final id in await _outbox.productsMissingPhoto(shopId)) {
      try {
        final photo = await _client.get('/products/$id/image') as Map;
        await _outbox.savePhoto(
          shopId,
          id,
          photo['image_id'] as String,
          base64Decode(photo['image'] as String),
        );
      } on ApiException {
        continue;
      }
    }
  }

  Future<String?> _upload(String shopId) async {
    var refused = false;
    while (true) {
      final batch = await _outbox.pendingOperations(shopId, limit: 100);
      if (batch.isEmpty) return refused ? 'ERR-SYNC-006' : null;
      final List<dynamic> results;
      try {
        results =
            await _client.post('/sync/operations', {
                  'operations': [
                    for (final op in batch)
                      {
                        'op_id': op.opId,
                        'type': op.type,
                        'payload': op.payload,
                        'created_at': op.createdAt.toUtc().toIso8601String(),
                      },
                  ],
                })
                as List<dynamic>;
      } on ApiException catch (error) {
        return error.errorId == 'ERR-SYNC-002'
            ? 'ERR-SYNC-002'
            : 'ERR-SYNC-003';
      }
      final outcomes = [
        for (final raw in results.cast<Map<String, dynamic>>())
          OutboxOutcome(
            opId: raw['op_id'] as String,
            status: switch (raw['status']) {
              'SYNCED' || 'DUPLICATE' => 'SYNCED',
              _ when raw['retryable'] == true => 'PENDING',
              _ => 'FAILED',
            },
            errorId: raw['error_id'] as String?,
          ),
      ];
      await _outbox.recordOutcomes(shopId, outcomes);
      // A retryable failure would come back in the next batch; stop and try again later.
      if (outcomes.any((o) => o.status == 'PENDING')) return 'ERR-SYNC-003';
      // A refused entry is no longer PENDING, so the loop moves on to the rest.
      refused |= outcomes.any((o) => o.status == 'FAILED');
    }
  }
}
