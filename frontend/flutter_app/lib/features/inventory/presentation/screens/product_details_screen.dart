import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../core/widgets/money_text.dart';
import '../widgets/product_row.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/models/merchant_records.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import 'add_product_screen.dart';
import 'stock_adjustment_screen.dart';
import '../../../shop_profile/domain/entities/shop_member.dart';

/// SCR-INV-04 — FR-INV-02, FR-INV-05..06.
class ProductDetailsScreen extends StatelessWidget {
  const ProductDetailsScreen({
    super.key,
    required this.product,
    required this.operations,
  });

  final Product product;
  final MerchantOperationsController operations;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AnimatedBuilder(
      animation: operations,
      builder: (context, _) {
        final matches = operations.products.where(
          (item) => item.id == product.id,
        );
        final current = matches.isEmpty ? product : matches.first;
        final canEdit = operations.can(ShopPermission.inventory);
        void open(Widget screen) => Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => screen),
        );
        final low = current.stock <= current.minimumStock;
        return Scaffold(
          appBar: HxAppBar(s.productDetails),
          body: HxPage(
            spacing: 12,
            children: [
              HxCard(
                divided: false,
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      ProductThumb(current),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(current.name, style: Hx.title),
                            Text(
                              '${s.currentStock}: ${stockText(s, current, current.stock)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: low
                                    ? AppColors.due
                                    : AppColors.textMuted,
                              ),
                            ),
                            // One stock, split: sealed packs are part of it, not extra.
                            if (sealedText(s, current) case final split?)
                              Text(
                                split,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppColors.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              HxCard(
                children: [
                  HxKeyValue(
                    s.purchasePrice,
                    formatMoney(current.purchasePricePaisa),
                  ),
                  HxKeyValue(
                    s.sellingPrice,
                    formatMoney(current.sellingPricePaisa),
                  ),
                  HxKeyValue(
                    '${s.profitLoss} / ${current.unit}',
                    formatMoney(
                      current.sellingPricePaisa - current.purchasePricePaisa,
                    ),
                    valueColor:
                        current.sellingPricePaisa >= current.purchasePricePaisa
                        ? AppColors.success
                        : AppColors.due,
                  ),
                  if (current.hasPack && current.packSellingPricePaisa > 0)
                    HxKeyValue(
                      s.packSellingPrice(current.packUnit),
                      formatMoney(current.packSellingPricePaisa),
                    ),
                  HxKeyValue(
                    s.stockValueAtCost,
                    formatMoney(
                      (current.stock * current.purchasePricePaisa).round(),
                    ),
                  ),
                ],
              ),
              if (stockEquivalents(s, current, current.stock)
                  case final same when same.isNotEmpty)
                HxCard(
                  children: [
                    HxKeyValue(
                      s.sameStockAs,
                      '${formatQuantity(_round(current.stock))} ${current.unit}',
                    ),
                    for (final text in same) HxKeyValue('=', text),
                  ],
                ),
              if (current.unitConfig.units.isNotEmpty)
                HxCard(
                  children: [
                    for (final u in current.unitConfig.units)
                      HxKeyValue(
                        '1 ${u.label(s.isBn)} = ${formatQuantity(u.factor)} ${current.unit}'
                        '${u.active ? '' : ' · ${s.unitOff}'}',
                        u.pricePaisa > 0
                            ? formatMoney(u.pricePaisa)
                            : '${formatMoney((u.factor * current.sellingPricePaisa).round())} (${s.calculated})',
                      ),
                  ],
                ),
              if (_soldByUnit(s, current) case final sold when sold.isNotEmpty)
                HxCard(
                  children: [
                    HxKeyValue(s.soldByUnit, ''),
                    for (final MapEntry(:key, :value) in sold.entries)
                      HxKeyValue(
                        '${formatQuantity(_round(value.$1))} $key',
                        formatMoney(value.$2),
                      ),
                  ],
                ),
              if (canEdit && _packs(s, current, false).isNotEmpty)
                HxButton(
                  icon: Icons.unarchive_outlined,
                  label: s.openPack,
                  onPressed: () => _openPack(context, s, current),
                ),
              if (canEdit && _packs(s, current, true).isNotEmpty)
                HxButton(
                  icon: Icons.archive_outlined,
                  label: s.repack(s.packWord),
                  onPressed: () =>
                      _openPack(context, s, current, repack: true),
                ),
              if (!current.isActive)
                HxNotice(
                  tone: HxTone.warning,
                  icon: Icons.block,
                  title: s.productOff,
                  body: s.productOffForSale,
                ),
              HxButton(
                kind: HxButtonKind.filled,
                icon: Icons.add_box_outlined,
                label: s.addStock,
                onPressed: !canEdit
                    ? null
                    : () => open(
                        StockAdjustmentScreen(
                          product: current,
                          operations: operations,
                          restock: true,
                        ),
                      ),
              ),
              HxPair(
                HxButton(
                  icon: Icons.inventory_outlined,
                  label: s.adjustStock,
                  onPressed: !canEdit
                      ? null
                      : () => open(
                          StockAdjustmentScreen(
                            product: current,
                            operations: operations,
                          ),
                        ),
                ),
                HxButton(
                  icon: Icons.edit_outlined,
                  label: s.saveChanges,
                  onPressed: !canEdit
                      ? null
                      : () => open(
                          AddProductScreen(
                            product: current,
                            operations: operations,
                          ),
                        ),
                ),
              ),
              HxButton(
                icon: current.isActive
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
                label: current.isActive ? s.turnOffProduct : s.turnOnProduct,
                onPressed: !canEdit
                    ? null
                    : () => _setActive(context, s, current),
              ),
              HxSection(s.adjustStock),
              FutureBuilder<List<InventoryMovement>>(
                future: operations.inventoryMovements(current.id),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return StateView(
                      icon: Icons.error_outline,
                      message: snapshot.error.toString(),
                    );
                  }
                  if (!snapshot.hasData) return const StateView.loading();
                  if (snapshot.data!.isEmpty) {
                    return StateView(
                      icon: Icons.inventory_2_outlined,
                      message: s.noTransactions,
                    );
                  }
                  return HxCard(
                    children: [
                      for (final movement in snapshot.data!)
                        HxRow(
                          title: switch (movement.reason) {
                            'Pack opened' => s.openPack,
                            'Repacked' => s.repack(s.packWord),
                            _ => movement.reason,
                          },
                          subtitle: [
                            formatDateTime(movement.occurredAt),
                            if (movement.enteredQuantity != null)
                              s.typedAs(
                                formatQuantity(movement.enteredQuantity!),
                                movement.enteredUnit,
                              ),
                            if (movement.packChange != 0)
                              s.packsChanged(
                                '${movement.packChange > 0 ? '+' : ''}${formatQuantity(movement.packChange)}',
                                current.packUnit,
                              ),
                            for (final e in movement.unitPacks.entries)
                              s.packsChanged(
                                '${e.value > 0 ? '+' : ''}${formatQuantity(e.value)}',
                                current.unitConfig.unit(e.key)?.label(s.isBn) ??
                                    e.key,
                              ),
                            if (movement.stockAfter != null)
                              s.stockBeforeAfter(
                                formatQuantity(_round(movement.stockBefore!)),
                                formatQuantity(_round(movement.stockAfter!)),
                              ),
                            if (movement.note.isNotEmpty) movement.note,
                          ].join(' · '),
                          trailingText:
                              '${movement.quantityChange > 0 ? '+' : ''}${formatQuantity(_round(movement.quantityChange))} ${current.unit}',
                          trailingColor: movement.quantityChange < 0
                              ? AppColors.due
                              : AppColors.success,
                        ),
                    ],
                  );
                },
              ),
              HxSection(s.priceHistory),
              FutureBuilder<List<ProductPriceChange>>(
                future: operations.priceHistory(current.id),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return StateView(
                      icon: Icons.error_outline,
                      message: snapshot.error.toString(),
                    );
                  }
                  if (!snapshot.hasData) return const StateView.loading();
                  return HxCard(
                    children: [
                      for (final change in snapshot.data!)
                        HxRow(
                          title: formatDateTime(change.effectiveAt),
                          subtitle: '${s.purchasePrice} · ${s.sellingPrice}',
                          trailingText:
                              '${formatMoney(change.purchasePricePaisa)} · ${formatMoney(change.sellingPricePaisa)}',
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  static double _round(double value) => (value * 1000).roundToDouble() / 1000;

  /// Sales of this product by the unit they were typed in: {"হালি": (12, ৳696)}. Cancelled left out.
  Map<String, (double, int)> _soldByUnit(AppStrings s, Product p) {
    final sold = <String, (double, int)>{};
    for (final t in operations.transactions) {
      if (t.kind != TransactionKind.sale || t.isCancelled) continue;
      for (final i in t.items.where((i) => i.productId == p.id)) {
        final typed = i.enteredQuantity != null && i.enteredUnit.isNotEmpty;
        final unit = typed ? i.enteredUnit : p.unit;
        final was = sold[unit] ?? (0.0, 0);
        sold[unit] = (
          was.$1 + (typed ? i.enteredQuantity! : i.quantity),
          was.$2 + i.totalPaisa,
        );
      }
    }
    return sold;
  }

  /// Pack sizes that can be opened (closed ones on hand) or, with [repack], filled from loose stock:
  /// (name for the server, label, size, closed on hand, most possible).
  List<(String, String, double, double, int)> _packs(
    AppStrings s,
    Product p,
    bool repack,
  ) {
    final result = <(String, String, double, double, int)>[];
    for (final e in p.packSizes.entries) {
      final own = e.key == p.packUnit;
      final closed = own ? p.sealedPacks : p.sealedUnits[e.key] ?? 0.0;
      final label = own
          ? p.packUnit
          : p.unitConfig.unit(e.key)?.label(s.isBn) ?? e.key;
      final max = repack
          ? (p.looseStock / e.value + 1e-9).floor()
          : closed.floor();
      if (max > 0) result.add((own ? '' : e.key, label, e.value, closed, max));
    }
    return result;
  }

  /// Opens whole packs into loose stock, or with [repack] puts loose stock back into whole packs,
  /// after a confirmation; total stock stays the same either way. Several sizes: pick one first.
  Future<void> _setActive(
    BuildContext context,
    AppStrings s,
    Product product,
  ) async {
    final turningOff = product.isActive;
    if (turningOff &&
        !await showConfirmDialog(
          context,
          title: s.turnOffProduct,
          message: s.turnOffBody,
          confirmLabel: s.turnOffProduct,
        )) {
      return;
    }
    try {
      await operations.saveProduct(product.withActive(!turningOff));
      if (context.mounted) {
        showHxToast(context, turningOff ? s.productOff : s.turnOnProduct);
      }
    } on Exception catch (error) {
      if (context.mounted) showHxToast(context, error.toString(), error: true);
    } on Error catch (error) {
      if (context.mounted) showHxToast(context, error.toString(), error: true);
    }
  }

  Future<void> _openPack(
    BuildContext context,
    AppStrings s,
    Product p, {
    bool repack = false,
  }) async {
    final packs = _packs(s, p, repack);
    final sign = repack ? -1 : 1;
    var count = 1;
    var pick = 0;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final (_, label, size, closed, max) = packs[pick];
          return AlertDialog(
          title: Text(repack ? s.repack(label) : s.openPack),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (packs.length > 1)
                Wrap(
                  spacing: 8,
                  children: [
                    for (final (i, pack) in packs.indexed)
                      ChoiceChip(
                        label: Text(pack.$2),
                        selected: i == pick,
                        onSelected: (_) => setState(() {
                          pick = i;
                          count = 1;
                        }),
                      ),
                  ],
                ),
              Text(s.openPackHelp(label, formatQuantity(size), p.unit)),
              Text(s.howManyPacks(label, formatQuantity(max.toDouble()))),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: '-1',
                    onPressed: count > 1 ? () => setState(() => count--) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('$count $label', style: Hx.section),
                  IconButton(
                    tooltip: '+1',
                    onPressed: count < max
                        ? () => setState(() => count++)
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
              Text(
                s.sealedLoose(
                  formatQuantity(closed - sign * count),
                  label,
                  formatQuantity(_round(p.looseStock + sign * count * size)),
                  p.unit,
                ),
                style: const TextStyle(color: AppColors.primary),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(s.confirmAction),
            ),
          ],
        );
        },
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await operations.openPack(p.id, sign * count, unit: packs[pick].$1);
      if (context.mounted) showHxToast(context, s.saved);
    } catch (error) {
      if (context.mounted) showHxToast(context, s.localMessage('$error'), error: true);
    }
  }
}
