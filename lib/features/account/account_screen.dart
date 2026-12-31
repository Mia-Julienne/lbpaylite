import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repositories/repository_providers.dart';
import '../../features/pin/app_lock_controller.dart';
import '../../data/remote/api_client.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_button.dart';
import '../../widgets/detail_top_bar.dart';
import '../../widgets/state_panel.dart';
import '../../widgets/app_menu_drawer.dart';
import '../../widgets/pin_entry_sheet.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({this.onModalVisibilityChanged, super.key});

  final ValueChanged<bool>? onModalVisibilityChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scaffoldKey = GlobalKey<ScaffoldState>();
    final profileState = ref.watch(localProfileProvider);
    final lock = ref.watch(appLockProvider);
    final profile = profileState.asData?.value;
    return Scaffold(
      key: scaffoldKey,
      endDrawer: const AppMenuDrawer(),
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: 'Account',
        onBack: () {},
        showBackButton: false,
        showMenuButton: true,
        onMenu: () => scaffoldKey.currentState?.openEndDrawer(),
      ),
      body: profileState.isLoading && profile == null
          ? const SizedBox.shrink()
          : profileState.hasError || profile == null
          ? _profilePanel(context, ref, profileState.hasError)
          : _accountBody(context, ref, profile, lock),
    );
  }

  Widget _profilePanel(BuildContext context, WidgetRef ref, bool hasError) =>
      Padding(
        padding: const EdgeInsets.all(AppTokens.screenHorizontalPadding),
        child: StatePanel(
          kind: hasError ? StatePanelKind.error : StatePanelKind.empty,
          title: hasError ? 'Canâ€™t load account' : 'Account not synced yet',
          message: hasError
              ? 'Try again to load your account details.'
              : 'Your account details will appear after a sync.',
          actionLabel: 'Sync now',
          onAction: () async {
            try {
              await ref.read(syncEngineProvider).sync();
            } catch (_) {
              ref.invalidate(localProfileProvider);
            }
          },
        ),
      );

  Widget _accountBody(
    BuildContext context,
    WidgetRef ref,
    LocalProfile profile,
    AppLockState lock,
  ) => SingleChildScrollView(
    padding: const EdgeInsets.all(AppTokens.screenHorizontalPadding),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _headerCard(profile),
        const SizedBox(height: 24),
        _groupHeading('PROFILE'),
        const SizedBox(height: 12),
        _detailsCard(profile),
        const SizedBox(height: 24),
        _groupHeading('VERIFICATION'),
        const SizedBox(height: 12),
        _infoCard(
          'Level ${profile.kycLevel}',
          'Higher verification unlocks higher daily limits.',
        ),
        const SizedBox(height: 24),
        _groupHeading('SECURITY'),
        const SizedBox(height: 12),
        _securityCard(context, ref, lock),
        const SizedBox(height: 24),
        _groupHeading('HELP'),
        const SizedBox(height: 12),
        _infoCard('Contact support', 'Open WhatsApp support'),
        const SizedBox(height: 8),
        _infoCard(
          'About LBPay Lite',
          'LBPay is not a bank. Mobile Money payments run on the MTN and Orange networks through our payment processing partner.',
        ),
        const SizedBox(height: 24),
        AppButton(
          label: 'Log out',
          variant: AppButtonVariant.outlined,
          leadingIcon: LucideIcons.logOut,
          foregroundColor: AppTokens.formError,
          borderColor: AppTokens.formError,
          semanticLabel: 'Log out of LBPay Lite',
          onPressed: () => _confirmLogout(context, ref),
        ),
      ],
    ),
  );

  Widget _groupHeading(String label) => Text(
    label,
    style: AppTokens.t12bold.copyWith(
      color: AppTokens.slate600,
      letterSpacing: .8,
    ),
  );

  Widget _infoCard(String title, String line) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppTokens.background,
      border: Border.all(color: AppTokens.slate300),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTokens.t16medium.copyWith(color: AppTokens.text)),
        const SizedBox(height: 4),
        Text(line, style: AppTokens.t12.copyWith(color: AppTokens.slate600)),
      ],
    ),
  );

  Widget _headerCard(LocalProfile profile) {
    final name = profile.displayName.isEmpty
        ? profile.handle
        : profile.displayName;
    return Container(
      padding: const EdgeInsets.all(AppTokens.accountCardPadding),
      decoration: BoxDecoration(
        color: AppTokens.charcoal50,
        borderRadius: BorderRadius.circular(AppTokens.accountCardRadius),
      ),
      child: Row(
        children: [
          Container(
            width: AppTokens.accountAvatarSize,
            height: AppTokens.accountAvatarSize,
            decoration: const BoxDecoration(
              color: AppTokens.primary,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              _initials(name),
              style: AppTokens.accountAvatarText.copyWith(
                color: AppTokens.background,
              ),
            ),
          ),
          const SizedBox(width: AppTokens.accountDetailGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: AppTokens.accountNameText.copyWith(
                    color: AppTokens.text,
                  ),
                ),
                Text(
                  '@${profile.handle}',
                  style: AppTokens.t14.copyWith(color: AppTokens.slate600),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: profile.kycLevel > 0
                        ? AppTokens.emerald50
                        : AppTokens.charcoal100,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    profile.kycLevel > 0 ? 'Verified' : 'Not verified',
                    style: AppTokens.t12bold.copyWith(
                      color: profile.kycLevel > 0
                          ? AppTokens.emerald800
                          : AppTokens.charcoal700,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _detailsCard(LocalProfile profile) => Container(
    padding: const EdgeInsets.all(AppTokens.accountCardPadding),
    decoration: BoxDecoration(
      color: AppTokens.background,
      border: Border.all(
        color: AppTokens.slate300,
        width: AppTokens.accountBorderWidth,
      ),
      borderRadius: BorderRadius.circular(AppTokens.accountCardRadius),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _detail('Full name', profile.displayName),
        _detail('Email', profile.email),
        _detail('Phone number', formatCameroonPhone(profile.phone)),
        _detail('Username', '@${profile.handle}'),
        _detail(
          'Member since',
          DateFormat('d MMM yyyy').format(profile.createdAt),
        ),
      ],
    ),
  );

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: AppTokens.accountDetailGap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppTokens.t12.copyWith(color: AppTokens.slate600)),
        const SizedBox(height: AppTokens.accountRowGap),
        Text(value, style: AppTokens.body.copyWith(color: AppTokens.text)),
      ],
    ),
  );

  Widget _securityCard(
    BuildContext context,
    WidgetRef ref,
    AppLockState lock,
  ) => Container(
    padding: const EdgeInsets.all(AppTokens.accountCardPadding),
    decoration: BoxDecoration(
      color: AppTokens.background,
      border: Border.all(
        color: AppTokens.slate300,
        width: AppTokens.accountBorderWidth,
      ),
      borderRadius: BorderRadius.circular(AppTokens.accountCardRadius),
    ),
    child: Column(
      children: [
        if (lock.biometricAvailable)
          Semantics(
            label: 'Unlock with fingerprint or face',
            child: SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Unlock with fingerprint or face',
                style: AppTokens.t14medium.copyWith(color: AppTokens.text),
              ),
              value: lock.biometricEnabled,
              activeThumbColor: AppTokens.primary,
              onChanged: (enabled) async {
                final controller = ref.read(appLockProvider.notifier);
                if (enabled) {
                  await controller.enableBiometrics();
                } else {
                  await controller.disableBiometrics();
                }
              },
            ),
          ),
        Semantics(
          button: true,
          label: 'Lock app now',
          child: Material(
            color: AppTokens.transparent,
            child: InkWell(
              onTap: () =>
                  ref.read(appLockProvider.notifier).lockForBackground(),
              child: SizedBox(
                height: AppTokens.appButtonHeight,
                child: Row(
                  children: [
                    const Icon(
                      LucideIcons.lock,
                      size: AppTokens.appButtonIconSize,
                      color: AppTokens.text,
                    ),
                    const SizedBox(width: AppTokens.gap10),
                    Text(
                      'Lock app now',
                      style: AppTokens.t14medium.copyWith(
                        color: AppTokens.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Semantics(
          button: true,
          label: 'Change PIN',
          child: InkWell(
            onTap: () => _changePin(context, ref),
            child: SizedBox(
              height: 48,
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.keyRound,
                    size: 20,
                    color: AppTokens.text,
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Change PIN',
                    style: AppTokens.t14medium.copyWith(color: AppTokens.text),
                  ),
                  const Spacer(),
                  const Icon(Icons.chevron_right, color: AppTokens.charcoal500),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _changePin(BuildContext context, WidgetRef ref) async {
    String? current;
    String? firstNew;
    try {
      await showPinEntrySheet(
        context,
        title: 'Enter your current PIN',
        onSubmit: (pin) {
          current = pin;
          Navigator.of(context).pop();
        },
      );
      if (!context.mounted || current == null) return;
      await showPinEntrySheet(
        context,
        title: 'Create your new PIN',
        onSubmit: (pin) {
          firstNew = pin;
          Navigator.of(context).pop();
        },
      );
      if (!context.mounted || firstNew == null) return;
      await showPinEntrySheet(
        context,
        title: 'Confirm your new PIN',
        onSubmit: (pin) async {
          if (pin != firstNew) {
            Navigator.of(context).pop();
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('The PINs did not match. Try again.'),
              ),
            );
            return;
          }
          await ref.read(apiClientProvider).post('/v1/pin/change', {
            'current_pin': current,
            'new_pin': pin,
          });
          if (!context.mounted) return;
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('PIN changed.')));
        },
      );
    } on ApiException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      current = null;
      firstNew = null;
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final unsent = await ref
        .read(profileRepositoryProvider)
        .unsentChangesCount();
    if (!context.mounted) return;
    final message = unsent > 0
        ? '$unsent changes have not been sent yet and will be lost.'
        : 'You will need internet to sign in again. Saved data on this phone will be removed.';
    onModalVisibilityChanged?.call(false);
    bool? confirmed;
    try {
      confirmed = await AppBottomSheet.show<bool>(
        context,
        children: [
          Text(
            'Log out?',
            textAlign: TextAlign.center,
            style: AppTokens.t20bold.copyWith(color: AppTokens.text),
          ),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTokens.body.copyWith(color: AppTokens.text),
          ),
          AppButton(
            label: 'Log out',
            leadingIcon: LucideIcons.logOut,
            backgroundColor: AppTokens.formError,
            borderColor: AppTokens.formError,
            onPressed: () => Navigator.of(context).pop(true),
          ),
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.text,
            onPressed: () => Navigator.of(context).pop(false),
          ),
        ],
      );
    } finally {
      onModalVisibilityChanged?.call(true);
    }
    if (confirmed == true && context.mounted) {
      await ref.read(appLockProvider.notifier).logout();
    }
  }
}

String _initials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty);
  final values = parts
      .take(2)
      .map((part) => part.characters.first.toUpperCase());
  return values.join();
}

String formatCameroonPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  final local = digits.startsWith('237') ? digits.substring(3) : digits;
  if (local.length != 9) return phone;
  return '+237 ${local.substring(0, 3)} ${local.substring(3, 6)} ${local.substring(6)}';
}
