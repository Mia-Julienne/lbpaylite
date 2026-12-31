import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_navigation.dart';
import '../../core/format.dart';
import '../../core/tokens.dart';
import '../../data/repositories/balance_repository.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/repositories/savings_repository.dart';
import '../../data/repositories/transaction_repository.dart';
import '../../widgets/app_menu_drawer.dart';
import '../../widgets/home_top_bar.dart';
import '../../widgets/state_panel.dart';
import '../../widgets/sync_pill.dart';

class BalanceScreen extends ConsumerStatefulWidget {
  const BalanceScreen({this.onNavigateTab, super.key});
  final ValueChanged<MainTab>? onNavigateTab;
  @override
  ConsumerState<BalanceScreen> createState() => _BalanceScreenState();
}

class _BalanceScreenState extends ConsumerState<BalanceScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  bool _masked = false;

  Future<void> _refresh() async {
    try {
      await ref.read(syncEngineProvider).sync();
    } catch (_) {}
    ref.invalidate(balanceSnapshotProvider);
    ref.invalidate(latestTransactionsProvider(5));
    ref.invalidate(syncMetaProvider);
  }

  void _open(MainTab tab, String route) {
    final navigate = widget.onNavigateTab;
    if (navigate == null) {
      Navigator.of(context).pushNamed(route);
    } else {
      navigate(tab);
      if (route == '/savings/new') {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) Navigator.of(context).pushNamed(route);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final balance = ref.watch(balanceSnapshotProvider);
    final recent = ref.watch(latestTransactionsProvider(5));
    final profile = ref.watch(localProfileProvider).asData?.value;
    final pots =
        ref.watch(savingsPotsProvider).asData?.value ?? const <SavingsPot>[];
    final online = ref.watch(connectivityProvider).asData?.value ?? true;
    final meta = ref.watch(syncMetaProvider).asData?.value;
    final snapshot = balance.asData?.value;
    final transactions = recent.asData?.value ?? const <TransactionRecord>[];
    final panel = balance.hasError || (snapshot != null && recent.hasError);
    final savedAt = meta?.lastSyncedAt ?? snapshot?.asOf;
    final recentSync =
        meta?.lastSyncedAt != null &&
        DateTime.now().difference(meta!.lastSyncedAt!) <=
            AppTokens.recentSyncWindow;
    return Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppTokens.background,
      endDrawer: const AppMenuDrawer(),
      appBar: HomeTopBar(
        syncMode: panel
            ? SyncMode.hidden
            : online
            ? SyncMode.online
            : SyncMode.offline,
        savedAtLabel: recentSync ? 'Synced just now' : null,
        offlineSavedAtLabel: savedAt == null ? null : formatSavedAt(savedAt),
        recentlySynced: recentSync,
        onMenu: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      body: Column(
        children: [
          const SandboxBanner(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              color: AppTokens.primary,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                children: [
                  if (balance.isLoading && snapshot == null)
                    const SizedBox(height: 100)
                  else if (panel)
                    StatePanel(
                      kind: StatePanelKind.error,
                      title: 'Can’t load balance',
                      message: 'Try again to see your current balance.',
                      actionLabel: 'Try again',
                      onAction: _refresh,
                    )
                  else if (snapshot == null)
                    StatePanel(
                      kind: online
                          ? StatePanelKind.empty
                          : StatePanelKind.offline,
                      title: online ? 'No balance yet' : 'You’re offline',
                      message: online
                          ? 'Use a pay link to request your first payment.'
                          : 'Your last balance has been saved. Reconnect to check for updates.',
                      actionLabel: online ? 'Open pay link' : 'Try again',
                      onAction: () => online
                          ? Navigator.of(context).pushNamed('/pay-link')
                          : _refresh(),
                    )
                  else
                    ..._homeContent(
                      profile?.displayName ?? '',
                      snapshot,
                      transactions,
                      pots,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _homeContent(
    String displayName,
    BalanceSnapshot snapshot,
    List<TransactionRecord> transactions,
    List<SavingsPot> pots,
  ) {
    final parts = displayName.trim().split(RegExp(r'\s+'));
    final first = parts.isEmpty || parts.first.isEmpty ? 'there' : parts.first;
    final now = DateTime.now();
    final greeting = now.hour < 12
        ? 'Good morning'
        : now.hour < 17
        ? 'Good afternoon'
        : 'Good evening';
    final active = pots.where((pot) => pot.status == 'active').toList()
      ..sort((a, b) => a.nextDueAt.compareTo(b.nextDueAt));
    final saved = pots.fold<int>(0, (sum, pot) => sum + pot.balanceXaf);
    return [
      Text(
        '$greeting, $first',
        style: AppTokens.t20medium.copyWith(color: AppTokens.text),
      ),
      Text(
        'Updated ${formatSavedAt(snapshot.asOf)}',
        style: AppTokens.t12.copyWith(color: AppTokens.slate600),
      ),
      const SizedBox(height: 12),
      _BalanceCard(
        amount: snapshot.amountXaf,
        masked: _masked,
        totalSaved: saved,
        onToggle: () => setState(() => _masked = !_masked),
      ),
      const SizedBox(height: AppTokens.sectionGapLarge),
      Row(
        children: [
          _QuickAction(
            'Add money',
            LucideIcons.plus,
            () => Navigator.of(context).pushNamed('/add-wallet'),
          ),
          const SizedBox(width: 12),
          _QuickAction(
            'Send',
            LucideIcons.arrowUpRight,
            () => _open(MainTab.send, '/send'),
          ),
          const SizedBox(width: 12),
          _QuickAction(
            'Receive',
            LucideIcons.qrCode,
            () => Navigator.of(context).pushNamed('/pay-link'),
          ),
          const SizedBox(width: 12),
          _QuickAction(
            'Withdraw',
            LucideIcons.arrowDownToLine,
            () => Navigator.of(context).pushNamed('/add-wallet', arguments: 1),
          ),
        ],
      ),
      const SizedBox(height: AppTokens.sectionGapLarge),
      _SavingsNudge(
        pot: active.isEmpty ? null : active.first,
        onCreate: () => _open(MainTab.save, '/savings/new'),
      ),
      const SizedBox(height: AppTokens.sectionGapLarge),
      Row(
        children: [
          Expanded(
            child: Text(
              'Recent activity',
              style: AppTokens.t18bold.copyWith(color: AppTokens.text),
            ),
          ),
          TextButton(
            onPressed: () => _open(MainTab.history, '/history'),
            child: Text(
              'See all',
              style: AppTokens.action.copyWith(color: AppTokens.accent),
            ),
          ),
        ],
      ),
      for (var i = 0; i < transactions.length; i++) ...[
        if (i == 0 ||
            !_sameDate(
              transactions[i - 1].createdAt,
              transactions[i].createdAt,
            ))
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              _dateLabel(transactions[i].createdAt),
              style: AppTokens.t12bold.copyWith(color: AppTokens.slate600),
            ),
          ),
        _HomeActivityRow(record: transactions[i]),
      ],
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(LucideIcons.lock, size: 14, color: AppTokens.slate600),
          const SizedBox(width: 6),
          Text(
            'Saved on this phone',
            style: AppTokens.t12.copyWith(color: AppTokens.slate600),
          ),
        ],
      ),
    ];
  }

  bool _sameDate(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  String _dateLabel(DateTime date) {
    final now = DateTime.now();
    if (_sameDate(now, date)) {
      return 'Today';
    }
    if (_sameDate(now.subtract(const Duration(days: 1)), date)) {
      return 'Yesterday';
    }
    return '${date.day} ${const ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'][date.month - 1]}';
  }
}

class _HomeActivityRow extends StatelessWidget {
  const _HomeActivityRow({required this.record});
  final TransactionRecord record;
  @override
  Widget build(BuildContext context) {
    final incoming = record.amountXaf >= 0;
    final kind = (record.note ?? '').toLowerCase();
    final savings = kind.contains('pot') || kind.contains('saving');
    final fee = kind.contains('fee') || kind.contains('penalty');
    final icon = savings
        ? LucideIcons.piggyBank
        : fee
        ? LucideIcons.percent
        : incoming
        ? LucideIcons.arrowDownLeft
        : LucideIcons.arrowUpRight;
    final iconBg = incoming ? AppTokens.emerald50 : AppTokens.charcoal100;
    final network = switch (record.network) {
      'mtn' => 'MTN MoMo',
      'orange' => 'Orange Money',
      'wallet' => 'LBPay wallet',
      _ => 'LBPay wallet',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(
              icon,
              size: 20,
              color: incoming ? AppTokens.primary : AppTokens.charcoal700,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.counterparty,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTokens.t14medium.copyWith(color: AppTokens.text),
                ),
                Text(
                  '${formatSavedAt(record.createdAt)} · $network',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTokens.t12.copyWith(color: AppTokens.slate600),
                ),
                if (record.status == 'pending' || record.status == 'failed')
                  Container(
                    margin: const EdgeInsets.only(top: 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: record.status == 'pending'
                          ? AppTokens.pendingBg
                          : AppTokens.panelErrorBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      record.status == 'pending' ? 'Pending' : 'Failed',
                      style: AppTokens.t12bold.copyWith(
                        color: record.status == 'pending'
                            ? AppTokens.syncOfflineText
                            : AppTokens.formError,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Text(
            formatSigned(record.amountXaf),
            style: AppTokens.t14medium.copyWith(
              color: incoming ? AppTokens.emerald800 : AppTokens.formError,
            ),
          ),
        ],
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({
    required this.amount,
    required this.masked,
    required this.totalSaved,
    required this.onToggle,
  });
  final int amount;
  final bool masked;
  final int totalSaved;
  final VoidCallback onToggle;
  @override
  Widget build(BuildContext context) => Container(
    height: AppTokens.balanceCardHeightNew,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: AppTokens.balanceCardGradient,
      borderRadius: BorderRadius.circular(AppTokens.cardRadiusLarge),
    ),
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
                  size: 16,
                  color: AppTokens.background,
                ),
                const SizedBox(width: 4),
                Text(
                  'Available balance',
                  style: AppTokens.t12.copyWith(color: AppTokens.background),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              masked ? '•••••• XAF' : formatBalance(amount),
              style: AppTokens.balance.copyWith(color: AppTokens.background),
            ),
            if (totalSaved > 0) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: AppTokens.balanceCardSavedOpacity,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'In savings pots: ${formatBalance(totalSaved)}',
                  style: AppTokens.t12.copyWith(color: AppTokens.background),
                ),
              ),
            ],
          ],
        ),
        Positioned(
          top: 0,
          right: 0,
          child: Semantics(
            button: true,
            label: masked ? 'Show balance' : 'Hide balance',
            child: ExcludeSemantics(
              child: IconButton(
                key: const ValueKey('toggle-balance'),
                onPressed: onToggle,
                icon: Icon(
                  masked ? LucideIcons.eyeOff : LucideIcons.eye,
                  color: AppTokens.background,
                  size: 20,
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction(this.label, this.icon, this.onTap);
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Semantics(
      button: true,
      label: label,
      child: Material(
        color: AppTokens.charcoal50,
        borderRadius: BorderRadius.circular(AppTokens.cardRadiusLarge),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppTokens.cardRadiusLarge),
          child: SizedBox(
            height: AppTokens.quickActionHeight,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: AppTokens.quickActionCircle,
                  height: AppTokens.quickActionCircle,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(
                    color: AppTokens.emerald50,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 24, color: AppTokens.primary),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _SavingsNudge extends StatelessWidget {
  const _SavingsNudge({required this.pot, required this.onCreate});
  final SavingsPot? pot;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: AppTokens.charcoal50,
      borderRadius: BorderRadius.circular(AppTokens.cardRadiusLarge),
    ),
    child: Row(
      children: [
        Container(
          width: 4,
          height: 92,
          decoration: const BoxDecoration(
            color: AppTokens.accent,
            borderRadius: BorderRadius.horizontal(left: Radius.circular(16)),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pot != null)
                  Text(
                    'YOUR NEXT SAVE',
                    style: AppTokens.t12bold.copyWith(
                      color: AppTokens.accent,
                      letterSpacing: .8,
                    ),
                  ),
                Text(
                  pot == null
                      ? 'Start saving'
                      : '${pot!.name}: save ${formatBalance(pot!.amountXaf)}',
                  style: AppTokens.t16medium.copyWith(color: AppTokens.text),
                ),
                Text(
                  pot == null
                      ? 'Pick a goal and save a little at a time.'
                      : 'Next save: ${pot!.nextDueAt.isBefore(DateTime.now()) ? 'today' : 'soon'}. Keeps your ${pot!.streak}-day streak.',
                  style: AppTokens.t12.copyWith(color: AppTokens.slate600),
                ),
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: pot == null
              ? onCreate
              : () => Navigator.of(context).pushNamed('/savings/${pot!.id}'),
          child: Text(
            pot == null ? 'Create a pot' : 'Save now',
            style: AppTokens.t14medium.copyWith(color: AppTokens.primary),
          ),
        ),
        const SizedBox(width: 4),
      ],
    ),
  );
}
