import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';

class PinPadController {
  final List<int> _digits = <int>[];
  final ValueNotifier<int> digitCount = ValueNotifier<int>(0);

  bool get canSubmit => _digits.length == 4;

  void addDigit(int digit) {
    if (digit < 0 || digit > 9 || _digits.length >= 4) return;
    _digits.add(digit);
    digitCount.value = _digits.length;
  }

  void deleteDigit() {
    if (_digits.isEmpty) return;
    _digits.removeLast();
    digitCount.value = _digits.length;
  }

  String? takePin() {
    if (!canSubmit) return null;
    final pin = _digits.join();
    _digits.clear();
    digitCount.value = 0;
    return pin;
  }

  void clear() {
    _digits.clear();
    digitCount.value = 0;
  }

  void dispose() {
    clear();
    digitCount.dispose();
  }
}

class PinPad extends StatelessWidget {
  const PinPad({
    required this.controller,
    required this.onSubmit,
    this.enabled = true,
    super.key,
  });

  final PinPadController controller;
  final FutureOr<void> Function(String pin) onSubmit;
  final bool enabled;

  Future<void> _submit() async {
    var pin = controller.takePin();
    if (pin == null || !enabled) return;
    try {
      await onSubmit(pin);
    } finally {
      pin = '';
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      ValueListenableBuilder<int>(
        valueListenable: controller.digitCount,
        builder: (context, count, _) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List<Widget>.generate(4, (index) {
            final filled = index < count;
            return Container(
              width: AppTokens.pinCellSize,
              height: AppTokens.pinCellSize,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                border: Border.all(
                  color: AppTokens.charcoal200,
                  width: AppTokens.pinCellBorderWidth,
                ),
                borderRadius: BorderRadius.circular(AppTokens.pinCellRadius),
              ),
              child: filled
                  ? Text(
                      '\u2013',
                      style: AppTokens.t20bold.copyWith(color: AppTokens.text),
                    )
                  : null,
            );
          }),
        ),
      ),
      const SizedBox(height: AppTokens.gap16),
      LayoutBuilder(
        builder: (context, _) => GridView.builder(
          key: const ValueKey<String>('pin-keypad-grid'),
          padding: EdgeInsets.zero,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 12,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            crossAxisSpacing: AppTokens.pinKeypadGap,
            mainAxisSpacing: AppTokens.pinKeypadGap,
            mainAxisExtent: AppTokens.pinKeyHeight,
          ),
          itemBuilder: (context, index) => _keyForIndex(index),
        ),
      ),
    ],
  );

  Widget _keyForIndex(int index) {
    if (index == 9) {
      return _PinPadKey(
        semanticLabel: 'Delete one digit',
        key: const ValueKey<String>('pin-key-delete'),
        onTap: enabled ? controller.deleteDigit : null,
        child: const Icon(
          LucideIcons.delete,
          size: AppTokens.pinKeyIconSize,
          color: AppTokens.text,
        ),
      );
    }
    if (index == 11) {
      return ValueListenableBuilder<int>(
        valueListenable: controller.digitCount,
        builder: (context, count, _) {
          final canSubmit = enabled && count == 4;
          return _PinPadKey(
            semanticLabel: 'Submit PIN',
            key: const ValueKey<String>('pin-key-submit'),
            disabled: !canSubmit,
            submit: true,
            onTap: canSubmit ? _submit : null,
            child: const Icon(
              LucideIcons.arrowRight,
              size: AppTokens.pinKeyIconSize,
              color: AppTokens.emerald50,
            ),
          );
        },
      );
    }
    final digit = index == 10 ? 0 : index + 1;
    return _PinPadKey(
      semanticLabel: 'Digit $digit',
      key: ValueKey<String>('pin-key-$digit'),
      onTap: enabled ? () => controller.addDigit(digit) : null,
      child: Text(
        '$digit',
        style: AppTokens.pinDigit.copyWith(
          color: AppTokens.text,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _PinPadKey extends StatefulWidget {
  const _PinPadKey({
    required this.semanticLabel,
    required this.child,
    required this.onTap,
    this.disabled = false,
    this.submit = false,
    super.key,
  });

  final String semanticLabel;
  final Widget child;
  final VoidCallback? onTap;
  final bool disabled;
  final bool submit;

  @override
  State<_PinPadKey> createState() => _PinPadKeyState();
}

class _PinPadKeyState extends State<_PinPadKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: widget.onTap != null,
    label: widget.semanticLabel,
    child: SizedBox.expand(
      child: Opacity(
        opacity: widget.disabled ? AppTokens.pinSubmitOpacityDisabled : 1,
        child: Material(
          color: widget.submit && !_pressed
              ? AppTokens.primary
              : _pressed
              ? AppTokens.charcoal200
              : AppTokens.charcoal100,
          borderRadius: BorderRadius.circular(AppTokens.pinKeyRadius),
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (pressed) {
              if (pressed && widget.onTap != null) {
                unawaited(HapticFeedback.selectionClick());
              }
              if (_pressed != pressed) setState(() => _pressed = pressed);
            },
            borderRadius: BorderRadius.circular(AppTokens.pinKeyRadius),
            child: Center(child: widget.child),
          ),
        ),
      ),
    ),
  );
}
