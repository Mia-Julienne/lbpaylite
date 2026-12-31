import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';

enum SyncMode { online, offline, hidden }

class SyncPill extends StatelessWidget {
  const SyncPill({
    required this.mode,
    this.savedAtLabel,
    this.offlineSavedAtLabel,
    this.recentlySynced = false,
    super.key,
  });

  final SyncMode mode;
  final String? savedAtLabel;
  final String? offlineSavedAtLabel;
  final bool recentlySynced;

  @override
  Widget build(BuildContext context) {
    if (mode == SyncMode.hidden) return const SizedBox.shrink();

    final isOnline = mode == SyncMode.online;
    final foreground = isOnline
        ? AppTokens.emerald800
        : AppTokens.syncOfflineText;
    final background = isOnline
        ? AppTokens.syncOnlineBg
        : AppTokens.syncOfflineBg;
    final label = isOnline
        ? recentlySynced
              ? 'Synced just now'
              : savedAtLabel == null
              ? 'Not synced yet'
              : 'Synced $savedAtLabel'
        : 'Offline \u2022 Saved ${offlineSavedAtLabel ?? savedAtLabel ?? 'unknown time'}';

    return Semantics(
      label: label,
      child: ExcludeSemantics(
        child: Container(
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(AppTokens.syncPillRadius),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.syncPillHorizontalPadding,
            vertical: AppTokens.syncPillVerticalPadding,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isOnline)
                Container(
                  width: AppTokens.syncDotSize,
                  height: AppTokens.syncDotSize,
                  decoration: const BoxDecoration(
                    color: AppTokens.primary,
                    shape: BoxShape.circle,
                  ),
                )
              else
                Icon(
                  LucideIcons.triangleAlert,
                  size: AppTokens.syncAlertIconSize,
                  color: foreground,
                ),
              SizedBox(width: AppTokens.gap6),
              Text(label, style: AppTokens.t12bold.copyWith(color: foreground)),
            ],
          ),
        ),
      ),
    );
  }
}
