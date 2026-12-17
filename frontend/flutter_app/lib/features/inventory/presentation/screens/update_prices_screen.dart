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
import '../widgets/product_row.dart';

/// Figma "Update Prices – List": every active product with a "দাম বদলান" button.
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
              .where((p) => p.isActive && p.name.toLowerCase().contains(query))
              .toList();
          return HxPage(
            children: [
              HxNotice(
                tone: HxTone.info,
                icon: Icons.touch_app_outlined,
                title: s.priceChangeHint,
              ),
              Hx.gap,
              AppSearchField(
                label: s.searchProduct,
                onChanged: (value) => setState(() => _query = value),
              ),
              Hx.gap,
              Text(s.productList, style: Hx.section.copyWith(fontSize: 19)),
              Text(s.productCount(products.length), style: Hx.body),
              Hx.gap,
              for (final product in products) ...[
                _PriceCard(
                  product: product,
                  onChange: () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => UpdatePriceScreen(
                        product: product,
                        operations: widget.operations,
                      ),
                    ),
                  ),
                ),
                Hx.gap,
              ],
            ],
          );
        },
      ),
    );
  }
}

/// One product: picture, name, "দাম বদলান", then buying and selling price.
class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.product, required this.onChange});

  final Product product;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    Widget price(String label, int paisa, Color color) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Hx.body),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatMoney(paisa),
              style: Hx.amount.copyWith(fontSize: 19, color: color),
            ),
          ),
        ],
      ),
    );
    return HxCard(
      padding: const EdgeInsets.all(12),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ProductThumb(product, size: 66),
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      const HxRule(height: 40),
                      Expanded(
                        child: Text(
                          product.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Hx.section.copyWith(fontSize: 17),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 128,
                        child: HxButton(
                          height: 42,
                          icon: Icons.edit_outlined,
                          label: s.changePrice,
                          onPressed: onChange,
                        ),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 12, 0, 10),
                    child: Divider(height: 1),
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 12),
                      price(
                        s.buyShort,
                        product.purchasePricePaisa,
                        AppColors.text,
                      ),
                      const HxRule(),
                      price(
                        s.sellShort,
                        product.sellingPricePaisa,
                        AppColors.success,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Figma "Update Price – (product)": current prices, new prices, live profit preview.
class UpdatePriceScreen extends StatefulWidget {
  const UpdatePriceScreen({
    super.key,
    required this.product,
    required this.operations,
  });

  final Product product;
  final MerchantOperationsController operations;

  @override
  State<UpdatePriceScreen> createState() => _UpdatePriceScreenState();
}

class _UpdatePriceScreenState extends State<UpdatePriceScreen> {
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
    return Scaffold(
      appBar: HxAppBar(s.changePrice),
      body: Form(
        key: _formKey,
        child: HxPage(
          children: [
            HxCard(
              divided: false,
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    ProductThumb(p),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: AppColors.text,
                            ),
                          ),
                          Text(
                            s.inStockNow(
                              '${formatQuantity(p.stock)} ${p.unit}',
                            ),
                            style: Hx.body,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(s.currentPricePer(p.unit), style: Hx.subtitle),
                const SizedBox(height: 8),
                HxPair(
                  HxStatTile(
                    label: s.buyPrice,
                    value: formatMoney(p.purchasePricePaisa),
                  ),
                  HxStatTile(
                    label: s.sellPrice,
                    value: formatMoney(p.sellingPricePaisa),
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            HxSection(s.enterNewPrice),
            HxField(child: _priceField(_buy, s.newBuyPricePer(p.unit))),
            HxField(child: _priceField(_sell, s.newSellPricePer(p.unit))),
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
                      ? s.profitPreview(p.unit, formatMoney(profit))
                      : s.lossWarning,
                );
              },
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
    );
  }

  Widget _priceField(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(
          labelText: label,
          prefixText: '৳ ',
          suffixIcon: const Icon(Icons.edit_outlined, size: 18),
        ),
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        validator: (value) =>
            parseMoneyPaisa(value ?? '') == null ? label : null,
      );

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final p = widget.product;
    try {
      await widget.operations.saveProduct(
        Product(
          id: p.id,
          name: p.name,
          category: p.category,
          unit: p.unit,
          purchasePricePaisa: parseMoneyPaisa(_buy.text)!,
          sellingPricePaisa: parseMoneyPaisa(_sell.text)!,
          minimumStock: p.minimumStock,
          stock: p.stock,
          isActive: p.isActive,
          createdAt: p.createdAt,
          supplierId: p.supplierId,
          imageId: p.imageId,
          image: p.image,
        ),
      );
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(builder: (_) => const _PriceUpdatedScreen()),
      );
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

/// Figma "Update Prices – Success".
class _PriceUpdatedScreen extends StatelessWidget {
  const _PriceUpdatedScreen();

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.priceUpdatedTitle)),
      body: HxPage(
        children: [
          const SizedBox(height: 48),
          Center(
            child: Container(
              width: 88,
              height: 88,
              decoration: const BoxDecoration(
                color: Hx.successTint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 44,
                color: AppColors.success,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            s.priceUpdated,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: AppColors.text,
            ),
          ),
          const SizedBox(height: 8),
          Text(s.priceUpdatedBody, textAlign: TextAlign.center, style: Hx.body),
          const SizedBox(height: 32),
          HxButton(
            kind: HxButtonKind.filled,
            label: s.changeMorePrices,
            onPressed: () => Navigator.pop(context),
          ),
          const SizedBox(height: 12),
          HxButton(
            label: s.backToStock,
            // List screen sits under this page; pop both back to stock.
            onPressed: () => Navigator.of(context)
              ..pop()
              ..pop(),
          ),
        ],
      ),
    );
  }
}
