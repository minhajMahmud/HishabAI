import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:record/record.dart';

/// Microphone capture for voice transactions; an interface so widget tests can use a fake.
abstract interface class VoiceRecorder {
  /// Asks the user for microphone access when needed.
  Future<bool> hasPermission();
  Future<void> start(String path);

  /// Stops and returns the audio file path, or null if nothing was recorded.
  Future<String?> stop();

  /// Stops and discards the recording.
  Future<void> cancel();

  /// Input level 0..1 while recording, for the live waveform.
  Stream<double> levels();
  Future<void> dispose();
}

class RecordVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<bool> hasPermission() => _recorder.hasPermission();

  // Mono 16 kHz AAC: the transcriber resamples to 16 kHz mono anyway; ~0.5 MB a minute vs the 15 MB server limit.
  // Web: Chromium's MediaRecorder cannot encode AAC, so use Opus/WebM (the upload is sent as voice.webm).
  @override
  Future<void> start(String path) => _recorder.start(
    RecordConfig(
      encoder: kIsWeb ? AudioEncoder.opus : AudioEncoder.aacLc,
      sampleRate: 16000,
      numChannels: 1,
      bitRate: 64000,
    ),
    path: path,
  );

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  // dBFS from about -50 (quiet room) to 0 (loudest) mapped to 0..1.
  @override
  Stream<double> levels() => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 120))
      .map((a) => ((a.current + 50) / 50).clamp(0.0, 1.0));

  @override
  Future<void> dispose() => _recorder.dispose();
}
