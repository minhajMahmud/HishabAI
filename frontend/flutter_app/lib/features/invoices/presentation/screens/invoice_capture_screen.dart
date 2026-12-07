import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../data/datasources/invoice_ocr_data_source.dart';
import '../../data/models/invoice_extraction.dart';
import 'invoice_verification_screen.dart';

/// SCR-AI-03 — FR-OCR-01. Captures/picks an image; OCR extraction is a clearly labelled demo pending P06.
class InvoiceCaptureScreen extends StatefulWidget {
  const InvoiceCaptureScreen({
    super.key,
    required this.operations,
    required this.onConfirmDraft,
    this.dataSource = const DemoInvoiceOcrDataSource(),
    this.pickImage,
  });

  final MerchantOperationsController operations;
  final ValueChanged<TransactionDraft> onConfirmDraft;
  final InvoiceOcrDataSource dataSource;
  final Future<XFile?> Function(ImageSource source)? pickImage;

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
      appBar: AppBar(title: Text(s.scanInvoice)),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.l),
        children: [
          if (_image == null || _imageBytes == null)
            Card(
              child: SizedBox(
                height: 240,
                child: StateView(
                  icon: Icons.document_scanner_outlined,
                  message: s.selectedInvoice,
                ),
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Image.memory(
                _imageBytes!,
                height: 300,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => SizedBox(
                  height: 160,
                  child: StateView(
                    icon: Icons.broken_image_outlined,
                    message: s.error('ERR-OCR-001'),
                  ),
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.m),
          if (widget.dataSource.isDemonstration)
            MaterialBanner(
              content: Text(s.demoExtractionNotice),
              leading: const Icon(Icons.info_outline),
              actions: [const SizedBox.shrink()],
            ),
          if (_error != null) ...[
            const SizedBox(height: AppSpacing.s),
            Text(
              s.error(_error!),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: AppSpacing.m),
          OutlinedButton.icon(
            onPressed: _processing ? null : () => _pick(ImageSource.camera),
            icon: const Icon(Icons.camera_alt_outlined),
            label: Text(s.takePhoto),
          ),
          OutlinedButton.icon(
            onPressed: _processing ? null : () => _pick(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(s.chooseFromGallery),
          ),
          if (_image != null)
            AppButton(
              label: widget.dataSource.isDemonstration
                  ? s.showDemoExtraction
                  : s.readInvoice,
              busy: _processing,
              onPressed: _processing ? null : _showDemonstration,
            ),
        ],
      ),
    );
  }

  Future<void> _pick(ImageSource source) async {
    try {
      final image =
          await (widget.pickImage?.call(source) ??
              ImagePicker().pickImage(source: source, imageQuality: 90));
      if (!mounted || image == null) return;
      final name = image.name.isNotEmpty ? image.name : image.path;
      final extension = name.split('.').last.toLowerCase();
      const allowed = {'jpg', 'jpeg', 'png', 'webp'};
      const allowedMime = {'image/jpeg', 'image/png', 'image/webp'};
      final mimeOk = image.mimeType != null && allowedMime.contains(image.mimeType!.toLowerCase());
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
    } on PlatformException {
      if (mounted) setState(() => _error = 'ERR-OCR-004');
    } catch (_) {
      if (mounted) setState(() => _error = 'ERR-OCR-001');
    }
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
      final result = InvoiceExtraction(
        supplierName: extraction.supplierName,
        invoiceNumber: extraction.invoiceNumber,
        invoiceDate: extraction.invoiceDate,
        lines: extraction.lines,
        confidence: extraction.confidence,
        imagePath: image.path,
      );
      await Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => InvoiceVerificationScreen(
            operations: widget.operations,
            extraction: result,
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
