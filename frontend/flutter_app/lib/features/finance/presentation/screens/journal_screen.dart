import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/formatters.dart';
import '../../../../core/widgets/hishab_ui.dart';
import '../../../../core/widgets/money_text.dart';
import '../../../../core/widgets/shell_header.dart';
import '../../../../core/widgets/state_view.dart';

/// GET /finance/journal for 'daily' | 'weekly' | 'monthly'.
typedef JournalLoader = Future<Map<String, dynamic>> Function(String period);

/// Double-entry journal and trial balance, built by the server from the shop's own records (online only).
class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, required this.load});

  final JournalLoader load;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  String _period = 'monthly';
  late Future<Map<String, dynamic>> _data = widget.load(_period);

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final en = Localizations.localeOf(context).languageCode == 'en';
    return Scaffold(
      appBar: HxAppBar(s.journal),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return StateView(
              icon: Icons.cloud_off_outlined,
              message: s.localMessage('${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) return const StateView.loading();
          final data = snapshot.data!;
          final accounts = (data['accounts'] as Map).cast<String, dynamic>();
          String label(String code) =>
              (accounts[code] as Map?)?[en ? 'en' : 'bn'] as String? ?? code;
          final trial = (data['trial_balance'] as List)
              .cast<Map<String, dynamic>>();
          final entries = (data['entries'] as List)
              .cast<Map<String, dynamic>>()
              .reversed
              .toList();
          final balanced = data['balanced'] == true;
          return HxPage(
            spacing: 12,
            children: [
              Wrap(
                spacing: 8,
                children: [
                  for (final (period, name) in [
                    ('daily', s.daily),
                    ('weekly', s.weekly),
                    ('monthly', s.monthly),
                  ])
                    ChoiceChip(
                      label: Text(name),
                      selected: _period == period,
                      onSelected: (_) => setState(() {
                        _period = period;
                        _data = widget.load(period);
                      }),
                    ),
                ],
              ),
              Text(s.journalNote, style: Hx.body),
              HxSection(s.trialBalance),
              if (trial.isEmpty)
                StateView(
                  icon: Icons.menu_book_outlined,
                  message: s.noTransactions,
                )
              else
                HxCard(
                  children: [
                    for (final row in trial)
                      HxKeyValue(
                        label(row['account'] as String),
                        '${s.debit} ${formatMoney(row['debit_paisa'] as int)} · '
                        '${s.credit} ${formatMoney(row['credit_paisa'] as int)}',
                      ),
                    HxKeyValue(
                      balanced ? s.journalBalanced : s.journalNotBalanced,
                      '${formatMoney(data['total_debit_paisa'] as int)} = '
                      '${formatMoney(data['total_credit_paisa'] as int)}',
                      valueColor: balanced ? AppColors.success : AppColors.due,
                    ),
                  ],
                ),
              if (entries.isNotEmpty) HxSection(s.journalEntries),
              for (final entry in entries)
                HxCard(
                  children: [
                    HxRow(
                      title: [
                        s.journalKind(entry['ref_type'] as String),
                        if ((entry['description'] as String? ?? '').isNotEmpty)
                          entry['description'] as String,
                      ].join(' · '),
                      subtitle: formatDateTime(
                        DateTime.parse(entry['occurred_at'] as String)
                            .toLocal(),
                      ),
                    ),
                    for (final line
                        in (entry['lines'] as List)
                            .cast<Map<String, dynamic>>())
                      HxKeyValue(
                        // Credits are indented, as in a paper journal.
                        (line['credit_paisa'] as int) > 0
                            ? '      ${label(line['account'] as String)}'
                            : label(line['account'] as String),
                        (line['debit_paisa'] as int) > 0
                            ? '${s.debit} ${formatMoney(line['debit_paisa'] as int)}'
                            : '${s.credit} ${formatMoney(line['credit_paisa'] as int)}',
                      ),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}
