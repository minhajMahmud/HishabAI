import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/money_parser.dart';
import '../../../../core/widgets/confirm_dialog.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/search_field.dart';
import '../../../../core/widgets/state_view.dart';
import '../../../../shared/services/client_id.dart';
import '../../data/datasources/stock_data_source.dart';
import '../widgets/product_row.dart';

/// Past and open stock counts. The shop has one open count at a time.
class StockCountListScreen extends StatefulWidget {
  const StockCountListScreen({super.key, required this.stock});

  final StockAccess stock;

  @override
  State<StockCountListScreen> createState() => _StockCountListScreenState();
}

class _StockCountListScreenState extends State<StockCountListScreen> {
  List<StockCount>? _counts;
  String? _errorId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _errorId = null);
    try {
      final counts = await widget.stock.source.counts();
      if (mounted) setState(() => _counts = counts);
    } on Exception catch (error) {
      if (mounted) setState(() => _errorId = stockErrorId(error));
    }
  }

  Future<void> _open(String id) async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StockCountScreen(countId: id, stock: widget.stock),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    try {
      await widget.stock.sync();
      final count = await widget.stock.source.startCount(newClientId());
      if (mounted) await _open(count.id);
    } on Exception catch (error) {
      if (mounted) {
        showHxToast(
          context,
          AppStrings.of(context).error(stockErrorId(error)),
          error: true,
        );
        // Someone else may have opened a count, or the answer was lost: show what the server has.
        await _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final counts = _counts;
    return Scaffold(
      appBar: AppBar(title: Text(s.stockCount)),
      body: _errorId != null
          ? StateView(
              icon: Icons.cloud_off_outlined,
              message: s.error(_errorId!),
              actionLabel: s.retry,
              onAction: _load,
            )
          : counts == null
          ? const StateView.loading()
          : HxPage(
              spacing: 12,
              children: [
                HxNotice(
                  tone: HxTone.info,
                  title: s.stockCountHelpTitle,
                  body: s.stockCountHelp,
                ),
                if (!counts.any(
                  (c) =>
                      c.status == StockCountStatus.counting ||
                      c.status == StockCountStatus.submitted,
                ))
                  HxButton(
                    kind: HxButtonKind.filled,
                    icon: Icons.fact_check_outlined,
                    label: s.startStockCount,
                    busy: _busy,
                    onPressed: _start,
                  ),
                if (counts.isNotEmpty)
                  HxCard(
                    children: [
                      for (final c in counts)
                        HxRow(
                          title: s.countStatus(c.status.name),
                          subtitle:
                              '${formatDateTime(c.createdAt)} · ${c.createdBy}\n'
                              '${s.countProgress(c.counted, c.products)} · ${s.countDifferences(c.differences)}',
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => _open(c.id),
                        ),
                    ],
                  ),
              ],
            ),
    );
  }
}

/// One count: staff enter what is on the shelf; the owner approves before stock changes.
class StockCountScreen extends StatefulWidget {
  const StockCountScreen({
    super.key,
    required this.countId,
    required this.stock,
  });

  final String countId;
  final StockAccess stock;

  @override
  State<StockCountScreen> createState() => _StockCountScreenState();
}

class _StockCountScreenState extends State<StockCountScreen> {
  StockCount? _count;
  String? _errorId;
  String? _syncErrorId;
  String _query = '';
  bool _busy = false;

  /// Text typed since the last save, by product. Only these are sent: the server compares each saved line with
  /// the stock at that moment, so re-sending an old count after a sale would invent a difference.
  final _edits = <String, String>{};

