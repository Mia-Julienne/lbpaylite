import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_navigation.dart';
import '../../core/tokens.dart';
import '../../data/remote/api_client.dart';
import '../../data/repositories/repository_providers.dart';
import '../pin/secure_pin_store.dart';
import '../pin/app_lock_controller.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_brand.dart';
import '../../widgets/money_form_widgets.dart';
import '../../widgets/pin_entry_sheet.dart';
import '../../startup/startup_state.dart';

enum _RegistrationStage { details, verifyEmail, createPin }

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({
    this.resumeEmail,
    this.resumeSignupToken,
    this.resumeEmailVerified = false,
    super.key,
  });

  final String? resumeEmail;
  final String? resumeSignupToken;
  final bool resumeEmailVerified;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();
  _RegistrationStage _stage = _RegistrationStage.details;
  String? _signupToken;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _email.text = widget.resumeEmail ?? '';
    _signupToken = widget.resumeSignupToken;
    if (_signupToken != null) {
      _stage = widget.resumeEmailVerified
          ? _RegistrationStage.createPin
          : _RegistrationStage.verifyEmail;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  String? _validateDetails() {
    if (_name.text.trim().isEmpty) return 'Enter your name.';
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim())) {
      return 'Enter a valid email address.';
    }
    if (_normalizedPhone == null) {
      return 'Enter a Cameroon number with 9 digits, optionally starting with 237.';
    }
    if (_password.text.length < 10) {
      return 'Password must be at least 10 characters.';
    }
    return null;
  }

  String? get _normalizedPhone {
    final digits = _phone.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 9) return '237$digits';
    if (digits.length == 12 && digits.startsWith('237')) return digits;
    return null;
  }

  Future<void> _signup() async {
    if (_busy) return;
    final validationError = _validateDetails();
    if (validationError != null) {
      setState(() => _error = validationError);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response = await ref.read(apiClientProvider).postPublic(
        '/v1/auth/signup',
        {
          'display_name': _name.text.trim(),
          'email': _email.text.trim(),
          'phone': _normalizedPhone,
          'password': _password.text,
        },
      );
      final token = response['signup_token'];
      if (token is! String || token.isEmpty) {
        throw const ApiException(
          0,
          'RESPONSE_INVALID',
          'The server did not start account verification.',
          retryable: true,
        );
      }
      final preferences = ref.read(securePreferencesProvider);
      await preferences.write(accountSeenKey, 'true');
      await preferences.write(signupTokenKey, token);
      await preferences.write(signupEmailKey, _email.text.trim());
      await preferences.write(signupEmailVerifiedKey, 'false');
      if (!mounted) return;
      setState(() {
        _signupToken = token;
        _stage = _RegistrationStage.verifyEmail;
      });
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verifyEmail() async {
    if (_busy) return;
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      setState(() => _error = 'Enter the 6-digit code from your email.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).postPublic('/v1/auth/verify-email', {
        'email': _email.text.trim(),
        'code': code,
      });
      await ref
          .read(securePreferencesProvider)
          .write(signupEmailVerifiedKey, 'true');
      if (mounted) {
        setState(() => _stage = _RegistrationStage.createPin);
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPinSetup() async {
    final signupToken = _signupToken;
    if (_busy || signupToken == null || !mounted) return;
    await showPinSetupSheet(
      context,
      onSubmit: (pin) async {
        setState(() {
          _busy = true;
          _error = null;
        });
        try {
          final api = ref.read(apiClientProvider);
          await api.postWithBearerToken('/v1/auth/set-pin', {
            'pin': pin,
          }, bearerToken: signupToken);
          final preferences = ref.read(securePreferencesProvider);
          await preferences.write(accountSeenKey, 'true');
          await preferences.delete(signupTokenKey);
          await preferences.delete(signupEmailKey);
          await preferences.delete(signupEmailVerifiedKey);
          if (_password.text.isEmpty) {
            await ref.read(localPinStoreProvider).savePin(pin);
            if (!mounted) return;
            Navigator.of(context).pop();
            Navigator.of(context)
                .pushNamedAndRemoveUntil('/login', (_) => false);
            return;
          }
          final loginResponse = await api.postPublic('/v1/auth/login', {
            'email': _email.text.trim(),
            'password': _password.text,
          });
          final accessToken = loginResponse['token'];
          if (accessToken is! String || accessToken.isEmpty) {
            throw const ApiException(
              0,
              'RESPONSE_INVALID',
              'Your PIN was saved, but the sign-in response was incomplete. Sign in to continue.',
              retryable: true,
            );
          }
          await ref.read(appLockProvider.notifier).localPinCreated(pin);
          await ref
              .read(secureStorageProvider)
              .write(key: 'auth_token', value: accessToken);
          ref.read(startupRoutingProvider.notifier).markComplete();
          if (!mounted) return;
          Navigator.of(context).pop();
          Navigator.of(context).pushNamedAndRemoveUntil('/app', (_) => false);
          ref.invalidate(authTokenProvider);
        } on ApiException catch (error) {
          if (mounted) setState(() => _error = error.message);
        } finally {
          if (mounted) setState(() => _busy = false);
        }
      },
    );
  }

  void _returnToSignIn() {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      appNavigatorKey.currentState?.pushNamedAndRemoveUntil('/', (_) => false);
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
                const SizedBox(height: AppTokens.gap8),
                Text(
                  switch (_stage) {
                    _RegistrationStage.details => 'Create your account',
                    _RegistrationStage.verifyEmail => 'Verify your email',
                    _RegistrationStage.createPin => 'Secure your account',
                  },
                  textAlign: TextAlign.center,
                  style: AppTokens.t20medium.copyWith(color: AppTokens.text),
                ),
                const SizedBox(height: AppTokens.formBlockGap),
                if (_stage == _RegistrationStage.details) ..._detailsFields(),
                if (_stage == _RegistrationStage.verifyEmail)
                  ..._verificationFields(),
                if (_stage == _RegistrationStage.createPin) ..._pinFields(),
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
                  label: _primaryLabel,
                  onPressed: _busy ? null : _primaryAction,
                ),
                const SizedBox(height: AppTokens.formBlockGap),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Already have an account?',
                        style: AppTokens.t14.copyWith(
                          color: AppTokens.slate600,
                        ),
                      ),
                      AppButton(
                        label: 'Log in',
                        variant: AppButtonVariant.text,
                        semanticLabel: 'Sign in to an existing account',
                        onPressed: _returnToSignIn,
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

  String get _primaryLabel => switch (_stage) {
    _RegistrationStage.details =>
      _busy ? 'Creating account...' : 'Create account',
    _RegistrationStage.verifyEmail =>
      _busy ? 'Checking code...' : 'Verify email',
    _RegistrationStage.createPin =>
      _busy ? 'Please wait...' : 'Create your PIN',
  };

  Future<void> Function() get _primaryAction => switch (_stage) {
    _RegistrationStage.details => _signup,
    _RegistrationStage.verifyEmail => _verifyEmail,
    _RegistrationStage.createPin => _openPinSetup,
  };

  List<Widget> _detailsFields() => [
    MoneyTextField(
      label: 'Full name',
      controller: _name,
      textCapitalization: TextCapitalization.words,
      onChanged: (_) => _clearValidationError(),
    ),
    const SizedBox(height: AppTokens.formBlockGap),
    MoneyTextField(
      label: 'Email',
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      onChanged: (_) => _clearValidationError(),
    ),
    const SizedBox(height: AppTokens.formBlockGap),
    MoneyTextField(
      label: 'Phone number',
      hint: '237 6XX XXX XXX',
      helper: 'Use 9 digits, with or without the 237 country code.',
      controller: _phone,
      keyboardType: TextInputType.phone,
      onChanged: (_) => _clearValidationError(),
    ),
    const SizedBox(height: AppTokens.formBlockGap),
    MoneyTextField(
      label: 'Password',
      helper: 'At least 10 characters.',
      controller: _password,
      keyboardType: TextInputType.visiblePassword,
      obscureText: true,
      onChanged: (_) => _clearValidationError(),
    ),
  ];

  List<Widget> _verificationFields() => [
    Text(
      'Enter the 6-digit code sent to ${_email.text.trim()}. It expires in 10 minutes.',
      textAlign: TextAlign.center,
      style: AppTokens.body.copyWith(color: AppTokens.slate600),
    ),
    const SizedBox(height: AppTokens.formBlockGap),
    MoneyTextField(
      label: 'Verification code',
      hint: '6-digit code',
      controller: _code,
      keyboardType: TextInputType.number,
      onChanged: (_) => _clearValidationError(),
    ),
  ];

  List<Widget> _pinFields() => [
    Text(
      'Your email is verified. Create a 4-digit PIN to protect payments.',
      textAlign: TextAlign.center,
      style: AppTokens.body.copyWith(color: AppTokens.slate600),
    ),
  ];

  void _clearValidationError() {
    if (_error != null) setState(() => _error = null);
  }
}
