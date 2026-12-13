import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/widgets/hover_card.dart';
import '../../../../core/widgets/responsive.dart';
import '../widgets/voice_activity_indicator.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/state_view.dart';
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
    return Scaffold(
      appBar: AppBar(title: Text(s.voice)),
      body: ResponsiveContent(
        maxWidth: 640,
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.l),
          children: [
            _textCard(s),
            const SizedBox(height: AppSpacing.m),
            ...[
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.l),
                  child: Column(
                    children: [
                      VoiceActivityIndicator(
                        activity: _processing
                            ? VoiceActivity.processing
                            : _recording
                            ? VoiceActivity.listening
                            : VoiceActivity.idle,
                        level: _demo ? null : (_level ?? 0),
                        semanticLabel: _recording
                            ? s.stopRecording
                            : _startLabel(s),
                        onTap: _recording ? _stopRecording : _startRecording,
                      ),
                      const SizedBox(height: AppSpacing.m),
                      AnimatedSwitcher(
                        duration: AppMotion.medium,
                        child: Column(
                          key: ValueKey('$_processing$_recording'),
                          children: [
                            Text(
                              _processing
                                  ? (_demo ? s.processing : s.transcribing)
                                  : _recording
                                  ? s.recordingInProgress
                                  : s.voiceReady,
                              style: Theme.of(context).textTheme.titleMedium,
                              textAlign: TextAlign.center,
                            ),
                            if (_recording) ...[
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                _formatDuration(_recordSeconds),
                                style: AppTypography.money(
                                  Theme.of(context).textTheme.titleSmall,
                                )?.copyWith(color: AppColors.primary),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.l),
                      if (_processing)
                        const StateView.loading()
                      else
                        AppButton(
                          label: _recording ? s.stopRecording : _startLabel(s),
                          onPressed: _recording
                              ? _stopRecording
                              : _startRecording,
                        ),
                      if (_recording) ...[
                        const SizedBox(height: AppSpacing.s),
                        TextButton(
                          onPressed: _cancelRecording,
                          child: Text(s.cancel),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (_demo) ...[
                const SizedBox(height: AppSpacing.m),
                MaterialBanner(
                  content: Text(s.demoAiNotice),
                  leading: const Icon(Icons.info_outline),
                  actions: [const SizedBox.shrink()],
                ),
              ],
            ],
            if (_micDenied) ...[
              const SizedBox(height: AppSpacing.m),
              StateView(
                icon: Icons.mic_off_outlined,
                message: s.micPermissionDenied,
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.m),
              StateView(icon: Icons.error_outline, message: s.error(_error!)),
              TextButton(
                onPressed: () => setState(() {
                  _recording = false;
                  _error = null;
                }),
                child: Text(s.sayAgain),
              ),
            ],
            const SizedBox(height: AppSpacing.l),
            OutlinedButton.icon(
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
              icon: const Icon(Icons.edit_note),
              label: Text(s.enterManually),
            ),
            const SizedBox(height: AppSpacing.l),
            Text(
              s.isBn ? 'ভয়েস এন্ট্রি নিয়ম' : 'Voice Entry Rules',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.text,
              ),
            ),
            const SizedBox(height: AppSpacing.s),
            for (final (idx, rule) in (s.isBn
                    ? const [
                        'যদি ভয়েস অস্পষ্ট হয়, আপনাকে আবার বলতে বলা হবে',
                        'এআই যদি নিশ্চিত না হয়, লেনদেন সরাসরি সেভ হবে না',
                        'যদি পণ্য বা গ্রাহক না মেলে, সতর্কতা দেখানো হবে',
                      ]
                    : const [
                        'If speech is unclear, you will be asked to repeat',
                        'AI drafts are never saved until you confirm',
                        'Unmatched products or customers are flagged clearly',
                      ])
                .indexed)
              HoverLift(
                scale: 1.015,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.m,
                      vertical: AppSpacing.m,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${idx + 1}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.m),
                        Expanded(
                          child: Text(
                            rule,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _textCard(AppStrings s) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.auto_awesome, color: AppColors.primary),
              const SizedBox(width: AppSpacing.s),
              Expanded(
                child: Text(
                  s.typeTransaction,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.m),
          TextField(
            controller: _text,
            enabled: !_processing,
            minLines: 2,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              hintText: s.typeTransactionHint,
              errorText: _textError,
            ),
            onChanged: (_) {
              if (_textError != null) setState(() => _textError = null);
            },
            onSubmitted: (_) => _parseText(),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            s.quickTryPrompts,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final sample in s.isBn
                    ? const [
                        'রহিমকে ২ কেজি চাল ১৫০ টাকায় বিক্রি',
                        '১ কেজি চাল কিনছে ৬০ টাকা দিয়ে',
                        'করিম ৫০০ টাকা জমা দিছে',
                        'ঢাকা ট্রেডার্সকে ১০০০ টাকা পরিশোধ করলাম',
                        '৫ কেজি চাল নষ্ট হয়েছে',
                        'বিদ্যুৎ বিল ৫০০ টাকা',
                      ]
                    : const [
                        'Sold 2 kg rice to Rahim for 150 taka',
                        'Karim 500 taka joma dise',
                        'Electricity bill 500 taka',
                      ])
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.s),
                    child: ActionChip(
                      label: Text(sample),
                      onPressed: _processing
                          ? null
                          : () => setState(() {
                              _text.text = sample;
                              _textError = null;
                            }),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.m),
          FilledButton.icon(
            onPressed: _processing ? null : _parseText,
            icon: const Icon(Icons.auto_awesome_outlined),
            label: Text(s.makeDraft),
          ),
          const SizedBox(height: AppSpacing.s),
          Text(
            s.aiDraftNotice,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.textMuted),
          ),
        ],
      ),
    ),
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
