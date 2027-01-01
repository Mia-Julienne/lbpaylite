import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../data/remote/api_client.dart';
import '../../data/repositories/repository_providers.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/pin_pad.dart';
import 'app_lock_controller.dart';

class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({super.key});

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  final _controller = PinPadController();
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _verifyAndSave(String pin) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await ref.read(apiClientProvider).post('/v1/pin/verify', {'pin': pin});
      await ref.read(appLockProvider.notifier).localPinCreated(pin);
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/app', (_) => false);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Could not verify your PIN. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppTokens.screenHorizontalPadding),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppTokens.screenMaxWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const AppBrandHeader(),
                const SizedBox(height: AppTokens.sectionGapLarge),
                Text(
                  'Create your 4-digit PIN',
                  textAlign: TextAlign.center,
                  style: AppTokens.pinTitle.copyWith(color: AppTokens.text),
                ),
                const SizedBox(height: AppTokens.gap8),
                Text(
                  'Confirm your PIN to unlock this phone.',
                  textAlign: TextAlign.center,
                  style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
                ),
                const SizedBox(height: AppTokens.sectionGapLarge),
                PinPad(
                  controller: _controller,
                  enabled: !_busy,
                  onSubmit: _verifyAndSave,
                ),
                if (_message != null) ...[
                  const SizedBox(height: AppTokens.gap16),
                  Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: AppTokens.t12.copyWith(color: AppTokens.formError),
                  ),
                ],
                if (_busy) ...[
                  const SizedBox(height: AppTokens.gap12),
                  const Center(child: CircularProgressIndicator()),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
