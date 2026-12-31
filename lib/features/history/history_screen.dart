import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/tokens.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../widgets/detail_top_bar.dart';
import '../../widgets/state_panel.dart';
import '../../widgets/transaction_row.dart';
import '../../widgets/app_menu_drawer.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({this.showBackButton = true, super.key});

  final bool showBackButton;

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  TransactionFilter _filter = TransactionFilter.all;

  TransactionPage get _allPage =>
      (filter: TransactionFilter.all, limit: AppTokens.historyPageSize);

  TransactionPage get _selectedPage =>
      (filter: _filter, limit: AppTokens.historyPageSize);

  Future<void> _refreshLocalData() async {
    ref.invalidate(historyTransactionsProvider(_allPage));
    ref.invalidate(historyTransactionsProvider(_selectedPage));
    ref.invalidate(syncMetaProvider);
  }

  void _backToBalance() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacementNamed('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(historyTransactionsProvider(_allPage));
    final selected = ref.watch(historyTransactionsProvider(_selectedPage));
    final offline = ref.watch(connectivityProvider).asData?.value == false;
    final savedAt = ref.watch(syncMetaProvider).asData?.value.lastSyncedAt;
    final hasRows = all.asData?.value.isNotEmpty ?? false;
    final panelVisible =
        all.hasError || selected.hasError || (all.hasValue && !hasRows);

    return Scaffold(
      key: _scaffoldKey,
      endDrawer: const AppMenuDrawer(),
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: 'History',
        onBack: _backToBalance,
        showBackButton: widget.showBackButton,
        divider: panelVisible,
        offlineSavedAt: offline && hasRows
            ? formatSavedAt(savedAt ?? DateTime.now())
            : null,
        showMenuButton: !widget.showBackButton,
        onMenu: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      body: _body(all: all, selected: selected, offline: offline),
    );
  }

  Widget _body({
    required AsyncValue<List<TransactionRecord>> all,
    required AsyncValue<List<TransactionRecord>> selected,
    required bool offline,
  }) {
    if (all.isLoading || selected.isLoading) return const SizedBox.shrink();
    if (all.hasError || selected.hasError) {
      return _panel(
        kind: StatePanelKind.error,
        title: 'Can’t load history',
        message: 'Try again to see your transactions.',
        actionLabel: 'Try again',
        onAction: _refreshLocalData,
      );
    }

    final allRows = all.asData?.value ?? const <TransactionRecord>[];
    if (allRows.isEmpty) {
      return _panel(
        kind: offline ? StatePanelKind.offline : StatePanelKind.empty,
        title: offline ? 'You’re offline' : 'No transactions yet',
        message: offline
            ? 'Reconnect to check your transaction history.'
            : 'Incoming and outgoing payments will appear here.',
        actionLabel: offline ? 'Try again' : 'Back to balance',
        onAction: offline ? _refreshLocalData : _backToBalance,
      );
    }

    final rows = selected.asData?.value ?? const <TransactionRecord>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: AppTokens.historyFiltersTopMargin),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.historyFiltersHorizontalPadding,
            vertical: AppTokens.historyFiltersVerticalPadding,
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterChip(
                  label: 'All',
                  width: AppTokens.historyFilterAllWidth,
                  selected: _filter == TransactionFilter.all,
                  onPressed: () => _select(TransactionFilter.all),
                ),
                const SizedBox(width: AppTokens.historyFilterGap),
                _FilterChip(
                  label: 'Money In',
                  width: AppTokens.historyFilterMoneyInWidth,
                  selected: _filter == TransactionFilter.incoming,
                  onPressed: () => _select(TransactionFilter.incoming),
                ),
                const SizedBox(width: AppTokens.historyFilterGap),
                _FilterChip(
                  label: 'Money Out',
                  width: AppTokens.historyFilterMoneyOutWidth,
                  selected: _filter == TransactionFilter.outgoing,
                  onPressed: () => _select(TransactionFilter.outgoing),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            top: AppTokens.historyLabelTopMargin,
            left: AppTokens.screenHorizontalPadding,
            right: AppTokens.screenHorizontalPadding,
            bottom: AppTokens.historyLabelVerticalPadding,
          ),
          child: Text(
            'Transactions',
            style: AppTokens.t14medium.copyWith(color: AppTokens.slate600),
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.screenHorizontalPadding,
              AppTokens.historyListTopPadding,
              AppTokens.screenHorizontalPadding,
              AppTokens.screenHorizontalPadding,
            ),
            itemCount: rows.length,
            separatorBuilder: (_, _) =>
                const SizedBox(height: AppTokens.historyListGap),
            itemBuilder: (context, index) => _transactionRow(rows[index]),
          ),
        ),
      ],
    );
  }

  void _select(TransactionFilter filter) {
    setState(() => _filter = filter);
  }

  Widget _transactionRow(TransactionRecord record) => TransactionRow(
    tx: TransactionRowData(
      counterparty: record.counterparty,
      occurredAt: record.createdAt,
      amountXaf: record.amountXaf.abs(),
      direction: record.amountXaf > 0
          ? TransactionDirection.incoming
          : TransactionDirection.outgoing,
      network: record.network,
    ),
  );

  Widget _panel({
    required StatePanelKind kind,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
  }) => Padding(
    padding: const EdgeInsets.only(
      top: AppTokens.historyPanelTopMargin,
      left: AppTokens.screenHorizontalPadding,
      right: AppTokens.screenHorizontalPadding,
    ),
    child: StatePanel(
      kind: kind,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
    ),
  );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.width,
    required this.selected,
    required this.onPressed,
  });

  final String label;
  final double width;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: ExcludeSemantics(
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppTokens.syncPillRadius),
        child: SizedBox(
          width: width,
          height: AppTokens.historyFilterTapHeight,
          child: Center(
            child: Container(
              width: width,
              height: AppTokens.historyFilterHeight,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppTokens.primary : AppTokens.background,
                border: selected ? null : Border.all(color: AppTokens.slate300),
                borderRadius: BorderRadius.circular(
                  selected
                      ? AppTokens.historyFilterSelectedRadius
                      : AppTokens.historyFilterUnselectedRadius,
                ),
              ),
              child: Text(
                label,
                style: (selected ? AppTokens.action : AppTokens.t16medium)
                    .copyWith(
                      color: selected ? AppTokens.background : AppTokens.text,
                    ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