  StockDataSource get _source => widget.stock.source;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _errorId = null);
    try {
      final count = await _source.count(widget.countId);
      if (mounted) setState(() => _count = count);
    } on Exception catch (error) {
      if (mounted) setState(() => _errorId = stockErrorId(error));
    }
  }

  Future<bool> _run(Future<StockCount> Function() action) async {
    if (_busy) return false;
    setState(() => _busy = true);
    try {
      final count = await action();
      if (mounted) setState(() => _count = count);
      return true;
    } on Exception catch (error) {
      if (mounted) {
        showHxToast(
          context,
          AppStrings.of(context).error(stockErrorId(error)),
          error: true,
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _save() async {
    final sent = {
      for (final MapEntry(:key, :value) in _edits.entries)
        if (value.trim().isNotEmpty) key: value,
    };
    if (sent.isEmpty) return true;
    final quantities = <String, double>{};
    for (final MapEntry(:key, :value) in sent.entries) {
      final quantity = parseQuantity(value);
      if (quantity == null) {
        showHxToast(
          context,
          AppStrings.of(context).error('ERR-INV-013'),
          error: true,
        );
        return false;
      }
      quantities[key] = quantity;
    }
    return _run(() async {
      // Sales still waiting on this device must count as sold before shelf and system are compared.
      final syncError = await widget.stock.sync();
      if (mounted) setState(() => _syncErrorId = syncError);
      final count = await _source.saveCounted(widget.countId, quantities);
      _edits.removeWhere((key, value) => sent[key] == value);
      return count;
    });
  }

  Future<void> _submit() async {
    if (!await _save() || !mounted) return;
    final s = AppStrings.of(context);
    if (!await showConfirmDialog(
      context,
      title: s.submitCount,
      message: s.submitCountConfirm(_count!.counted, _count!.products),
      confirmLabel: s.submitCount,
    )) {
      return;
    }
    await _run(() => _source.submitCount(widget.countId));
  }

  Future<void> _approve() async {
    final s = AppStrings.of(context);
    if (!await showConfirmDialog(
      context,
      title: s.approveCount,
      message: s.approveCountConfirm(_count!.differences),
      confirmLabel: s.approveCount,
    )) {
      return;
    }
    if (await _run(() => _source.approveCount(widget.countId))) {
      await widget.stock.sync();
    }
  }

  Future<void> _reject() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectDialog(),
    );
    if (reason == null) return;
    await _run(() => _source.rejectCount(widget.countId, reason));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final count = _count;
    if (_errorId != null || count == null) {
      return Scaffold(
        appBar: AppBar(title: Text(s.stockCount)),
        body: _errorId == null
            ? const StateView.loading()
            : StateView(
                icon: Icons.cloud_off_outlined,
                message: s.error(_errorId!),
                actionLabel: s.retry,
                onAction: _load,
              ),
      );
    }
    final counting = count.status == StockCountStatus.counting;
    final submitted = count.status == StockCountStatus.submitted;
    final query = _query.toLowerCase();
    final lines = count.lines
        .where((line) => line.productName.toLowerCase().contains(query))
        .toList();
    final actions = [
      if (counting)
        HxPair(
          HxButton(label: s.save, busy: _busy, onPressed: _save),
          HxButton(
            kind: HxButtonKind.filled,
            label: s.submitCount,
            busy: _busy,
            onPressed: _submit,
          ),
        ),
      if (submitted && widget.stock.isOwner)
        HxPair(
          HxButton(
            kind: HxButtonKind.danger,
            label: s.rejectCount,
            busy: _busy,
            onPressed: _reject,
          ),
          HxButton(
            kind: HxButtonKind.filled,
            label: s.approveCount,
            busy: _busy,
            onPressed: _approve,
          ),
        ),
      if (counting && widget.stock.isOwner)
        TextButton(
          onPressed: _busy ? null : _reject,
          child: Text(s.discardCount),
        ),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.stockCount)),
      body: ListView(
        padding: Hx.page,
        children: [
          HxInfoCard(
            title: s.countStatus(count.status.name),
            body: [
              '${s.countProgress(count.counted, count.products)} · ${s.countDifferences(count.differences)}',
              if (count.decidedBy != null) count.decidedBy!,
              if (count.decisionNote.isNotEmpty) count.decisionNote,
            ].join('\n'),
          ),
          if (submitted && !widget.stock.isOwner) ...[
            Hx.gap,
            HxNotice(tone: HxTone.info, title: s.waitingForApproval),
          ],
          if (_syncErrorId != null) ...[
            Hx.gap,
            HxNotice(
              tone: HxTone.danger,
              title: s.countSyncWarning,
              body: s.error(_syncErrorId!),
            ),
          ],
          Hx.gap,
          AppSearchField(
            label: s.searchProduct,
            onChanged: (value) => setState(() => _query = value),
          ),
          Hx.gap,
          if (lines.isNotEmpty)
            HxCard(
              children: [
                for (final line in lines)
                  _CountLineTile(
                    key: ValueKey((line.productId, counting)),
                    line: line,
                    draft: _edits[line.productId],
                    onChanged: counting
                        ? (value) => _edits[line.productId] = value
                        : null,
                  ),
              ],
            ),
        ],
      ),
      bottomNavigationBar: actions.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: actions,
                ),
              ),
            ),
    );
  }
}

class _CountLineTile extends StatelessWidget {
  const _CountLineTile({
    super.key,
    required this.line,
    required this.draft,
    required this.onChanged,
  });

  final StockCountLine line;
  final String? draft;

  /// Null once the count can no longer be edited.
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final (counted, variance) = (line.countedQuantity, line.variance);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.productName, style: Hx.title),
                Text(
                  '${s.systemStock}: ${formatQuantity(line.systemQuantity)} ${line.unit}',
                  style: Hx.subtitle,
                ),
                if (variance != null)
                  Text(
                    '${s.difference}: ${variance > 0 ? '+' : ''}${formatQuantity(variance)}',
                    style: Hx.subtitle.copyWith(
                      fontWeight: FontWeight.w600,
                      color: variance == 0
                          ? AppColors.success
                          : variance < 0
                          ? AppColors.due
                          : AppColors.warning,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (onChanged == null)
            Text(
              counted == null ? s.notCounted : formatQuantity(counted),
              style: counted == null ? Hx.subtitle : Hx.amount,
            )
          else
            SizedBox(
              width: 110,
              child: TextFormField(
                initialValue:
                    draft ?? (counted == null ? '' : formatQuantity(counted)),
                textAlign: TextAlign.end,
                decoration: InputDecoration(labelText: s.countedQuantity),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                onChanged: onChanged,
              ),
            ),
        ],
      ),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();
  bool _missing = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return AlertDialog(
      title: Text(s.rejectCount),
      content: TextField(
        controller: _reason,
        autofocus: true,
        maxLength: 255,
        decoration: InputDecoration(
          labelText: s.reasonLabel,
          errorText: _missing ? s.reasonRequired : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.cancel),
        ),
        TextButton(
          onPressed: () {
            final reason = _reason.text.trim();
            if (reason.isEmpty) {
              setState(() => _missing = true);
            } else {
              Navigator.pop(context, reason);
            }
          },
          child: Text(s.rejectCount),
        ),
      ],
    );
  }
}
