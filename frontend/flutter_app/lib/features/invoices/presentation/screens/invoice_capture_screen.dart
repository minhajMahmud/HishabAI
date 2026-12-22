import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../data/datasources/invoice_ocr_data_source.dart';
import 'invoice_verification_screen.dart';

/// SCR-AI-03 — FR-OCR-01. Captures/picks an image; OCR extraction is a clearly labelled demo pending P06.
class InvoiceCaptureScreen extends StatefulWidget {
  const InvoiceCaptureScreen({
    super.key,
    required this.operations,
    required this.onConfirmDraft,
    this.dataSource = const DemoInvoiceOcrDataSource(),
    this.pickImage,
    this.pickFile,
  });

  final MerchantOperationsController operations;
  final ConfirmInvoiceDraft onConfirmDraft;
  final InvoiceOcrDataSource dataSource;
  final Future<XFile?> Function(ImageSource source)? pickImage;

  /// PDF or image from the device's files; defaults to file_picker.
  final Future<XFile?> Function()? pickFile;

  @override
  State<InvoiceCaptureScreen> createState() => _InvoiceCaptureScreenState();
}

class _InvoiceCaptureScreenState extends State<InvoiceCaptureScreen> {
  XFile? _image;
  Uint8List? _imageBytes;
  bool _processing = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(_processing ? s.readingInvoiceTitle : s.scanInvoice),
      ),
      body: HxPage(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
              height: _processing ? 140 : 400,
              child: _image == null || _imageBytes == null
                  ? const _Viewfinder()
                  : _isPdf(_image!)
                  ? ColoredBox(
                      color: AppColors.primaryDeep,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.picture_as_pdf_outlined,
                              size: 56,
                              color: Colors.white,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _image!.name,
                              style: const TextStyle(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ColoredBox(
                      color: AppColors.primaryDeep,
                      child: Image.memory(
                        _imageBytes!,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => StateView(
                          icon: Icons.broken_image_outlined,
                          message: s.error('ERR-OCR-001'),
                        ),
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 14),
          if (_processing) ...[
            HxCard(
              divided: false,
              padding: const EdgeInsets.all(20),
              children: [
                const Center(child: HxAvatar('AI', size: 56, emoji: '🤖')),
                const SizedBox(height: 12),
                Text(
                  s.aiReadingInvoice,
                  textAlign: TextAlign.center,
                  style: Hx.section.copyWith(fontSize: 17),
                ),
                const SizedBox(height: 6),
                Text(
                  s.aiReadingWait,
                  textAlign: TextAlign.center,
                  style: Hx.body,
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: const LinearProgressIndicator(
                    minHeight: 6,
                    backgroundColor: AppColors.primaryLight,
                  ),
                ),
              ],
            ),
            Hx.gap,
            HxCard(
              divided: false,
              padding: const EdgeInsets.all(16),
              children: [
                for (final (done, label) in [
                  (true, s.stepPhotoReceived),
                  (false, s.stepReadingText),
                  (false, s.stepMatching),
                ])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Icon(
                          done
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          size: 22,
                          color: done ? AppColors.success : AppColors.outline,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            label,
                            style: Hx.title.copyWith(fontSize: 14),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ] else ...[
            Text(
              s.frameHint,
              textAlign: TextAlign.center,
              style: Hx.body.copyWith(fontSize: 14),
            ),
            if (widget.dataSource.isDemonstration) ...[
              Hx.gap,
              HxNotice(tone: HxTone.info, title: s.demoExtractionNotice),
            ],
            if (_error != null) ...[
              Hx.gap,
              HxNotice(tone: HxTone.danger, title: s.error(_error!)),
            ],
            const SizedBox(height: 16),
            if (_image != null) ...[
              HxButton(
                kind: HxButtonKind.accent,
                icon: Icons.auto_awesome_outlined,
                label: widget.dataSource.isDemonstration
                    ? s.showDemoExtraction
                    : s.readInvoice,
                onPressed: _showDemonstration,
              ),
              Hx.gap,
            ],
            HxButton(
              kind: _image == null ? HxButtonKind.filled : HxButtonKind.tinted,
              icon: Icons.photo_camera_outlined,
              label: s.takePhoto,
              onPressed: () => _pick(ImageSource.camera),
            ),
            Hx.gap,
            HxButton(
              kind: HxButtonKind.white,
              icon: Icons.photo_library_outlined,
              label: s.chooseFromGallery,
              onPressed: () => _pick(ImageSource.gallery),
            ),
            Hx.gap,
            HxButton(
              kind: HxButtonKind.white,
              icon: Icons.upload_file_outlined,
              label: s.choosePdfOrFile,
              onPressed: _pickDocument,
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final image =
          await (widget.pickImage?.call(source) ??
              ImagePicker().pickImage(source: source, imageQuality: 90));
      await _accept(image);
    } on PlatformException {
      if (mounted) setState(() => _error = 'ERR-OCR-004');
    } catch (_) {
      if (mounted) setState(() => _error = 'ERR-OCR-001');
    }
  }

  Future<void> _pickDocument() async {
    try {
      await _accept(
        await (widget.pickFile?.call() ??
            FilePicker.pickFile(
              type: FileType.custom,
              allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png', 'webp'],
            ).then((file) => file?.xFile)),
      );
    } on PlatformException {
      if (mounted) setState(() => _error = 'ERR-OCR-004');
    } catch (_) {
      if (mounted) setState(() => _error = 'ERR-OCR-001');
    }
  }

  static bool _isPdf(XFile file) =>
      file.mimeType == 'application/pdf' ||
      (file.name.isNotEmpty ? file.name : file.path).toLowerCase().endsWith(
        '.pdf',
      );

  Future<void> _accept(XFile? image) async {
    if (!mounted || image == null) return;
    final name = image.name.isNotEmpty ? image.name : image.path;
    final extension = name.split('.').last.toLowerCase();
    const allowed = {'jpg', 'jpeg', 'png', 'webp', 'pdf'};
    const allowedMime = {
      'image/jpeg',
      'image/png',
      'image/webp',
      'application/pdf',
    };
    final mimeOk =
        image.mimeType != null &&
        allowedMime.contains(image.mimeType!.toLowerCase());
    if (!allowed.contains(extension) && !mimeOk) {
      setState(() => _error = 'ERR-OCR-002');
      return;
    }
    final bytes = await image.readAsBytes();
    if (bytes.length > 10 * 1024 * 1024) {
      if (mounted) setState(() => _error = 'ERR-OCR-003');
      return;
    }
    if (!mounted) return;
    setState(() {
      _image = image;
      _imageBytes = bytes;
      _error = null;
    });
  }

  Future<void> _showDemonstration() async {
    final image = _image;
    if (image == null) {
      setState(() => _error = 'ERR-OCR-001');
      return;
    }
    setState(() {
      _processing = true;
      _error = null;
    });
    try {
      final extraction = await widget.dataSource.loadDemonstration(
        imagePath: image.path,
        imageBytes: _imageBytes,
        filename: image.name.isNotEmpty ? image.name : null,
      );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => InvoiceVerificationScreen(
            operations: widget.operations,
            extraction: extraction,
            dataSource: widget.dataSource,
            onConfirmDraft: widget.onConfirmDraft,
          ),
        ),
      );
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.errorId);
    } on Exception {
      if (mounted) setState(() => _error = 'ERR-OCR-005');
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }
}

/// Dark camera frame with white corner brackets and faint invoice lines.
class _Viewfinder extends StatelessWidget {
  const _Viewfinder();

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.primaryDeep,
    child: Stack(
      children: [
        Center(
          child: FractionallySizedBox(
            widthFactor: 0.68,
            heightFactor: 0.72,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final f in [0.75, 0.9, 0.6, 0.85, 0.5, 0.8])
                      FractionallySizedBox(
                        widthFactor: f,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        for (final (top, left) in [
          (true, true),
          (true, false),
          (false, true),
          (false, false),
        ])
          Positioned(
            top: top ? 28 : null,
            bottom: top ? null : 28,
            left: left ? 28 : null,
            right: left ? null : 28,
            child: SizedBox(
              width: 30,
              height: 30,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border(
                    top: top
                        ? const BorderSide(color: Colors.white, width: 4)
                        : BorderSide.none,
                    bottom: top
                        ? BorderSide.none
                        : const BorderSide(color: Colors.white, width: 4),
                    left: left
                        ? const BorderSide(color: Colors.white, width: 4)
                        : BorderSide.none,
                    right: left
                        ? BorderSide.none
                        : const BorderSide(color: Colors.white, width: 4),
                  ),
                ),
              ),
            ),
          ),
        const Center(
          child: Icon(
            Icons.document_scanner_outlined,
            size: 40,
            color: Colors.white54,
          ),
        ),
      ],
    ),
  );
}
