import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/app_config.dart';
import '../core/tokens.dart';
import '../data/repositories/repository_providers.dart';
import '../features/pin/app_lock_controller.dart';
import 'app_bottom_sheet.dart';
import 'app_button.dart';

class SandboxBanner extends ConsumerWidget {
  const SandboxBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sandbox =
        ref.watch(localProfileProvider).asData?.value?.mode != 'live';
    if (!sandbox) return const SizedBox.shrink();
    return Container(
      height: AppTokens.testModeHeight,
      width: double.infinity,
      alignment: Alignment.center,
      color: AppTokens.syncOfflineBg,
      child: Text(
        'Test mode: no real money moves',
        style: AppTokens.t12bold.copyWith(color: AppTokens.syncOfflineText),
      ),
    );
  }
}

class AppMenuDrawer extends ConsumerWidget {
  const AppMenuDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(localProfileProvider).asData?.value;
    final name = profile?.displayName.isNotEmpty == true
        ? profile!.displayName
        : (profile?.handle ?? 'LBPay Lite');
    final sandbox = profile?.mode != 'live';
    final width = MediaQuery.sizeOf(context).width * .85;
    return Drawer(
      width: width < 320 ? width : 320,
      backgroundColor: AppTokens.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(left: Radius.circular(20)),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: InkWell(
                onTap: () => _go(context, '/account'),
                child: Row(
                  children: [
                    _Initials(name),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTokens.t18bold.copyWith(
                              color: AppTokens.text,
                            ),
                          ),
                          Text(
                            '@${profile?.handle ?? ''}',
                            style: AppTokens.t14.copyWith(
                              color: AppTokens.slate600,
                            ),
                          ),
                          if (profile != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _badge(
                                profile.kycLevel > 0
                                    ? 'Verified'
                                    : 'Not verified',
                                profile.kycLevel > 0
                                    ? AppTokens.emerald50
                                    : AppTokens.charcoal100,
                                profile.kycLevel > 0
                                    ? AppTokens.emerald800
                                    : AppTokens.charcoal700,
                              ),
                            ),
                          if (sandbox)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: _badge(
                                'Test mode',
                                AppTokens.syncOfflineBg,
                                AppTokens.syncOfflineText,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: AppTokens.slate300),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                children: [
                  _heading('MONEY'),
                  _item(context, 'Add money', LucideIcons.plus, '/add-wallet'),
                  _item(
                    context,
                    'Withdraw',
                    LucideIcons.arrowDownToLine,
                    '/add-wallet?tab=1',
                  ),
                  _item(
                    context,
                    'Receive money',
                    LucideIcons.qrCode,
                    '/pay-link',
                  ),
                  _item(
                    context,
                    'Request an amount',
                    LucideIcons.circleDollarSign,
                    '/pay-link?tab=2',
                  ),
                  _heading('SECURITY'),
                  _item(
                    context,
                    'Lock app now',
                    LucideIcons.lock,
                    null,
                    onTap: () {
                      Navigator.of(context).pop();
                      ref.read(appLockProvider.notifier).lockForBackground();
                    },
                  ),
                  _heading('HELP'),
                  _item(
                    context,
                    'Contact support',
                    LucideIcons.messageCircle,
                    null,
                    onTap: () => _contactSupport(context),
                  ),
                  _item(
                    context,
                    'About LBPay Lite',
                    LucideIcons.info,
                    '/about',
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: AppButton(
                      label: 'Log out',
                      variant: AppButtonVariant.outlined,
                      foregroundColor: AppTokens.formError,
                      borderColor: AppTokens.formError,
                      onPressed: () => _logout(context, ref),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'LBPay Lite ${AppConfig.version} (build ${AppConfig.buildNumber})',
                    style: AppTokens.t12.copyWith(color: AppTokens.slate600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heading(String text) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Text(
      text,
      style: AppTokens.t12bold.copyWith(
        color: AppTokens.slate600,
        letterSpacing: .8,
      ),
    ),
  );
  Widget _item(
    BuildContext context,
    String title,
    IconData icon,
    String? route, {
    VoidCallback? onTap,
  }) => Semantics(
    button: true,
    label: title,
    child: InkWell(
      onTap: onTap ?? (route == null ? null : () => _go(context, route)),
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            Icon(icon, size: 22, color: AppTokens.charcoal700),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: AppTokens.body.copyWith(color: AppTokens.text),
              ),
            ),
            const Icon(Icons.chevron_right, color: AppTokens.charcoal500),
          ],
        ),
      ),
    ),
  );

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    Navigator.of(context).pop();
    final confirmed = await AppBottomSheet.show<bool>(
      context,
      children: [
        Text(
          'Log out?',
          style: AppTokens.t20bold.copyWith(color: AppTokens.text),
        ),
        Text(
          'Saved data on this phone will be removed.',
          style: AppTokens.body.copyWith(color: AppTokens.text),
        ),
        AppButton(
          label: 'Log out',
          onPressed: () => Navigator.of(context).pop(true),
        ),
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
    if (confirmed == true && context.mounted) {
      await ref.read(appLockProvider.notifier).logout();
    }
  }

  void _go(BuildContext context, String route) {
    final uri = Uri.parse(route);
    Navigator.of(context).pop();
    if (uri.path == '/about') {
      AppBottomSheet.show<void>(
        context,
        children: [
          Text(
            'About LBPay Lite',
            style: AppTokens.t20bold.copyWith(color: AppTokens.text),
          ),
          Text(
            'LBPay is not a bank. Mobile Money payments run on the MTN and Orange networks through our payment processing partner.',
            style: AppTokens.body.copyWith(color: AppTokens.text),
          ),
        ],
      );
    } else {
      Navigator.of(context).pushNamed(
        uri.path,
        arguments: uri.queryParameters['tab'] == null
            ? null
            : int.parse(uri.queryParameters['tab']!),
      );
    }
  }

  Future<void> _contactSupport(BuildContext context) async {
    Navigator.of(context).pop();
    final digits = AppConfig.supportWhatsApp.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Support contact is not configured.')),
      );
      return;
    }
    await launchUrl(
      Uri.parse('https://wa.me/$digits'),
      mode: LaunchMode.externalApplication,
    );
  }

  Widget _badge(String label, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(label, style: AppTokens.t12bold.copyWith(color: fg)),
  );
}

class _Initials extends StatelessWidget {
  const _Initials(this.name);
  final String name;
  @override
  Widget build(BuildContext context) {
    final parts = name.trim().split(RegExp(r'\s+'));
    final initials = parts
        .take(2)
        .map((part) => part.isEmpty ? '' : part[0].toUpperCase())
        .join();
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppTokens.primary,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: AppTokens.t18bold.copyWith(color: AppTokens.background),
      ),
    );
  }
}
