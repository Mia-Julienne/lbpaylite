import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/tokens.dart';
import '../../data/repositories/pay_link_repository.dart';
import '../../data/repositories/repository_providers.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_button.dart';
import '../../widgets/detail_top_bar.dart';
import '../../widgets/state_panel.dart';
import '../../widgets/app_menu_drawer.dart' show SandboxBanner;
import '../../widgets/money_form_widgets.dart';

class PayLinkScreen extends ConsumerStatefulWidget {
  const PayLinkScreen({
    this.showBackButton = true,
    this.onModalVisibilityChanged,
    this.initialTab = 0,
    super.key,
  });

  final bool showBackButton;
  final ValueChanged<bool>? onModalVisibilityChanged;
  final int initialTab;

  @override
  ConsumerState<PayLinkScreen> createState() => _PayLinkScreenState();
}

class _PayLinkScreenState extends ConsumerState<PayLinkScreen> {
  late int _tab = widget.initialTab;
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _toastTimer?.cancel();
    _removeToast();
    super.dispose();
  }

  void _back() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacementNamed('/');
    }
  }

  Future<void> _createLocalLink() async {
    await ref
        .read(payLinkRepositoryProvider)
        .createLocal(url: 'https://lbpay.cm/@username', title: 'Pay Link');
  }

  Future<void> _createRequestLink() async {
    final amount = int.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) return;
    final profile = ref.read(localProfileProvider).asData?.value;
    final url =
        'https://lbpay.cm/@${profile?.handle ?? 'username'}?amount=$amount';
    await ref
        .read(payLinkRepositoryProvider)
        .createLocal(
          url: url,
          title: _noteController.text.trim().isEmpty
              ? 'Payment request'
              : _noteController.text.trim(),
          amountXaf: amount,
        );
    ref.invalidate(currentPayLinkProvider);
    if (mounted) setState(() => _tab = 0);
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (!mounted) return;
    _showToast();
  }

  void _showToast() {
    _removeToast();
    final overlay = Overlay.of(context);
    _toastEntry = OverlayEntry(
      builder: (_) => Positioned(
        top: AppTokens.copyToastTop,
        left: AppTokens.copyToastSide,
        right: AppTokens.copyToastSide,
        child: Material(
          color: AppTokens.transparent,
          child: Container(
            height: AppTokens.copyToastHeight,
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.copyToastPadding,
            ),
            alignment: Alignment.centerLeft,
            decoration: BoxDecoration(
              color: AppTokens.emerald50,
              borderRadius: BorderRadius.circular(AppTokens.copyToastRadius),
            ),
            child: Text(
              '✓ Link copied!',
              style: AppTokens.action.copyWith(color: AppTokens.emerald800),
            ),
          ),
        ),
      ),
    );
    overlay.insert(_toastEntry!);
    _toastTimer = Timer(AppTokens.copyToastDuration, _removeToast);
  }

  void _removeToast() {
    _toastTimer?.cancel();
    _toastTimer = null;
    _toastEntry?.remove();
    _toastEntry = null;
  }

  Future<void> _showShareSheet(String url) async {
    widget.onModalVisibilityChanged?.call(false);
    try {
      await AppBottomSheet.show<void>(
        context,
        children: [
          Text(
            'Share pay link',
            textAlign: TextAlign.center,
            style: AppTokens.t20bold.copyWith(color: AppTokens.text),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTokens.sharePreviewPadding),
            decoration: BoxDecoration(
              color: AppTokens.charcoal100,
              borderRadius: BorderRadius.circular(AppTokens.sharePreviewRadius),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Send me a payment:',
                  style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
                ),
                const SizedBox(height: AppTokens.sharePreviewGap),
                SelectableText(
                  url,
                  style: AppTokens.t16medium.copyWith(color: AppTokens.text),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'SMS',
                  variant: AppButtonVariant.outlined,
                  onPressed: () => _launchSms(url),
                ),
              ),
              const SizedBox(width: AppTokens.payLinkButtonGap),
              Expanded(
                child: AppButton(
                  label: 'WhatsApp',
                  onPressed: () => _launchWhatsApp(url),
                ),
              ),
            ],
          ),
        ],
      );
    } finally {
      widget.onModalVisibilityChanged?.call(true);
    }
  }

  Future<void> _launchSms(String url) async {
    final message = 'Send me a payment: $url';
    await launchUrl(Uri(scheme: 'sms', queryParameters: {'body': message}));
  }

  Future<void> _launchWhatsApp(String url) async {
    final message = 'Send me a payment: $url';
    final uri = Uri.parse(
      'https://wa.me/?text=${Uri.encodeComponent(message)}',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _retry() {
    ref.invalidate(currentPayLinkProvider);
    ref.invalidate(syncMetaProvider);
  }

  @override
  Widget build(BuildContext context) {
    final linkState = ref.watch(currentPayLinkProvider);
    final online = ref.watch(connectivityProvider).asData?.value ?? true;
    final meta = ref.watch(syncMetaProvider).asData?.value;
    final link = linkState.asData?.value;
    final hasData = link != null;
    final panelShown = linkState.hasError || (!linkState.isLoading && !hasData);
    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: 'Receive money',
        onBack: _back,
        showBackButton: widget.showBackButton,
        divider: panelShown,
        leftPadding: AppTokens.payLinkTopBarLeftPadding,
        offlineSavedAt: !online && hasData
            ? formatSavedAt(meta?.lastSyncedAt ?? link.createdAt)
            : null,
      ),
      body: Column(
        children: [
          const SandboxBanner(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: ChoiceChipRow(
              labels: const ['QR code', 'Pay link', 'Set amount'],
              selectedIndex: _tab,
              onSelected: (value) => setState(() => _tab = value),
            ),
          ),
          Expanded(
            child: linkState.isLoading
                ? const SizedBox.shrink()
                : linkState.hasError
                ? _panel(
                    kind: StatePanelKind.error,
                    title: 'Can’t load pay link',
                    message: 'Try again before copying or sharing your link.',
                    actionLabel: 'Try again',
                    onAction: _retry,
                  )
                : _tab == 2
                ? _setAmount()
                : link == null
                ? _panel(
                    kind: online
                        ? StatePanelKind.empty
                        : StatePanelKind.offline,
                    title: online ? 'No pay link yet' : 'You’re offline',
                    message: online
                        ? 'Create a link to share when you request a payment.'
                        : 'Reconnect to load your pay link and QR code.',
                    actionLabel: online ? 'Create pay link' : 'Try again',
                    onAction: online ? _createLocalLink : _retry,
                    compact: !online,
                  )
                : _tab == 0
                ? _qrReady(link)
                : _ready(link),
          ),
        ],
      ),
    );
  }

  Widget _ready(PayLink link) => SingleChildScrollView(
    padding: const EdgeInsets.symmetric(
      horizontal: AppTokens.screenHorizontalPadding,
      vertical: AppTokens.payLinkBodyVerticalPadding,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Column(
          children: [
            Text(
              'Receive money',
              style: AppTokens.t20medium.copyWith(color: AppTokens.text),
            ),
            const SizedBox(height: AppTokens.gap2),
            Text(
              'Let your customer scan or open your link.',
              textAlign: TextAlign.center,
              style: AppTokens.t14.copyWith(color: AppTokens.slate600),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.payLinkBodyGap),
        Center(
          child: Container(
            width: AppTokens.payLinkQrCardWidth,
            padding: const EdgeInsets.symmetric(
              horizontal: AppTokens.payLinkQrCardHorizontalPadding,
              vertical: AppTokens.payLinkQrCardVerticalPadding,
            ),
            decoration: BoxDecoration(
              color: AppTokens.background,
              border: Border.all(
                color: AppTokens.slate300,
                width: AppTokens.payLinkBorderWidth,
              ),
              borderRadius: BorderRadius.circular(
                AppTokens.payLinkQrCardRadius,
              ),
            ),
            child: QrImageView(
              data: link.url,
              size: AppTokens.payLinkQrSize,
              backgroundColor: AppTokens.background,
              semanticsLabel: 'QR code for ${link.url}',
            ),
          ),
        ),
        const SizedBox(height: AppTokens.payLinkBodyGap),
        Container(
          height: AppTokens.payLinkFieldHeight,
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.payLinkFieldHorizontalPadding,
            vertical: AppTokens.payLinkFieldVerticalPadding,
          ),
          decoration: BoxDecoration(
            border: Border.all(
              color: AppTokens.surface500,
              width: AppTokens.payLinkBorderWidth,
            ),
            borderRadius: BorderRadius.circular(AppTokens.payLinkFieldRadius),
          ),
          child: Row(
            children: [
              Icon(
                LucideIcons.link,
                size: AppTokens.payLinkIconSize,
                color: AppTokens.surface700,
              ),
              const SizedBox(width: AppTokens.payLinkFieldGap),
              Expanded(
                child: Text(
                  _displayUrl(link.url),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTokens.t16medium.copyWith(
                    color: AppTokens.surface700,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.payLinkButtonGap),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            label: 'Copy link',
            leadingIcon: LucideIcons.copy,
            onPressed: () => _copy(link.url),
          ),
        ),
        const SizedBox(height: AppTokens.payLinkButtonGap),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _shareTarget(
              label: 'WhatsApp',
              icon: LucideIcons.messageCircle,
              onTap: () => _launchWhatsApp(link.url),
            ),
            _shareTarget(
              label: 'SMS',
              icon: LucideIcons.messageSquare,
              onTap: () => _launchSms(link.url),
            ),
            _shareTarget(
              label: 'More',
              icon: LucideIcons.share2,
              onTap: () => _showShareSheet(link.url),
            ),
          ],
        ),
        const SizedBox(height: 24),
        _whoCanPayCard(),
      ],
    ),
  );

  Widget _qrReady(PayLink link) {
    final profile = ref.watch(localProfileProvider).asData?.value;
    final name = profile?.displayName.isNotEmpty == true
        ? profile!.displayName
        : 'LBPay Lite';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTokens.emerald800, AppTokens.emerald900],
              ),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
                      style: AppTokens.t16medium.copyWith(
                        color: AppTokens.background,
                      ),
                    ),
                    if ((profile?.kycLevel ?? 0) > 0) ...[
                      const SizedBox(width: 6),
                      const Icon(
                        LucideIcons.badgeCheck,
                        size: 20,
                        color: AppTokens.background,
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppTokens.background,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: QrImageView(
                    data: link.url,
                    size: 200,
                    backgroundColor: AppTokens.background,
                    semanticsLabel: 'QR code for ${link.url}',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '@${profile?.handle ?? 'username'}',
                  style: AppTokens.t20bold.copyWith(
                    color: AppTokens.background,
                  ),
                ),
                Text(
                  'Scan with any phone camera',
                  style: AppTokens.t12.copyWith(
                    color: AppTokens.background.withValues(alpha: .8),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Copy pay link',
                  onPressed: () => _copy(link.url),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AppButton(
                  label: 'Share',
                  variant: AppButtonVariant.outlined,
                  onPressed: () => _showShareSheet(link.url),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _whoCanPayCard(),
        ],
      ),
    );
  }

  Widget _whoCanPayCard() => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppTokens.charcoal50,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'WHO CAN PAY YOU',
          style: AppTokens.t12bold.copyWith(
            color: AppTokens.slate600,
            letterSpacing: .8,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'From an LBPay wallet · instant, free',
          style: AppTokens.t14medium.copyWith(color: AppTokens.text),
        ),
        Text(
          'From MTN MoMo or Orange Money · they approve on their phone',
          style: AppTokens.t14.copyWith(color: AppTokens.text),
        ),
        Text(
          'From anywhere · share your link on WhatsApp or social media',
          style: AppTokens.t14.copyWith(color: AppTokens.text),
        ),
        const SizedBox(height: 8),
        Text(
          'Your phone number is never shown to the people who pay you.',
          style: AppTokens.t12.copyWith(color: AppTokens.slate600),
        ),
      ],
    ),
  );

  Widget _shareTarget({
    required String label,
    required IconData icon,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    label: label,
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        width: 72,
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: AppTokens.emerald50,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: AppTokens.primary),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _setAmount() => SingleChildScrollView(
    padding: const EdgeInsets.all(16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MoneyTextField(
          label: 'Amount (XAF)',
          controller: _amountController,
          keyboardType: TextInputType.number,
        ),
        const SizedBox(height: 16),
        MoneyTextField(label: 'Note (optional)', controller: _noteController),
        const SizedBox(height: 24),
        AppButton(label: 'Create request link', onPressed: _createRequestLink),
        if (ref.watch(connectivityProvider).asData?.value == false) ...[
          const SizedBox(height: 12),
          Text(
            'It will be ready when you are online.',
            textAlign: TextAlign.center,
            style: AppTokens.t12.copyWith(color: AppTokens.slate600),
          ),
        ],
      ],
    ),
  );

  String _displayUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return url;
    return '${uri.host}${uri.path}';
  }

  Widget _panel({
    required StatePanelKind kind,
    required String title,
    required String message,
    required String actionLabel,
    required VoidCallback onAction,
    bool compact = false,
  }) => Padding(
    padding: const EdgeInsets.only(
      top: AppTokens.payLinkPanelTopMargin,
      left: AppTokens.screenHorizontalPadding,
      right: AppTokens.screenHorizontalPadding,
    ),
    child: StatePanel(
      kind: kind,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      compact: compact,
    ),
  );
}
