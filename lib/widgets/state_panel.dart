import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import 'app_button.dart';

enum StatePanelKind { offline, empty, error }

class StatePanel extends StatelessWidget {
  const StatePanel({
    required this.kind,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
    this.compact = false,
    this.padding,
    super.key,
  });

  final StatePanelKind kind;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;
  final bool compact;
  final EdgeInsets? padding;

  Color get _badgeColor => switch (kind) {
    StatePanelKind.offline => AppTokens.panelOfflineBg,
    StatePanelKind.empty => AppTokens.panelEmptyBg,
    StatePanelKind.error => AppTokens.panelErrorBg,
  };

  IconData get _icon => switch (kind) {
    StatePanelKind.offline => LucideIcons.wifiOff,
    StatePanelKind.empty => LucideIcons.inbox,
    StatePanelKind.error => LucideIcons.circleAlert,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppTokens.background,
        borderRadius: BorderRadius.circular(AppTokens.statePanelRadius),
      ),
      padding:
          padding ??
          EdgeInsets.all(
            compact
                ? AppTokens.statePanelCompactPadding
                : AppTokens.statePanelPadding,
          ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: AppTokens.statePanelBadgeSize,
                height: AppTokens.statePanelBadgeSize,
                decoration: BoxDecoration(
                  color: _badgeColor,
                  borderRadius: BorderRadius.circular(
                    AppTokens.statePanelBadgeRadius,
                  ),
                ),
                alignment: Alignment.center,
                child: Icon(
                  _icon,
                  size: AppTokens.statePanelIconSize,
                  color: AppTokens.text,
                ),
              ),
              SizedBox(height: AppTokens.gap16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: (compact ? AppTokens.t28bold : AppTokens.t32bold)
                    .copyWith(color: AppTokens.text),
              ),
              SizedBox(height: AppTokens.gap16),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.statePanelMessageHorizontalPadding,
                ),
                child: Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTokens.body.copyWith(color: AppTokens.text),
                ),
              ),
            ],
          ),
          SizedBox(height: AppTokens.gap32),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              label: actionLabel,
              variant: AppButtonVariant.text,
              onPressed: onAction,
            ),
          ),
        ],
      ),
    );
  }
}
