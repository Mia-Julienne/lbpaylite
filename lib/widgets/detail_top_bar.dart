import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import 'sync_pill.dart';

class DetailTopBar extends StatelessWidget implements PreferredSizeWidget {
  const DetailTopBar({
    required this.title,
    required this.onBack,
    this.showBackButton = true,
    this.divider = false,
    this.leftPadding = AppTokens.topBarHorizontalPadding,
    this.offlineSavedAt,
    this.showMenuButton = false,
    this.onMenu,
    super.key,
  });

  final String title;
  final VoidCallback onBack;
  final bool showBackButton;
  final bool divider;
  final double leftPadding;
  final String? offlineSavedAt;
  final bool showMenuButton;
  final VoidCallback? onMenu;

  @override
  Size get preferredSize => Size.fromHeight(
    AppTokens.detailTopBarHeight +
        (divider ? AppTokens.topBarDividerHeight : 0),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      height: preferredSize.height,
      decoration: BoxDecoration(
        color: AppTokens.background,
        border: divider
            ? const Border(
                bottom: BorderSide(
                  color: AppTokens.slate300,
                  width: AppTokens.topBarDividerHeight,
                ),
              )
            : null,
        boxShadow: divider
            ? null
            : const [
                BoxShadow(
                  color: AppTokens.topBarShadowColor,
                  offset: AppTokens.topBarShadowOffset,
                  blurRadius: AppTokens.topBarShadowBlur,
                ),
              ],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          left: leftPadding,
          right: AppTokens.topBarHorizontalPadding,
          bottom: divider ? AppTokens.topBarDividerHeight : 0,
        ),
        child: Row(
          children: [
            if (showBackButton) ...[
              Semantics(
                button: true,
                label: 'Back',
                child: ExcludeSemantics(
                  child: Material(
                    color: AppTokens.transparent,
                    shape: const CircleBorder(),
                    child: InkWell(
                      onTap: onBack,
                      customBorder: const CircleBorder(),
                      child: SizedBox(
                        width: AppTokens.backTargetSize,
                        height: AppTokens.backTargetSize,
                        child: Icon(
                          LucideIcons.arrowLeft,
                          size: AppTokens.backIconSize,
                          color: AppTokens.text,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SizedBox(width: AppTokens.gap5),
            ],
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTokens.t24bold.copyWith(color: AppTokens.text),
              ),
            ),
            if (offlineSavedAt != null)
              SyncPill(mode: SyncMode.offline, savedAtLabel: offlineSavedAt!),
            if (showMenuButton)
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
        ),
      ),
    );
  }
}
