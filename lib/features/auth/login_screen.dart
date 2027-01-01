import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../data/remote/api_client.dart';
import '../../data/repositories/repository_providers.dart';
import '../pin/secure_pin_store.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/money_form_widgets.dart';
import '../../startup/startup_state.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_busy || _email.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await ref.read(apiClientProvider).postPublic(
        '/v1/auth/login',
        {'email': _email.text.trim(), 'password': _password.text},
      );
      final token = response['token'];
      if (token is! String || token.isEmpty) {
        throw const ApiException(
          0,
          'RESPONSE_INVALID',
          'The server did not return a sign-in token.',
          retryable: true,
        );
      }
      await ref
          .read(secureStorageProvider)
          .write(key: 'auth_token', value: token);
      await ref.read(securePreferencesProvider).write(accountSeenKey, 'true');
      ref.read(startupRoutingProvider.notifier).markComplete();
      ref.invalidate(authTokenProvider);
      if (mounted) {
        Navigator.of(context).pushNamedAndRemoveUntil('/app', (_) => false);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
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
              mainAxisSize: MainAxisSize.min,
              children: [
                const AppBrandHeader(),
                const SizedBox(height: AppTokens.formBlockGap),
                MoneyTextField(
                  label: 'Email',
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: AppTokens.formBlockGap),
                MoneyTextField(
                  label: 'Password',
                  controller: _password,
                  obscureText: true,
                  onChanged: (_) => setState(() {}),
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppTokens.formBlockGap),
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: AppTokens.t12.copyWith(color: AppTokens.formError),
                  ),
                ],
                const SizedBox(height: AppTokens.formBlockGap),
                AppButton(
                  label: _busy ? 'Signing in…' : 'Sign in',
                  onPressed:
                      !_busy &&
                          _email.text.trim().isNotEmpty &&
                          _password.text.isNotEmpty
                      ? _login
                      : null,
                ),
                const SizedBox(height: AppTokens.formBlockGap),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        "Don't have an account?",
                        style: AppTokens.t14.copyWith(
                          color: AppTokens.slate600,
                        ),
                      ),
                      AppButton(
                        label: 'Register',
                        variant: AppButtonVariant.text,
                        semanticLabel: 'Register for a new account',
                        onPressed: () =>
                            Navigator.of(context).pushNamed('/register'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
