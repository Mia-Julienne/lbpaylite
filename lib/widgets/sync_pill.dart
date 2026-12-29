import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';

enum SyncMode { online, offline, hidden }

class SyncPill extends StatelessWidget {
  const SyncPill({
    required this.mode,
    this.savedAtLabel = '10:15 AM',
    super.key,
  });

  final SyncMode mode;
  final String savedAtLabel;

  @override
  Widget build(BuildContext context) {
    if (mode == SyncMode.hidden) return const SizedBox.shrink();

    final isOnline = mode == SyncMode.online;
    final foreground = isOnline ? AppTokens.emerald800 : AppTokens.syncOfflineText;
    final background = isOnline
        ? AppTokens.syncOnlineBg
        : AppTokens.syncOfflineBg;
    final label = isOnline ? 'Synced just now' : 'Offline • Saved $savedAtLabel';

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
              Text(
                label,
                style: AppTokens.t12bold.copyWith(color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
