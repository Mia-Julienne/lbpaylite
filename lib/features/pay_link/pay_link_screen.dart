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

class PayLinkScreen extends ConsumerStatefulWidget {
  const PayLinkScreen({
    this.showBackButton = true,
    this.onModalVisibilityChanged,
    super.key,
  });

  final bool showBackButton;
  final ValueChanged<bool>? onModalVisibilityChanged;

  @override
  ConsumerState<PayLinkScreen> createState() => _PayLinkScreenState();
}

class _PayLinkScreenState extends ConsumerState<PayLinkScreen> {
  OverlayEntry? _toastEntry;
  Timer? _toastTimer;

  @override
  void dispose() {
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
        title: 'Pay Link',
        onBack: _back,
        showBackButton: widget.showBackButton,
        divider: panelShown,
        leftPadding: AppTokens.payLinkTopBarLeftPadding,
        offlineSavedAt: !online && hasData
            ? formatSavedAt(meta?.lastSyncedAt ?? link.createdAt)
            : null,
      ),
      body: linkState.isLoading
          ? const SizedBox.shrink()
          : linkState.hasError
          ? _panel(
              kind: StatePanelKind.error,
              title: 'Can’t load pay link',
              message: 'Try again before copying or sharing your link.',
              actionLabel: 'Try again',
              onAction: _retry,
            )
          : link == null
          ? _panel(
              kind: online ? StatePanelKind.empty : StatePanelKind.offline,
              title: online ? 'No pay link yet' : 'You’re offline',
              message: online
                  ? 'Create a link to share when you request a payment.'
                  : 'Reconnect to load your pay link and QR code.',
              actionLabel: online ? 'Create pay link' : 'Try again',
              onAction: online ? _createLocalLink : _retry,
              compact: !online,
            )
          : _ready(link),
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
        SizedBox(
          width: double.infinity,
          child: AppButton(
            label: 'Share via WhatsApp / SMS',
            leadingIcon: LucideIcons.share2,
            variant: AppButtonVariant.outlined,
            onPressed: () => _showShareSheet(link.url),
          ),
        ),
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
