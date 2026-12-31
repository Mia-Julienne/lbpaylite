import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../data/repositories/profile_repository.dart';
import '../../data/repositories/repository_providers.dart';
import '../../features/pin/app_lock_controller.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_button.dart';
import '../../widgets/detail_top_bar.dart';
import '../../widgets/state_panel.dart';

class AccountScreen extends ConsumerWidget {
  const AccountScreen({this.onModalVisibilityChanged, super.key});

  final ValueChanged<bool>? onModalVisibilityChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileState = ref.watch(localProfileProvider);
    final lock = ref.watch(appLockProvider);
    final profile = profileState.asData?.value;
    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: 'Account',
        onBack: () {},
        showBackButton: false,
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
          title: hasError ? 'Can’t load account' : 'Account not synced yet',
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
        const SizedBox(height: AppTokens.accountDetailGap),
        _detailsCard(profile),
        const SizedBox(height: AppTokens.accountDetailGap),
        _securityCard(ref, lock),
        const SizedBox(height: AppTokens.accountDetailGap),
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
        _detail('Verification level', 'Level ${profile.kycLevel}'),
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

  Widget _securityCard(WidgetRef ref, AppLockState lock) => Container(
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
      ],
    ),
  );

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
