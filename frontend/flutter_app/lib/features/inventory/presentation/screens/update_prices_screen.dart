import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../widgets/product_group_card.dart';
import '../widgets/product_row.dart';

/// Price list grouped by base product; the pencil opens a sheet for one variant only.
/// Prices are saved through the existing product update (FR-INV-01, price history FR-INV-06).
class UpdatePricesScreen extends StatefulWidget {
  const UpdatePricesScreen({super.key, required this.operations});

  final MerchantOperationsController operations;

  @override
  State<UpdatePricesScreen> createState() => _UpdatePricesScreenState();
}

class _UpdatePricesScreenState extends State<UpdatePricesScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: HxAppBar(s.priceChangeTitle),
      body: AnimatedBuilder(
        animation: widget.operations,
        builder: (context, _) {
          final query = _query.toLowerCase();
          final products = widget.operations.products
              .where(
                (p) =>
                    p.isActive &&
                    [
                      p.name,
                      p.baseName,
                      p.variant,
                      p.brand,
                    ].any((text) => text.toLowerCase().contains(query)),
              )
              .toList();
          return HxPage(
            children: [
              AppSearchField(
                label: s.searchProductOrVariant,
                onChanged: (value) => setState(() => _query = value),
              ),
              Hx.gap,
              Text(s.productList, style: Hx.section.copyWith(fontSize: 19)),
              Text(s.allProductsAndVariants, style: Hx.body),
              Hx.gap,
              for (final (i, (name, items)) in groupProducts(
                products,
              ).indexed) ...[
                ProductGroupCard(
                  key: ValueKey('price-$name'),
                  name: name,
                  products: items,
                  showTotal: false,
                  initiallyExpanded: i == 0 || query.isNotEmpty,
                  variantBuilder: (p) =>
                      _PriceRow(product: p, onEdit: () => _edit(p)),
                ),
                Hx.gap,
              ],
            ],
          );
        },
      ),
    );
  }

  Future<void> _edit(Product product) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (_) =>
        _PriceSheet(product: product, operations: widget.operations),
  );
}

/// Variant row: picture, name, "কেনা ৳60 · বিক্রি ৳72", pencil.
class _PriceRow extends StatelessWidget {
  const _PriceRow({required this.product, required this.onEdit});

  final Product product;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return InkWell(
      onTap: onEdit,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            ProductThumb(product, size: 56),
            const HxRule(height: 44),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.variantLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Hx.section.copyWith(fontSize: 17),
                  ),
                  Text.rich(
                    TextSpan(
                      style: Hx.body.copyWith(fontSize: 14),
                      children: [
                        TextSpan(text: '${s.buyShort} '),
                        TextSpan(
                          text: formatMoney(product.purchasePricePaisa),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.text,
                          ),
                        ),
                        TextSpan(text: '  ·  ${s.sellShort} '),
                        TextSpan(
                          text: formatMoney(product.sellingPricePaisa),
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppColors.success,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: s.changePrice,
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primaryLight,
                foregroundColor: AppColors.primary,
              ),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet: current selling price, new buy and sell price, live profit, save or cancel.
class _PriceSheet extends StatefulWidget {
  const _PriceSheet({required this.product, required this.operations});

  final Product product;
  final MerchantOperationsController operations;

  @override
  State<_PriceSheet> createState() => _PriceSheetState();
}

class _PriceSheetState extends State<_PriceSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _buy = TextEditingController(
    text: moneyInput(widget.product.purchasePricePaisa),
  );
  late final _sell = TextEditingController(
    text: moneyInput(widget.product.sellingPricePaisa),
  );
  bool _busy = false;

  @override
  void dispose() {
    _buy.dispose();
    _sell.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final p = widget.product;
    final title = p.baseName.isEmpty ? p.name : '${p.baseName} › ${p.variant}';
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              Text(title, style: Hx.section.copyWith(fontSize: 22)),
              Row(
                children: [
                  ProductThumb(p, size: 96),
                  const SizedBox(width: 12),
                  Expanded(
                    child: HxStatTile(
                      label: s.currentSellPrice,
                      value: formatMoney(p.sellingPricePaisa),
                      color: AppColors.text,
                    ),
                  ),
                ],
              ),
              HxPair(
                HxLabeled(
                  s.buyPriceSlash(p.unit),
                  child: _priceField(_buy, s.buyPriceSlash(p.unit)),
                ),
                HxLabeled(
                  s.newSellPriceSlash(p.unit),
                  child: _priceField(_sell, s.newSellPriceSlash(p.unit)),
                ),
              ),
              ListenableBuilder(
                listenable: Listenable.merge([_buy, _sell]),
                builder: (context, _) {
                  final buy = parseMoneyPaisa(_buy.text);
                  final sell = parseMoneyPaisa(_sell.text);
                  if (buy == null || sell == null) return const SizedBox();
                  final profit = sell - buy;
                  return HxNotice(
                    tone: profit > 0 ? HxTone.success : HxTone.danger,
                    icon: profit > 0 ? Icons.trending_up : Icons.trending_down,
                    title: profit > 0
                        ? s.profitEach(formatMoney(profit), p.unit)
                        : s.lossWarning,
                  );
                },
              ),
              HxNotice(
                tone: HxTone.info,
                icon: Icons.info_outline,
                title: s.onlyThisChanges(p.variantLabel),
              ),
              HxFormActions(
                saveLabel: s.save,
                busy: _busy,
                onSave: _save,
                cancelLabel: s.cancelAction,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _priceField(TextEditingController controller, String label) => HxField(
    child: TextFormField(
      controller: controller,
      decoration: hxInput(hint: '0.00', money: true),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      validator: (value) => parseMoneyPaisa(value ?? '') == null ? label : null,
    ),
  );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final s = AppStrings.of(context);
    setState(() => _busy = true);
    try {
      await widget.operations.saveProduct(
        widget.product.withPrices(
          parseMoneyPaisa(_buy.text)!,
          parseMoneyPaisa(_sell.text)!,
        ),
      );
      if (!mounted) return;
      showHxToast(context, s.priceUpdated);
      Navigator.pop(context);
    } on ArgumentError catch (error) {
      _error(error.message.toString());
    } on StateError catch (error) {
      _error(error.message.toString());
    } on Exception catch (error) {
      _error(error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _error(String message) => showHxToast(context, message, error: true);
}
