import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/tokens.dart';
import '../../data/repositories/balance_repository.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../widgets/app_button.dart';
import '../../widgets/home_top_bar.dart';
import '../../widgets/state_panel.dart';
import '../../widgets/sync_pill.dart';
import '../../widgets/transaction_row.dart';

class BalanceScreen extends ConsumerStatefulWidget {
  const BalanceScreen({super.key});

  @override
  ConsumerState<BalanceScreen> createState() => _BalanceScreenState();
}

class _BalanceScreenState extends ConsumerState<BalanceScreen> {
  bool _masked = false;

  Future<void> _refreshLocalData() async {
    try {
      await ref.read(syncEngineProvider).sync();
    } catch (_) {
      // Keep the currently cached balance and transaction rows available.
    }
    ref.invalidate(balanceSnapshotProvider);
    ref.invalidate(latestTransactionsProvider(3));
    ref.invalidate(syncMetaProvider);
  }

  void _open(String route) => Navigator.of(context).pushNamed(route);

  @override
  Widget build(BuildContext context) {
    final balance = ref.watch(balanceSnapshotProvider);
    final recent = ref.watch(latestTransactionsProvider(3));
    final connectivity = ref.watch(connectivityProvider);
    final syncMeta = ref.watch(syncMetaProvider).asData?.value;
    final offline = connectivity.asData?.value == false;
    final snapshot = balance.asData?.value;
    final showPanel =
        balance.hasError ||
        (balance.hasValue && snapshot == null) ||
        (snapshot != null && recent.hasError);
    final successfulSync = syncMeta?.lastSyncedAt;
    final savedAt = successfulSync ?? snapshot?.asOf;
    final syncIsRecent =
        successfulSync != null &&
        !successfulSync.isAfter(DateTime.now()) &&
        DateTime.now().difference(successfulSync) <= AppTokens.recentSyncWindow;

    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: HomeTopBar(
        syncMode: showPanel
            ? SyncMode.hidden
            : offline
            ? SyncMode.offline
            : SyncMode.online,
        savedAtLabel: successfulSync == null
            ? null
            : formatSavedAt(successfulSync),
        offlineSavedAtLabel: savedAt == null ? null : formatSavedAt(savedAt),
        recentlySynced: syncIsRecent,
      ),
      body: RefreshIndicator(
        color: AppTokens.primary,
        backgroundColor: AppTokens.background,
        onRefresh: _refreshLocalData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.screenHorizontalPadding,
              vertical: AppTokens.balanceBodyVerticalPadding,
            ),
            child: _body(
              balance: balance,
              recent: recent,
              snapshot: snapshot,
              offline: offline,
            ),
          ),
        ),
      ),
    );
  }

  Widget _body({
    required AsyncValue<BalanceSnapshot?> balance,
    required AsyncValue<List<TransactionRecord>> recent,
    required BalanceSnapshot? snapshot,
    required bool offline,
  }) {
    if (balance.isLoading) return const SizedBox.shrink();
    if (balance.hasError || (snapshot != null && recent.hasError)) {
      return Padding(
        padding: const EdgeInsets.only(top: AppTokens.balancePanelTopMargin),
        child: _panel(
          kind: StatePanelKind.error,
          title: 'Can’t load balance',
          message: 'Try again to see your current balance.',
          actionLabel: 'Try again',
          padding: AppTokens.statePanelCompactPadding,
          onAction: _refreshLocalData,
        ),
      );
    }
    if (snapshot == null) {
      final offlineWithoutData = offline;
      return Padding(
        padding: const EdgeInsets.only(top: AppTokens.balancePanelTopMargin),
        child: offlineWithoutData
            ? _panel(
                kind: StatePanelKind.offline,
                title: 'You’re offline',
                message: 'Your last balance has been saved. Reconnect to check for updates.',
                actionLabel: 'Try again',
                onAction: _refreshLocalData,
              )
            : _panel(
                kind: StatePanelKind.empty,
                title: 'No balance yet',
                message: 'Use a pay link to request your first payment.',
                actionLabel: 'Open pay link',
                padding: AppTokens.statePanelCompactPadding,
                onAction: () => _open('/pay-link'),
              ),
      );
    }

    final records = recent.asData?.value ?? const <TransactionRecord>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _BalanceCard(
          amountXaf: snapshot.amountXaf,
          masked: _masked,
          onToggle: () {
            setState(() => _masked = !_masked);
          },
        ),
        const SizedBox(height: AppTokens.balanceBlockGap),
        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Send',
                variant: AppButtonVariant.outlined,
                leadingIcon: LucideIcons.arrowUpRight,
                onPressed: () => _open('/send'),
              ),
            ),
            const SizedBox(width: AppTokens.balanceActionGap),
            Expanded(
              child: AppButton(
                label: 'Pay link',
                leadingIcon: LucideIcons.qrCode,
                onPressed: () => _open('/pay-link'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.balanceBlockGap),
        Row(
          children: [
            Expanded(
              child: _QuickLink(
                label: 'Add money',
                icon: LucideIcons.plus,
                onPressed: () => _open('/add-money'),
              ),
            ),
            Expanded(
              child: _QuickLink(
                label: 'Withdraw',
                icon: LucideIcons.arrowDownToLine,
                onPressed: () => _open('/withdraw'),
              ),
            ),
            Expanded(
              child: _QuickLink(
                label: 'Savings',
                icon: LucideIcons.piggyBank,
                onPressed: () => _open('/savings'),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.balanceBlockGap),
        Row(
          children: [
            Expanded(
              child: Text(
                'Recent payments',
                style: AppTokens.t18bold.copyWith(color: AppTokens.text),
              ),
            ),
            Semantics(
              button: true,
              label: 'View all transactions',
              child: ExcludeSemantics(
                child: InkWell(
                  onTap: () => _open('/history'),
                  child: SizedBox(
                    height: AppTokens.backTargetSize,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'View all',
                          style: AppTokens.action.copyWith(
                            color: AppTokens.accent,
                          ),
                        ),
                        const SizedBox(width: AppTokens.gap2),
                        const Icon(
                          LucideIcons.arrowRight,
                          size: AppTokens.viewAllIconSize,
                          color: AppTokens.accent,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.recentHeaderGap),
        if (recent.isLoading && records.isEmpty)
          const SizedBox.shrink()
        else
          for (var index = 0; index < records.length; index++) ...[
            if (index > 0) const SizedBox(height: AppTokens.recentRowsGap),
            _transactionRow(records[index]),
          ],
      ],
    );
  }

  Widget _transactionRow(TransactionRecord record) => TransactionRow(
    tx: TransactionRowData(
      counterparty: record.counterparty,
      occurredAt: record.createdAt,
      amountXaf: record.amountXaf.abs(),
      direction: record.amountXaf > 0
          ? TransactionDirection.incoming
          : TransactionDirection.outgoing,
    ),
  );

  Widget _panel({
    required StatePanelKind kind,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
    double? padding,
  }) => StatePanel(
    kind: kind,
    title: title,
    message: message,
    actionLabel: actionLabel,
    onAction: onAction,
    padding: padding == null ? null : EdgeInsets.all(padding),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.amountXaf,
    required this.masked,
    required this.onToggle,
  });

  final int amountXaf;
  final bool masked;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: AppTokens.balanceCardHeight,
      decoration: BoxDecoration(
        gradient: AppTokens.balanceCardGradient,
        borderRadius: BorderRadius.circular(AppTokens.balanceCardRadius),
      ),
      padding: const EdgeInsets.all(AppTokens.balanceCardPadding),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    LucideIcons.shieldCheck,
                    size: AppTokens.balanceCardLabelIconSize,
                    color: AppTokens.background,
                  ),
                  const SizedBox(width: AppTokens.balanceCardLabelGap),
                  Text(
                    'Available balance',
                    style: AppTokens.t12.copyWith(color: AppTokens.background),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.balanceAmountTopPadding),
              Text(
                masked
                    ? '\u2022\u2022\u2022\u2022\u2022\u2022 XAF'
                    : formatBalance(amountXaf),
                textAlign: TextAlign.center,
                style: AppTokens.balance.copyWith(color: AppTokens.background),
              ),
            ],
          ),
          Positioned(
            top: AppTokens.balanceEyeInset,
            right: AppTokens.balanceEyeInset,
            child: Semantics(
              button: true,
              label: masked ? 'Show balance' : 'Hide balance',
              child: ExcludeSemantics(
                child: Material(
                  color: AppTokens.transparent,
                  child: InkWell(
                    onTap: onToggle,
                    borderRadius: BorderRadius.circular(
                      AppTokens.balanceEyeRadius,
                    ),
                    child: SizedBox(
                      width: AppTokens.balanceEyeTargetSize,
                      height: AppTokens.balanceEyeTargetSize,
                      child: Center(
                        child: Container(
                          width: AppTokens.balanceEyeVisualSize,
                          height: AppTokens.balanceEyeVisualSize,
                          decoration: BoxDecoration(
                            color: AppTokens.balanceEyeBackground,
                            borderRadius: BorderRadius.circular(
                              AppTokens.balanceEyeRadius,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            masked ? LucideIcons.eyeOff : LucideIcons.eye,
                            size: AppTokens.balanceEyeIconSize,
                            color: AppTokens.background,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickLink extends StatelessWidget {
  const _QuickLink({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: ExcludeSemantics(
      child: InkWell(
        onTap: onPressed,
        child: SizedBox(
          height: AppTokens.quickLinkHeight,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: AppTokens.quickLinkIconSize,
                color: AppTokens.primary,
              ),
              const SizedBox(width: AppTokens.quickLinkGap),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: AppTokens.t14medium.copyWith(color: AppTokens.primary),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
