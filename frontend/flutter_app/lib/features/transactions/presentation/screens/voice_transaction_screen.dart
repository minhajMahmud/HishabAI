import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/shell_header.dart';
import '../widgets/voice_activity_indicator.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../../../core/network/api_client.dart';
import '../../data/datasources/voice_transaction_data_source.dart';
import '../../data/models/voice_transaction_response.dart';
import '../../data/services/voice_recorder.dart';
import 'manual_transaction_screen.dart';
import 'voice_review_screen.dart';

/// SCR-AI-01 — FR-TRANS-01, FR-TRANS-06, FR-SYNC-05. Speech (recorded, uploaded, transcribed) or typed text is
/// turned into an editable draft by the server; nothing is saved until the user confirms on the review screen.
/// The offline demo build plays a canned sample instead of using the microphone.
class VoiceTransactionScreen extends StatefulWidget {
  const VoiceTransactionScreen({
    super.key,
    required this.operations,
    this.dataSource = const DemoVoiceTransactionDataSource(),
    this.recorder,
  });

  final MerchantOperationsController operations;
  final VoiceTransactionDataSource dataSource;

  /// Microphone; defaults to the platform recorder, created on first use.
  final VoiceRecorder? recorder;

  @override
  State<VoiceTransactionScreen> createState() => _VoiceTransactionScreenState();
}

class _VoiceTransactionScreenState extends State<VoiceTransactionScreen> {
  bool _recording = false;
  bool _processing = false;
  String? _error;
  String? _textError;
  bool _micDenied = false;
  bool _showRules = true;
  double? _level;
  int _recordSeconds = 0;
  Timer? _recordTimer;
  final _text = TextEditingController();
  VoiceRecorder? _recorder;
  StreamSubscription<double>? _levels;

  bool get _demo => widget.dataSource.isDemo;

  VoiceRecorder get _mic =>
      _recorder ??= widget.recorder ?? RecordVoiceRecorder();

