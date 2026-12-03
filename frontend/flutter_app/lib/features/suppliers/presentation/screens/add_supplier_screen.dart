import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/app_button.dart';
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
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.supplier == null ? s.addSupplier : s.editSupplier),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _name,
              decoration: InputDecoration(labelText: s.supplierName),
              validator: (value) =>
                  (value?.trim().isNotEmpty ?? false) ? null : s.supplierName,
            ),
            TextFormField(
              controller: _contact,
              decoration: InputDecoration(labelText: s.contactPerson),
            ),
            TextFormField(
              controller: _phone,
              decoration: InputDecoration(labelText: s.phoneOptional),
              keyboardType: TextInputType.phone,
            ),
            TextFormField(
              controller: _email,
              decoration: const InputDecoration(labelText: 'Email'),
              keyboardType: TextInputType.emailAddress,
            ),
            TextFormField(
              controller: _address,
              decoration: InputDecoration(labelText: s.address),
              maxLength: 255,
            ),
            AppButton(label: s.save, busy: _busy, onPressed: _save),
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
      if (mounted) Navigator.pop(context);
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

  void _showError(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
}
