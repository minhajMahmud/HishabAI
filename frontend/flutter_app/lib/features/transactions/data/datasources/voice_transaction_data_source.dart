import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../../../core/network/api_client.dart';
import '../../../../shared/models/merchant_records.dart';
import '../models/voice_transaction_response.dart';

abstract interface class VoiceTransactionDataSource {
  /// True for the offline demo: it has a canned sample but cannot parse real text.
  bool get isDemo;

  Future<VoiceTransactionResponse> processSample({required bool isBangla});

  /// Parses a typed sentence into an unsaved draft (FR-TRANS-01); the user still confirms it.
  Future<VoiceTransactionResponse> parseText(String text);

  /// Transcribes a recorded audio file and parses it into an unsaved draft.
  Future<VoiceTransactionResponse> transcribe(String audioPath);
}

class DemoVoiceTransactionDataSource implements VoiceTransactionDataSource {
  const DemoVoiceTransactionDataSource();

  @override
  bool get isDemo => true;

  @override
  Future<VoiceTransactionResponse> processSample({
    required bool isBangla,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    return VoiceTransactionResponse(
      transcript: isBangla
          ? 'রহিমকে ২ কেজি চাল ১৫০ টাকা দরে দিলাম। ১০০ টাকা দিয়েছে।'
          : 'Sold 2 kg of rice to Rahim at ৳150 per kg; received ৳100.',
      audioClear: true,
      confidence: 0.92,
      kind: TransactionKind.sale,
      customerName: 'Rahim',
      productName: 'Rice',
      quantity: 2,
      unitPricePaisa: 15000,
      paidPaisa: 10000,
    );
  }

  /// No parser without the server: fail with "no connection" instead of inventing a draft.
  @override
  Future<VoiceTransactionResponse> parseText(String text) async =>
      throw const ApiException('ERR-SYNC-002', 0);

  @override
  Future<VoiceTransactionResponse> transcribe(String audioPath) async =>
      throw const ApiException('ERR-SYNC-002', 0);
}

/// Backend parser: POST /voice/parse returns a draft that is never saved by the server.
class ApiVoiceTransactionDataSource implements VoiceTransactionDataSource {
  ApiVoiceTransactionDataSource(this._client);

  final ApiClient _client;

  @override
  bool get isDemo => false;

  /// The canned sample exists only in the demo; the live screen records instead.
  @override
  Future<VoiceTransactionResponse> processSample({required bool isBangla}) =>
      throw UnsupportedError('demo only');

  @override
  Future<VoiceTransactionResponse> parseText(String text) async =>
      voiceDraftFromJson(
        ((await _client.post('/voice/parse', {'text': text})) as Map)
            .cast<String, dynamic>(),
      );

  @override
  Future<VoiceTransactionResponse> transcribe(String audioPath) async {
    if (kIsWeb) {
      final resp = await http.get(Uri.parse(audioPath));
      if (resp.statusCode >= 400) {
        throw const ApiException('ERR-VOICE-001', 400);
      }
      return voiceDraftFromJson(
        ((await _client.uploadBytes(
          '/voice/transcriptions',
          'audio',
          resp.bodyBytes,
          'voice.webm',
          'audio/webm',
        )) as Map).cast<String, dynamic>(),
      );
    }
    return voiceDraftFromJson(
      ((await _client.upload(
        '/voice/transcriptions',
        'audio',
        File(audioPath),
        'audio/mp4',
      )) as Map).cast<String, dynamic>(),
    );
  }
}

/// Maps VoiceDraftOut (backend/app/schemas/ai.py) to the review screen's model.
VoiceTransactionResponse voiceDraftFromJson(Map<String, dynamic> json) {
  final data = (json['extracted_data'] as Map).cast<String, dynamic>();
  final validation = (json['validation'] as Map).cast<String, dynamic>();
  String? name(Object? match) => (match as Map?)?['name'] as String?;
  final day = DateTime.tryParse(data['occurred_on'] as String? ?? '');
  final now = DateTime.now();
  final isToday =
      day != null &&
      day.year == now.year &&
      day.month == now.month &&
      day.day == now.day;
  return VoiceTransactionResponse(
    transcript: json['transcription'] as String,
    audioClear: true,
    confidence: (json['extraction_confidence'] as num).toDouble(),
    kind: TransactionKind.values.asNameMap()[data['kind']],
    rawKind: data['kind'] as String?,
    customerName: name(data['customer']),
    productName: name(data['product']),
    quantity: (data['quantity'] as num?)?.toDouble(),
    unitPricePaisa: data['unit_price_paisa'] as int?,
    paidPaisa: data['paid_paisa'] as int?,
    // A spoken past day keeps the current time of day; "today" means now.
    occurredAt: day == null || isToday
        ? null
        : DateTime(day.year, day.month, day.day, now.hour, now.minute),
    paymentMethod: data['payment_method'] as String?,
    customerCandidates: [
      for (final c in (data['customer_candidates'] as List? ?? const []))
        (c as Map)['name'] as String,
    ],
    spokenCustomerName: data['spoken_customer_name'] as String?,
    spokenProductName: data['spoken_product_name'] as String?,
    unit: data['unit'] as String?,
    priceFromTotal: data['price_from_total'] as bool? ?? false,
    totalFromPaid: data['total_from_paid'] as bool? ?? false,
    items: [
      for (final i in (data['items'] as List? ?? const []).cast<Map>())
        VoiceItem(
          productId: (i['product'] as Map?)?['id'] as String?,
          // A product that only shares a word with what was said ("ডাল" ~ "Mug Dal") is not this line.
          candidateIds: [
            for (final c in (i['product_candidates'] as List? ?? const []))
              if ((c as Map)['partial'] != true) c['id'] as String,
          ],
          spokenProductName: i['spoken_product_name'] as String?,
          quantity: (i['quantity'] as num).toDouble(),
          unit: i['unit'] as String?,
          unitPricePaisa: i['unit_price_paisa'] as int?,
        ),
    ],
    productCandidates: [
      for (final c in (data['product_candidates'] as List? ?? const []))
        if ((c as Map)['partial'] != true)
          (id: c['id'] as String, name: c['name'] as String),
    ],
    missingFields: (validation['missing_fields'] as List).cast<String>(),
  );
}