  @override
  void dispose() {
    _recordTimer?.cancel();
    _text.dispose();
    _levels?.cancel();
    // Leaving mid-recording discards the audio; dispose releases the microphone.
    if (_recording) _recorder?.cancel();
    _recorder?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final unclear = _error == 'ERR-VOICE-002';
    final caption = _processing
        ? (_demo ? s.processingDots : s.transcribing)
        : _recording
        ? s.recordingInProgress
        : unclear
        ? s.speechUnclear
        : s.pressMicSpeak;
    return Scaffold(
      appBar: HxAppBar(s.voiceEntry),
      body: HxPage(
        children: [
          HxCard(
            divided: false,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            children: [
              VoiceActivityIndicator(
                activity: _processing
                    ? VoiceActivity.processing
                    : _recording
                    ? VoiceActivity.listening
                    : VoiceActivity.idle,
                level: _demo ? null : (_level ?? 0),
                semanticLabel: _recording ? s.stopRecording : _startLabel(s),
                onTap: _recording ? _stopRecording : _startRecording,
              ),
              AnimatedSwitcher(
                duration: AppMotion.medium,
                child: Column(
                  key: ValueKey(caption),
                  children: [
                    Text(
                      caption,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: AppColors.text,
                      ),
                    ),
                    if (unclear && !_recording && !_processing)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          s.speechUnclearBody,
                          textAlign: TextAlign.center,
                          style: Hx.body.copyWith(fontSize: 14),
                        ),
                      ),
                    if (_recording) ...[
                      const SizedBox(height: 4),
                      Text(
                        _formatDuration(_recordSeconds),
                        style: Hx.amount.copyWith(color: AppColors.due),
                      ),
                      const SizedBox(height: 12),
                      HxButton(
                        kind: HxButtonKind.filled,
                        icon: Icons.stop_rounded,
                        label: s.stopRecording,
                        onPressed: _stopRecording,
                      ),
                      TextButton(
                        onPressed: _cancelRecording,
                        child: Text(s.cancel),
                      ),
                    ],
                    if (!_recording && !_processing && !unclear) ...[
                      const SizedBox(height: 12),
                      HxButton(
                        kind: HxButtonKind.accent,
                        height: 54,
                        label: _startLabel(s),
                        onPressed: _startRecording,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          Hx.gap,
          if (unclear && !_recording && !_processing) ...[
            HxNotice(
              title: s.nothingSaved,
              body: s.nothingSavedBody,
              icon: Icons.priority_high,
            ),
            Hx.gap,
            HxButton(
              kind: HxButtonKind.filled,
              label: s.sayAgain,
              onPressed: _startRecording,
            ),
            Hx.gap,
            HxInfoCard(title: s.speakTipsTitle, body: s.speakTips),
            Hx.gap,
          ] else if (_error != null) ...[
            HxNotice(tone: HxTone.danger, title: s.error(_error!)),
            Hx.gap,
            HxButton(
              label: s.sayAgain,
              onPressed: () => setState(() {
                _recording = false;
                _error = null;
              }),
            ),
            Hx.gap,
          ],
          if (_micDenied) ...[
            HxNotice(
              tone: HxTone.danger,
              icon: Icons.mic_off_outlined,
              title: s.micPermissionDenied,
            ),
            Hx.gap,
          ],
          if (_demo) ...[
            HxNotice(tone: HxTone.info, title: s.demoAiNotice),
            Hx.gap,
          ],
          HxNotice(
            tone: HxTone.info,
            icon: Icons.format_quote,
            title: s.example,
            body: s.voiceExample,
          ),
          Hx.gap,
          if (!unclear) ...[_rulesCard(s), Hx.gap],
          _textCard(s),
        ],
      ),
    );
  }

  Widget _rulesCard(AppStrings s) => HxCard(
    divided: false,
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
    children: [
      InkWell(
        onTap: () => setState(() => _showRules = !_showRules),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            spacing: 10,
            children: [
              const Icon(Icons.info_outline, color: AppColors.primary),
              Expanded(
                child: Text(
                  s.voiceRules,
                  style: Hx.section.copyWith(fontSize: 17),
                ),
              ),
              Icon(
                _showRules ? Icons.expand_less : Icons.expand_more,
                color: AppColors.primary,
              ),
            ],
          ),
        ),
      ),
      if (_showRules)
        for (final (i, rule) in [
          s.voiceRule1,
          s.voiceRule2,
          s.voiceRule3,
        ].indexed)
          HxNumbered(i + 1, rule),
    ],
  );

  Widget _textCard(AppStrings s) => HxCard(
    divided: false,
    padding: const EdgeInsets.all(14),
    children: [
      Row(
        spacing: 10,
        children: [
          const Icon(Icons.edit_outlined, color: AppColors.primary),
          Expanded(
            child: Text(s.orType, style: Hx.section.copyWith(fontSize: 17)),
          ),
        ],
      ),
      const SizedBox(height: 10),
      TextField(
        controller: _text,
        enabled: !_processing,
        minLines: 3,
        maxLines: 5,
        textInputAction: TextInputAction.done,
        decoration: hxInput(hint: s.writeHere, error: _textError),
        onChanged: (_) {
          if (_textError != null) setState(() => _textError = null);
        },
        onSubmitted: (_) => _parseText(),
      ),
      const SizedBox(height: 10),
      HxChipBar(
        chips: [
          for (final sample
              in s.isBn
                  ? const [
                      'রহিমকে ২ কেজি চাল ১৫০ টাকায় বিক্রি',
                      '১ কেজি চাল কিনছে ৬০ টাকা দিয়ে',
                      'করিম ৫০০ টাকা জমা দিছে',
                      'ঢাকা ট্রেডার্সকে ১০০০ টাকা পরিশোধ করলাম',
                      '৫ কেজি চাল নষ্ট হয়েছে',
                      'বিদ্যুৎ বিল ৫০০ টাকা',
                    ]
                  : const [
                      'Sold 2 kg rice to Rahim for 150 taka',
                      'Karim 500 taka joma dise',
                      'Electricity bill 500 taka',
                    ])
            HxChip(
              label: sample,
              color: AppColors.primaryLight,
              selected: false,
              onTap: () {
                if (_processing) return;
                setState(() {
                  _text.text = sample;
                  _textError = null;
                });
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      HxButton(
        kind: HxButtonKind.filled,
        height: 54,
        onPressed: _processing ? null : _parseText,
        icon: Icons.auto_awesome,
        label: s.makeDraft,
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 6,
        children: [
          const Icon(
            Icons.verified_user_outlined,
            size: 20,
            color: AppColors.primary,
          ),
          Flexible(child: Text(s.nothingSavedUntilConfirm, style: Hx.body)),
        ],
      ),
      TextButton.icon(
        onPressed: _processing
            ? null
            : () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ManualTransactionScreen(
                    operations: widget.operations,
                    initialKind: TransactionKind.sale,
                  ),
                ),
              ),
        icon: const Icon(Icons.edit_outlined, size: 20),
        label: Text(
          s.enterManually,
          style: const TextStyle(decoration: TextDecoration.underline),
        ),
      ),
    ],
  );

  Future<void> _parseText() async {
    final text = _text.text.trim();
    if (text.isEmpty) {
      setState(
        () => _textError = AppStrings.of(context).typeTransactionRequired,
      );
      return;
    }
    await _toReview(() => widget.dataSource.parseText(text));
  }

  String _startLabel(AppStrings s) =>
      _demo ? s.startDemoRecording : s.startRecording;

  static String _formatDuration(int seconds) {
    final m = (seconds ~/ 60).toString().padLeft(2, '0');
    final s = (seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  void _startTimer() {
    _recordTimer?.cancel();
    _recordSeconds = 0;
    _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _recordSeconds++);
    });
  }

  void _stopTimer() {
    _recordTimer?.cancel();
    _recordTimer = null;
  }

  Future<void> _startRecording() async {
    setState(() {
      _error = null;
      _micDenied = false;
    });
    if (_demo) {
      _startTimer();
      setState(() => _recording = true);
      return;
    }
    try {
      if (!await _mic.hasPermission()) {
        if (mounted) setState(() => _micDenied = true);
        return;
      }
      final path = kIsWeb
          ? ''
          : '${Directory.systemTemp.path}/hishab_voice_${DateTime.now().microsecondsSinceEpoch}.m4a';
      await _mic.start(path);
      _levels = _mic.levels().listen((level) {
        if (mounted) setState(() => _level = level);
      });
      if (mounted) {
        _startTimer();
        setState(() => _recording = true);
      }
    } on Exception {
      if (mounted) setState(() => _error = 'ERR-VOICE-003');
    }
  }

  Future<void> _stopRecording() async {
    _stopTimer();
    if (_demo) {
      await _toReview(
        () => widget.dataSource.processSample(
          isBangla: AppStrings.of(context).isBn,
        ),
      );
      return;
    }
    await _levels?.cancel();
    _levels = null;
    _level = null;
    final path = await _mic.stop();
    if (path == null) {
      if (mounted) {
        setState(() {
          _recording = false;
          _error = 'ERR-VOICE-001';
        });
      }
      return;
    }
    await _toReview(() async {
      try {
        return await widget.dataSource.transcribe(path);
      } finally {
        // Audio is only needed for the upload; delete it before the draft opens (native only).
        if (!kIsWeb) {
          final file = File(path);
          if (file.existsSync()) file.deleteSync();
        }
      }
    });
  }

  Future<void> _cancelRecording() async {
    _stopTimer();
    if (!_demo) {
      await _levels?.cancel();
      _levels = null;
      await _mic.cancel();
    }
    if (mounted) {
      setState(() {
        _recording = false;
        _level = null;
        _error = null;
      });
    }
  }

  /// Runs [request], then opens the editable draft; nothing is saved here.
  Future<void> _toReview(
    Future<VoiceTransactionResponse> Function() request,
  ) async {
    setState(() {
      _recording = false;
      _processing = true;
      _error = null;
    });
    try {
      final result = await request();
      if (!mounted) return;
      if (!result.audioClear) {
        setState(() => _error = 'ERR-VOICE-002');
        return;
      }
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => VoiceReviewScreen(
            operations: widget.operations,
            response: result,
            dataSource: widget.dataSource,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.errorId);
    } on Exception {
      if (mounted) setState(() => _error = 'ERR-VOICE-003');
    } finally {
      if (mounted) {
        setState(() => _processing = false);
      }
    }
  }
}
