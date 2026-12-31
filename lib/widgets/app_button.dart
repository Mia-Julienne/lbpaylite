import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';

enum AppButtonVariant { filled, outlined, text }

class AppButton extends StatefulWidget {
  const AppButton({
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.filled,
    this.leadingIcon,
    this.trailingIcon,
    this.foregroundColor,
    this.backgroundColor,
    this.borderColor,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? leadingIcon;
  final IconData? trailingIcon;
  final Color? foregroundColor;
  final Color? backgroundColor;
  final Color? borderColor;
  final String? semanticLabel;

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  var _pressed = false;

  bool get _enabled => widget.onPressed != null;

  Color get _backgroundColor =>
      widget.backgroundColor ??
      switch (widget.variant) {
        AppButtonVariant.filled =>
          _pressed ? AppTokens.emerald800 : AppTokens.primary,
        AppButtonVariant.outlined =>
          _pressed ? AppTokens.emerald50 : AppTokens.background,
        AppButtonVariant.text => AppTokens.transparent,
      };

  Color get _foregroundColor =>
      widget.foregroundColor ??
      switch (widget.variant) {
        AppButtonVariant.filled => AppTokens.emerald50,
        AppButtonVariant.outlined || AppButtonVariant.text => AppTokens.primary,
      };

  void _setPressed(bool pressed) {
    if (_enabled && _pressed != pressed) {
      setState(() => _pressed = pressed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final foreground = _foregroundColor;
    final side = widget.variant == AppButtonVariant.outlined
        ? BorderSide(
            color: widget.borderColor ?? AppTokens.primary,
            width: AppTokens.appButtonBorderWidth,
          )
        : BorderSide.none;

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.semanticLabel ?? widget.label,
      child: ExcludeSemantics(
        child: Opacity(
          opacity: _enabled ? 1 : AppTokens.appButtonDisabledOpacity,
          child: Material(
            color: _backgroundColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTokens.appButtonRadius),
              side: side,
            ),
            child: InkWell(
              onTap: widget.onPressed,
              onTapDown: _enabled ? (_) => _setPressed(true) : null,
              onTapUp: _enabled ? (_) => _setPressed(false) : null,
              onTapCancel: () => _setPressed(false),
              borderRadius: BorderRadius.circular(AppTokens.appButtonRadius),
              splashColor: AppTokens.emerald50,
              highlightColor: AppTokens.buttonPressedHighlight,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppTokens.appButtonHeight,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.appButtonHorizontalPadding,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (widget.leadingIcon != null) ...[
                        Icon(
                          widget.leadingIcon,
                          size: AppTokens.appButtonIconSize,
                          color: foreground,
                        ),
                        SizedBox(width: AppTokens.appButtonGap),
                      ],
                      Text(
                        widget.label,
                        style: AppTokens.action.copyWith(color: foreground),
                      ),
                      if (widget.trailingIcon != null) ...[
                        SizedBox(width: AppTokens.appButtonGap),
                        Icon(
                          widget.trailingIcon,
                          size: AppTokens.appButtonIconSize,
                          color: foreground,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
