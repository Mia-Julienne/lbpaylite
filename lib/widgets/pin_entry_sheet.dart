import 'dart:async';

import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import 'app_bottom_sheet.dart';

/// Holds only digit codes while the keypad is open. The sheet displays a count,
/// never a PIN string; [takePin] clears the digits before returning the value.
class PinEntryController {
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

Future<void> showPinEntrySheet(
  BuildContext context, {
  required FutureOr<void> Function(String pin) onSubmit,
  String title = 'Enter your 4-digit PIN',
}) async {
  final controller = PinEntryController();
  try {
    await AppBottomSheet.show<void>(
      context,
      isScrollControlled: true,
      children: [
        PinEntrySheet(
          controller: controller,
          title: title,
          onSubmit: onSubmit,
        ),
      ],
    );
  } finally {
    controller.dispose();
  }
}

Future<void> showPinSetupSheet(
  BuildContext context, {
  required FutureOr<void> Function(String pin) onSubmit,
}) => showPinEntrySheet(
  context,
  title: 'Create your 4-digit PIN',
  onSubmit: onSubmit,
);

class PinEntrySheet extends StatelessWidget {
  const PinEntrySheet({
    required this.controller,
    required this.onSubmit,
    this.title = 'Enter your 4-digit PIN',
    super.key,
  });

  final PinEntryController controller;
  final String title;
  final FutureOr<void> Function(String pin) onSubmit;

  Future<void> _submit() async {
    var pin = controller.takePin();
    if (pin == null) return;
    try {
      await onSubmit(pin);
    } finally {
      // The controller is already empty before control reaches the caller.
      // Drop this transient reference as soon as the callback completes.
      pin = '';
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(title, textAlign: TextAlign.center, style: AppTokens.pinTitle.copyWith(color: AppTokens.text)),
      const SizedBox(height: AppTokens.gap8),
      Text(
        'Your PIN is only required when sending.',
        textAlign: TextAlign.center,
        style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
      ),
      const SizedBox(height: AppTokens.gap16),
      ValueListenableBuilder<int>(
        valueListenable: controller.digitCount,
        builder: (context, count, _) => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List<Widget>.generate(4, (index) {
            final filled = index < count;
            return Padding(
              padding: EdgeInsets.only(
                right: index == 3 ? 0 : AppTokens.pinCellGap,
              ),
              child: Container(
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
                    ? Text('–', style: AppTokens.t20bold.copyWith(color: AppTokens.text))
                    : null,
              ),
            );
          }),
        ),
      ),
      const SizedBox(height: AppTokens.gap16),
      for (var row = 0; row < 4; row++) ...[
        if (row > 0) const SizedBox(height: AppTokens.pinKeypadGap),
        _keyRow(context, row),
      ],
    ],
  );

  Widget _keyRow(BuildContext context, int row) {
    if (row < 3) {
      return Row(
        children: List<Widget>.generate(3, (column) {
          final digit = row * 3 + column + 1;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: column == 2 ? 0 : AppTokens.pinKeypadGap,
              ),
              child: _numberKey(digit),
            ),
          );
        }),
      );
    }
    return Row(
      children: [
        Expanded(child: _iconKey(LucideIcons.delete, 'Delete one digit', controller.deleteDigit)),
        const SizedBox(width: AppTokens.pinKeypadGap),
        Expanded(child: _numberKey(0)),
        const SizedBox(width: AppTokens.pinKeypadGap),
        SizedBox(
          width: AppTokens.pinSubmitWidth,
          height: AppTokens.pinKeyHeight,
          child: ValueListenableBuilder<int>(
            valueListenable: controller.digitCount,
            builder: (context, count, _) {
              final enabled = count == 4;
              return Semantics(
                button: true,
                enabled: enabled,
                label: 'Submit PIN',
                child: Opacity(
                  opacity: enabled ? 1 : AppTokens.pinSubmitOpacityDisabled,
                  child: Material(
                    color: AppTokens.primary,
                    borderRadius: BorderRadius.circular(AppTokens.pinSubmitRadius),
                    child: InkWell(
                      onTap: enabled ? _submit : null,
                      borderRadius: BorderRadius.circular(AppTokens.pinSubmitRadius),
                      child: const Center(
                        child: Icon(LucideIcons.arrowRight, size: AppTokens.appButtonIconSize, color: AppTokens.emerald50),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _numberKey(int digit) => Semantics(
    button: true,
    label: 'Digit $digit',
    child: Material(
      color: AppTokens.charcoal100,
      borderRadius: BorderRadius.circular(AppTokens.pinKeyRadius),
      child: InkWell(
        onTap: () => controller.addDigit(digit),
        borderRadius: BorderRadius.circular(AppTokens.pinKeyRadius),
        child: SizedBox(
          height: AppTokens.pinKeyHeight,
          child: Center(
            child: Text('$digit', style: AppTokens.action.copyWith(color: AppTokens.text)),
          ),
        ),
      ),
    ),
  );

  Widget _iconKey(IconData icon, String label, VoidCallback onTap) => Semantics(
    button: true,
    label: label,
    child: Material(
      color: AppTokens.charcoal100,
      borderRadius: BorderRadius.circular(AppTokens.pinKeyRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.pinKeyRadius),
        child: SizedBox(
          height: AppTokens.pinKeyHeight,
          child: Center(child: Icon(icon, size: AppTokens.appButtonIconSize, color: AppTokens.text)),
        ),
      ),
    ),
  );
}
