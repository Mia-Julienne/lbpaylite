import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import '../widgets/app_bottom_sheet.dart';
import '../widgets/app_button.dart';
import '../widgets/detail_top_bar.dart';
import '../widgets/home_top_bar.dart';
import '../widgets/state_panel.dart';
import '../widgets/sync_pill.dart';
import '../widgets/transaction_row.dart';

class DevPreviewPage extends StatelessWidget {
  const DevPreviewPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Components / Dev preview',
          style: AppTokens.t20bold.copyWith(color: AppTokens.text),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppTokens.gap16),
          children: [
            _PreviewSection(
              title: 'AppButton · enabled',
              child: Wrap(
                spacing: AppTokens.gap12,
                runSpacing: AppTokens.gap12,
                children: [
                  AppButton(
                    label: 'Filled',
                    leadingIcon: LucideIcons.plus,
                    trailingIcon: LucideIcons.arrowRight,
                    onPressed: () {},
                  ),
                  AppButton(
                    label: 'Outlined',
                    leadingIcon: LucideIcons.plus,
                    trailingIcon: LucideIcons.arrowRight,
                    variant: AppButtonVariant.outlined,
                    onPressed: () {},
                  ),
                  AppButton(
                    label: 'Text',
                    leadingIcon: LucideIcons.plus,
                    trailingIcon: LucideIcons.arrowRight,
                    variant: AppButtonVariant.text,
                    onPressed: () {},
                  ),
                ],
              ),
            ),
            _PreviewSection(
              title: 'AppButton · disabled',
              child: Wrap(
                spacing: AppTokens.gap12,
                runSpacing: AppTokens.gap12,
                children: [
                  const AppButton(label: 'Filled', onPressed: null),
                  const AppButton(
                    label: 'Outlined',
                    variant: AppButtonVariant.outlined,
                    onPressed: null,
                  ),
                  const AppButton(
                    label: 'Text',
                    variant: AppButtonVariant.text,
                    onPressed: null,
                  ),
                ],
              ),
            ),
            _PreviewSection(
              title: 'HomeTopBar · sync modes',
              child: Column(
                children: [
                  const HomeTopBar(syncMode: SyncMode.online),
                  const HomeTopBar(syncMode: SyncMode.offline),
                  const HomeTopBar(syncMode: SyncMode.hidden),
                ],
              ),
            ),
            _PreviewSection(
              title: 'DetailTopBar',
              child: Column(
                children: [
                  DetailTopBar(
                    title: 'Transaction details',
                    onBack: () {},
                  ),
                  DetailTopBar(
                    title: 'History',
                    divider: true,
                    onBack: () {},
                  ),
                  DetailTopBar(
                    title: 'Pay Link',
                    leftPadding: AppTokens.payLinkTopBarLeftPadding,
                    onBack: () {},
                  ),
                ],
              ),
            ),
            _PreviewSection(
              title: 'TransactionRow',
              child: Column(
                children: [
                  TransactionRow(
                    tx: TransactionRowData(
                      counterparty: 'Amina N.',
                      occurredAt: DateTime(2026, 10, 14, 10, 15),
                      amountXaf: 5000,
                      direction: TransactionDirection.incoming,
                    ),
                  ),
                  SizedBox(height: AppTokens.gap12),
                  TransactionRow(
                    tx: TransactionRowData(
                      counterparty: 'Market payment',
                      occurredAt: DateTime(2026, 10, 13, 16, 20),
                      amountXaf: 2500,
                      direction: TransactionDirection.outgoing,
                    ),
                  ),
                ],
              ),
            ),
            _PreviewSection(
              title: 'StatePanel · standard and compact',
              child: Column(
                children: [
                  for (final kind in StatePanelKind.values) ...[
                    StatePanel(
                      kind: kind,
                      title: _titleFor(kind),
                      message: _messageFor(kind),
                      actionLabel: 'Try again',
                      onAction: () {},
                    ),
                    SizedBox(height: AppTokens.gap16),
                    StatePanel(
                      kind: kind,
                      title: _titleFor(kind),
                      message: _messageFor(kind),
                      actionLabel: 'Try again',
                      onAction: () {},
                      compact: true,
                    ),
                    SizedBox(height: AppTokens.gap16),
                  ],
                ],
              ),
            ),
            _PreviewSection(
              title: 'AppBottomSheet',
              child: AppButton(
                label: 'Open bottom sheet',
                leadingIcon: LucideIcons.arrowUpRight,
                onPressed: () => AppBottomSheet.show<void>(
                  context,
                  children: [
                    Text(
                      'Bottom sheet',
                      style: AppTokens.t20bold.copyWith(color: AppTokens.text),
                    ),
                    Text(
                      'Drag down or tap outside to dismiss.',
                      style: AppTokens.body.copyWith(color: AppTokens.text),
                    ),
                    AppButton(
                      label: 'Done',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _titleFor(StatePanelKind kind) => switch (kind) {
    StatePanelKind.offline => 'You’re offline',
    StatePanelKind.empty => 'Nothing here yet',
    StatePanelKind.error => 'Something went wrong',
  };

  String _messageFor(StatePanelKind kind) => switch (kind) {
    StatePanelKind.offline => 'Your saved information is still available.',
    StatePanelKind.empty => 'Your transactions will appear here.',
    StatePanelKind.error => 'Please check your connection and try again.',
  };
}

class _PreviewSection extends StatelessWidget {
  const _PreviewSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppTokens.gap32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppTokens.t18bold.copyWith(color: AppTokens.text),
          ),
          SizedBox(height: AppTokens.gap12),
          child,
        ],
      ),
    );
  }
}
