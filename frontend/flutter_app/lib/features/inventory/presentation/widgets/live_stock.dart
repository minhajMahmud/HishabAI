import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../transactions/presentation/providers/merchant_operations_controller.dart';
import '../../data/datasources/stock_data_source.dart';

/// Server stock figures inside a screen that also works offline. Loads once, then again whenever this
/// device's records change, so an old figure is not left on screen after a sale or adjustment.
class LiveStock<T> extends StatefulWidget {
  const LiveStock({
    super.key,
    required this.operations,
    required this.stock,
    required this.load,
    required this.builder,
  });

  final MerchantOperationsController operations;
  final StockAccess stock;
  final Future<T> Function(StockDataSource source) load;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<LiveStock<T>> createState() => _LiveStockState<T>();
}

class _LiveStockState<T> extends State<LiveStock<T>> {
  T? _data;
  String? _errorId;

  // Only the newest answer counts.
  int _request = 0;

  @override
  void initState() {
    super.initState();
    widget.operations.addListener(_onRecordsChanged);
    _start();
  }

  @override
  void didUpdateWidget(LiveStock<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.operations != widget.operations) {
      oldWidget.operations.removeListener(_onRecordsChanged);
      widget.operations.addListener(_onRecordsChanged);
    }
  }

  @override
  void dispose() {
    widget.operations.removeListener(_onRecordsChanged);
    super.dispose();
  }

  Future<void> _start() async {
    // The server cannot count entries that are still waiting on this device.
    if (widget.operations.syncQueue.isNotEmpty) await widget.stock.sync();
    if (mounted) await _load();
  }

  void _onRecordsChanged() {
    if (!widget.operations.isLoading) _load();
  }

  Future<void> _load() async {
    final request = ++_request;
    try {
      final data = await widget.load(widget.stock.source);
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _errorId = null;
      });
    } on Exception catch (error) {
      if (mounted && request == _request) {
        setState(() => _errorId = stockErrorId(error));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    if (_errorId case final errorId?) {
      return HxCard(
        children: [
          HxRow(
            leading: const Icon(Icons.cloud_off_outlined),
            title: s.error(errorId),
            trailing: TextButton(onPressed: _start, child: Text(s.retry)),
          ),
        ],
      );
    }
    final data = _data;
    if (data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: LinearProgressIndicator(),
      );
    }
    return widget.builder(context, data);
  }
}
