import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/shell_header.dart';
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
      appBar: HxAppBar(editing ? s.editCustomer : s.newCustomer),
      body: Form(
        key: _formKey,
        child: HxPage(
          spacing: 14,
          children: [
            HxCard(
              divided: false,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              children: [
                HxCardTitle(Icons.person_add_alt, s.customerDetails),
                HxLabeled(
                  s.customerName,
                  required: true,
                  child: HxField(
                    child: TextFormField(
                      controller: _name,
                      decoration: hxInput(
                        icon: Icons.person_outline,
                        hint: s.namePlaceholder,
                      ),
                      textInputAction: TextInputAction.next,
                      validator: (value) => (value?.trim().isNotEmpty ?? false)
                          ? null
                          : s.customerName,
                    ),
                  ),
                ),
                HxLabeled(
                  s.mobileNumber,
                  child: HxField(
                    child: TextFormField(
                      controller: _phone,
                      decoration: hxInput(
                        icon: Icons.call_outlined,
                        hint: '01XXXXXXXXX',
                      ),
                      keyboardType: TextInputType.phone,
                      textInputAction: TextInputAction.next,
                    ),
                  ),
                ),
                HxLabeled(
                  s.addressOptional,
                  child: HxField(
                    child: TextFormField(
                      controller: _address,
                      decoration: hxInput(
                        icon: Icons.location_on_outlined,
                        hint: s.addressPlaceholder,
                      ).copyWith(counterText: ''),
                      maxLength: 255,
                    ),
                  ),
                ),
              ],
            ),
            if (!editing)
              HxCard(
                divided: false,
                padding: const EdgeInsets.all(16),
                children: [
                  HxCardTitle(Icons.menu_book_outlined, s.accountStart),
                  HxLabeled(
                    s.openingDueLabel,
                    child: HxField(
                      child: TextFormField(
                        controller: _openingDue,
                        decoration: hxInput(hint: '0', money: true),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: (value) {
                          if ((value ?? '').trim().isEmpty) return null;
                          return parseMoneyPaisa(value!) == null
                              ? s.amount
                              : null;
                        },
                      ),
                    ),
                  ),
                  HxSurface(
                    color: AppColors.primaryLight,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        spacing: 12,
                        children: [
                          const Icon(
                            Icons.info_outline,
                            color: AppColors.primary,
                          ),
                          Expanded(
                            child: Text(
                              s.openingDueNote,
                              style: Hx.body.copyWith(
                                fontSize: 14,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            HxButton(
              kind: HxButtonKind.filled,
              height: 54,
              icon: Icons.how_to_reg_outlined,
              label: editing ? s.save : s.saveCustomer,
              busy: _busy,
              onPressed: _save,
            ),
            HxButton(
              kind: HxButtonKind.plain,
              label: s.cancelAction,
              onPressed: _busy ? null : () => Navigator.maybePop(context),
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
      final s = AppStrings.of(context);
      showHxToast(context, widget.customer == null ? s.customerAdded : s.saved);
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
