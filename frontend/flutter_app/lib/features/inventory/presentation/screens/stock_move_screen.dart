import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/services/client_id.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/product_row.dart';

/// Moves stock between sellable, damaged and on hold, or writes it off.
class StockMoveScreen extends StatefulWidget {
  const StockMoveScreen({
    super.key,
    required this.productId,
    required this.stock,
  });

  final String productId;
  final StockAccess stock;

  @override
  State<StockMoveScreen> createState() => _StockMoveScreenState();
}

class _StockMoveScreenState extends State<StockMoveScreen> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _reason = TextEditingController();
  final _note = TextEditingController();

  // One ID per form: pressing save again after a lost answer cannot move the stock twice.
  final _moveId = newClientId();
  StockLevels? _levels;
  String? _errorId;
  StockState _from = StockState.sellable;
  StockState? _to = StockState.damaged;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _errorId = null);
    try {
      // This device's own sales must reach the server first, or the quantities below are stale.
      await widget.stock.sync();
      final levels = await widget.stock.source.levels(widget.productId);
      if (!mounted) return;
      setState(() {
        _levels = levels;
        // Held stock is the reason to open this form; otherwise start from sellable.
        _setFrom(
          [
            StockState.damaged,
            StockState.quarantined,
            StockState.sellable,
          ].firstWhere(
            (state) => levels.of(state) > 0,
            orElse: () => StockState.sellable,
          ),
        );
      });
    } on Exception catch (error) {
      if (mounted) setState(() => _errorId = stockErrorId(error));
    }
  }

  void _setFrom(StockState state) {
    _from = state;
    if (_to == state) {
      _to = state == StockState.damaged
          ? StockState.sellable
          : StockState.damaged;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final levels = _levels;
    return Scaffold(
      appBar: AppBar(title: Text(s.moveStock)),
      body: _errorId != null
          ? StateView(
              icon: Icons.cloud_off_outlined,
              message: s.error(_errorId!),
              actionLabel: s.retry,
              onAction: _load,
            )
          : levels == null
          ? const StateView.loading()
          : Form(
              key: _formKey,
              child: HxPage(
                spacing: 14,
                children: [
                  HxCard(
                    children: [
                      HxRow(
                        leading: HxAvatar(
                          levels.name,
                          emoji: productEmoji(levels.name),
                        ),
                        title: levels.name,
                      ),
                      for (final state in StockState.values)
                        HxKeyValue(
                          s.stockState(state.name),
                          '${formatQuantity(levels.of(state))} ${levels.unit}',
                        ),
                    ],
                  ),
                  DropdownButtonFormField<StockState>(
                    key: ValueKey(('from', _from)),
                    initialValue: _from,
                    decoration: InputDecoration(labelText: s.moveFrom),
                    items: [
                      for (final state in StockState.values)
                        DropdownMenuItem(
                          value: state,
                          child: Text(s.stockState(state.name)),
                        ),
                    ],
                    onChanged: (value) => setState(() => _setFrom(value!)),
                  ),
                  DropdownButtonFormField<StockState?>(
                    key: ValueKey(('to', _from, _to)),
                    initialValue: _to,
                    decoration: InputDecoration(labelText: s.moveTo),
                    items: [
                      for (final state in StockState.values)
                        if (state != _from)
                          DropdownMenuItem(
                            value: state,
                            child: Text(s.stockState(state.name)),
                          ),
                      DropdownMenuItem(value: null, child: Text(s.writeOff)),
                    ],
                    onChanged: (value) => setState(() => _to = value),
                  ),
                  TextFormField(
                    controller: _quantity,
                    decoration: InputDecoration(
                      labelText: '${s.quantity} (${levels.unit})',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: (value) {
                      final quantity = parseQuantity(value ?? '');
                      if (quantity == null || quantity <= 0) {
                        return s.error('ERR-INV-013');
                      }
                      return quantity > levels.of(_from)
                          ? s.error('ERR-INV-020')
                          : null;
                    },
                  ),
                  TextFormField(
                    controller: _reason,
                    maxLength: 255,
                    decoration: InputDecoration(
                      labelText: s.reasonLabel,
                      counterText: '',
                    ),
                    validator: (value) =>
                        (value ?? '').trim().isEmpty ? s.reasonRequired : null,
                  ),
                  TextFormField(
                    controller: _note,
                    maxLength: 500,
                    decoration: InputDecoration(
                      labelText: s.noteOptional,
                      counterText: '',
                    ),
                  ),
                  HxButton(
                    kind: _to == null
                        ? HxButtonKind.danger
                        : HxButtonKind.filled,
                    label: _to == null ? s.writeOff : s.save,
                    busy: _busy,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
    );
  }

  Future<void> _save() async {
    if (_busy || !_formKey.currentState!.validate()) return;
    final s = AppStrings.of(context);
    if (_to == null &&
        !await showConfirmDialog(
          context,
          message: s.writeOffConfirm,
          confirmLabel: s.writeOff,
          danger: true,
        )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.stock.source.move(
        id: _moveId,
        productId: widget.productId,
        from: _from,
        to: _to,
        quantity: parseQuantity(_quantity.text)!,
        reason: _reason.text.trim(),
        note: _note.text.trim(),
      );
      await widget.stock.sync();
      if (!mounted) return;
      showHxToast(context, s.saved);
      Navigator.pop(context);
    } on Exception catch (error) {
      if (mounted) {
        showHxToast(context, s.error(stockErrorId(error)), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
