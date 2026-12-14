import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';

/// SCR-CUST-02 — FR-CUST-01..02. Opening due is a first ledger entry, never a stored balance.
class AddCustomerScreen extends StatefulWidget {
  const AddCustomerScreen({super.key, required this.operations, this.customer});

  final MerchantOperationsController operations;
  final Customer? customer;

  @override
  State<AddCustomerScreen> createState() => _AddCustomerScreenState();
}

class _AddCustomerScreenState extends State<AddCustomerScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.customer?.name);
  late final _phone = TextEditingController(text: widget.customer?.phone);
  late final _address = TextEditingController(text: widget.customer?.address);
  final _openingDue = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _address.dispose();
    _openingDue.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final editing = widget.customer != null;
    return Scaffold(
      appBar: AppBar(title: Text(editing ? s.editCustomer : s.addNewCustomer)),
      body: Form(
        key: _formKey,
        child: HxPage(
          children: [
            HxFormHeader(
              icon: Icons.person_outline,
              caption: editing ? widget.customer!.name : null,
            ),
            HxField(
              child: TextFormField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: '${s.customerName} *',
                  hintText: s.namePlaceholder,
                ),
                textInputAction: TextInputAction.next,
                validator: (value) =>
                    (value?.trim().isNotEmpty ?? false) ? null : s.customerName,
              ),
            ),
            HxField(
              child: TextFormField(
                controller: _phone,
                decoration: InputDecoration(
                  labelText: s.mobileNumber,
                  hintText: '01XXXXXXXXX',
                ),
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
              ),
            ),
            HxField(
              child: TextFormField(
                controller: _address,
                decoration: InputDecoration(
                  labelText: s.addressOptional,
                  hintText: s.addressPlaceholder,
                  counterText: '',
                ),
                maxLength: 255,
              ),
            ),
            if (!editing) ...[
              HxSection(s.accountStart),
              HxField(
                child: TextFormField(
                  controller: _openingDue,
                  decoration: InputDecoration(
                    labelText: s.openingDueLabel,
                    prefixText: '৳ ',
                    hintText: '0',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  validator: (value) {
                    if ((value ?? '').trim().isEmpty) return null;
                    return parseMoneyPaisa(value!) == null ? s.amount : null;
                  },
                ),
              ),
              HxNotice(tone: HxTone.info, title: s.openingDueNote),
            ],
            HxFormActions(
              saveLabel: editing ? s.save : s.saveCustomer,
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
      await widget.operations.saveCustomer(
        Customer(
          id: widget.customer?.id ?? '',
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          address: _address.text.trim(),
          duePaisa: widget.customer?.duePaisa ?? 0,
          isActive: widget.customer?.isActive ?? true,
        ),
        openingDuePaisa: parseMoneyPaisa(_openingDue.text) ?? 0,
      );
      if (!mounted) return;
      showHxToast(context, AppStrings.of(context).saved);
      Navigator.pop(context);
    } on ArgumentError catch (error) {
      _showError(error.message.toString());
    } on StateError catch (error) {
      _showError(error.message);
    } on Exception catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(String message) {
    showHxToast(context, message, error: true);
  }
}
