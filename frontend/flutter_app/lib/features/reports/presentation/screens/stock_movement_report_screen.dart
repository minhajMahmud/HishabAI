import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../inventory/data/datasources/stock_data_source.dart';
import '../../../inventory/presentation/widgets/product_row.dart';

/// Stock in and out per product and movement kind for a period, added up by the server.
class StockMovementReportScreen extends StatefulWidget {
  const StockMovementReportScreen({
    super.key,
    required this.source,
    required this.from,
    required this.through,
  });

  final StockDataSource source;
  final DateTime from;
  final DateTime through;

  @override
  State<StockMovementReportScreen> createState() =>
      _StockMovementReportScreenState();
}

class _StockMovementReportScreenState extends State<StockMovementReportScreen> {
  late Future<List<StockMovementTotal>> _report = _fetch();

  Future<List<StockMovementTotal>> _fetch() =>
      widget.source.movementReport(widget.from, widget.through);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(s.stockMovementReport)),
      body: FutureBuilder<List<StockMovementTotal>>(
        future: _report,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const StateView.loading();
          }
          if (snapshot.error case final error?) {
            return StateView(
              icon: Icons.cloud_off_outlined,
              message: s.error(stockErrorId(error)),
              actionLabel: s.retry,
              onAction: () => setState(() => _report = _fetch()),
            );
          }
          final products = <String, List<StockMovementTotal>>{};
          for (final row in snapshot.data!) {
            (products[row.productName] ??= []).add(row);
          }
          if (products.isEmpty) {
            return StateView(
              icon: Icons.swap_vert,
              message: s.noStockMovements,
            );
          }
          return HxPage(
            children: [
              Text(
                '${formatDate(widget.from)} – ${formatDate(widget.through)}',
                style: Hx.body,
              ),
              for (final MapEntry(key: name, value: rows)
                  in products.entries) ...[
                HxSection(name),
                HxCard(
                  children: [
                    for (final row in rows)
                      HxRow(
                        title: s.movementKind(row.kind),
                        subtitle: s.stockState(row.state.name),
                        trailing: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            if (row.gained > 0)
                              Text(
                                '${s.quantityIn}: ${formatQuantity(row.gained)} ${row.unit}',
                                style: Hx.amount.copyWith(
                                  color: AppColors.success,
                                ),
                              ),
                            if (row.lost > 0)
                              Text(
                                '${s.quantityOut}: ${formatQuantity(row.lost)} ${row.unit}',
                                style: Hx.amount.copyWith(color: AppColors.due),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
