import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import 'app_bottom_sheet.dart';
import 'pin_pad.dart';

Future<void> showPinEntrySheet(
  BuildContext context, {
  required FutureOr<void> Function(String pin) onSubmit,
  String title = 'Enter your 4-digit PIN',
}) async {
  final controller = PinPadController();
  try {
    await AppBottomSheet.show<void>(
      context,
      isScrollControlled: true,
      children: [
        PinEntrySheet(controller: controller, title: title, onSubmit: onSubmit),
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

  final PinPadController controller;
  final String title;
  final FutureOr<void> Function(String pin) onSubmit;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        title,
        textAlign: TextAlign.center,
        style: AppTokens.pinTitle.copyWith(color: AppTokens.text),
      ),
      const SizedBox(height: AppTokens.gap8),
      Text(
        'Your PIN is only required when sending.',
        textAlign: TextAlign.center,
        style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
      ),
      const SizedBox(height: AppTokens.gap16),
      PinPad(controller: controller, onSubmit: onSubmit),
    ],
  );
}
