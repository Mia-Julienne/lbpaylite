import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import 'sync_pill.dart';

class HomeTopBar extends StatelessWidget implements PreferredSizeWidget {
  const HomeTopBar({
    this.syncMode = SyncMode.online,
    this.savedAtLabel,
    this.offlineSavedAtLabel,
    this.recentlySynced = false,
    this.onMenu,
    super.key,
  });

  final SyncMode syncMode;
  final String? savedAtLabel;
  final String? offlineSavedAtLabel;
  final bool recentlySynced;
  final VoidCallback? onMenu;

  @override
  Size get preferredSize => const Size.fromHeight(AppTokens.homeTopBarHeight);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppTokens.homeTopBarHeight,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppTokens.background,
          boxShadow: [
            BoxShadow(
              color: AppTokens.topBarShadowColor,
              offset: AppTokens.topBarShadowOffset,
              blurRadius: AppTokens.topBarShadowBlur,
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.topBarHorizontalPadding,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Image.asset(
                    'assets/branding/lbpay_lite_logo.png',
                    width: AppTokens.homeLogoWidth,
                    height: AppTokens.homeLogoHeight,
                    fit: BoxFit.contain,
                    alignment: Alignment.centerLeft,
                    semanticLabel: 'LBPay Lite',
                  ),
                ),
              ),
              SyncPill(
                mode: syncMode,
                savedAtLabel: savedAtLabel,
                offlineSavedAtLabel: offlineSavedAtLabel,
                recentlySynced: recentlySynced,
              ),
              if (onMenu != null) ...[
                SizedBox(width: AppTokens.gap6),
                Semantics(
                  button: true,
                  label: 'Open menu',
                  child: IconButton(
                    onPressed: onMenu,
                    icon: const Icon(Icons.menu, size: 24),
                    color: AppTokens.charcoal700,
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
