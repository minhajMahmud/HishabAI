import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-SUP-02 — FR-SUP-01.
class AddSupplierScreen extends StatefulWidget {
  const AddSupplierScreen({super.key, required this.operations, this.supplier});

  final MerchantOperationsController operations;
  final Supplier? supplier;

  @override
  State<AddSupplierScreen> createState() => _AddSupplierScreenState();
}

class _AddSupplierScreenState extends State<AddSupplierScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.supplier?.name);
  late final _contact = TextEditingController(
    text: widget.supplier?.contactPerson,
  );
  late final _phone = TextEditingController(text: widget.supplier?.phone);
  late final _email = TextEditingController(text: widget.supplier?.email);
  late final _address = TextEditingController(text: widget.supplier?.address);
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _contact.dispose();
    _phone.dispose();
    _email.dispose();
    _address.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editing = widget.supplier != null;
    Widget field(
      TextEditingController controller,
      String label, {
      String? hint,
      TextInputType? keyboard,
      String? Function(String?)? validator,
      int? maxLength,
    }) => HxField(
      child: TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          counterText: maxLength == null ? null : '',
        ),
        keyboardType: keyboard,
        maxLength: maxLength,
        textInputAction: TextInputAction.next,
        validator: validator,
      ),
    );
    return Scaffold(
      appBar: AppBar(title: Text(editing ? s.editSupplier : s.addNewSupplier)),
      body: Form(
        key: _formKey,
        child: HxPage(
          children: [
            HxFormHeader(
              icon: Icons.local_shipping_outlined,
              caption: editing ? widget.supplier!.name : null,
            ),
            field(
              _name,
              '${s.supplierName} *',
              validator: (value) =>
                  (value?.trim().isNotEmpty ?? false) ? null : s.supplierName,
            ),
            field(_contact, s.contactPerson, hint: s.contactPersonHint),
            field(
              _phone,
              s.mobileNumber,
              hint: '01XXXXXXXXX',
              keyboard: TextInputType.phone,
            ),
            field(_email, 'Email', keyboard: TextInputType.emailAddress),
            field(
              _address,
              s.addressOptional,
              hint: s.addressPlaceholder,
              maxLength: 255,
            ),
            HxFormActions(
              saveLabel: editing ? s.save : s.saveSupplier,
              busy: _busy,
              onSave: _save,
              cancelLabel: s.cancelAction,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await widget.operations.saveSupplier(
        Supplier(
          id: widget.supplier?.id ?? '',
          name: _name.text.trim(),
          contactPerson: _contact.text.trim(),
          phone: _phone.text.trim(),
          email: _email.text.trim(),
          address: _address.text.trim(),
          outstandingPaisa: widget.supplier?.outstandingPaisa ?? 0,
        ),
      );
      if (!mounted) return;
      showHxToast(context, AppStrings.of(context).saved);
      Navigator.pop(context);
    } on ArgumentError catch (error) {
      _showError(error.message.toString());
    } on StateError catch (error) {
      _showError(error.message.toString());
    } on Exception catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) => showHxToast(
    context,
    message.startsWith('ERR-') ? AppStrings.of(context).error(message) : message,
    error: true,
  );
}
