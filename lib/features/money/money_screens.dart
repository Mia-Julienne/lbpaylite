import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../data/remote/api_client.dart';
import '../../data/repositories/money_repository.dart';
import '../../data/repositories/repository_providers.dart';
import '../../widgets/app_button.dart';
import '../../widgets/detail_top_bar.dart';
import '../../widgets/money_form_widgets.dart';
import '../../widgets/pin_entry_sheet.dart';
import '../../widgets/app_menu_drawer.dart';

enum _PayWith { wallet, mtn, orange }

class SendMoneyScreen extends ConsumerStatefulWidget {
  const SendMoneyScreen({this.showBackButton = true, super.key});

  final bool showBackButton;

  @override
  ConsumerState<SendMoneyScreen> createState() => _SendMoneyScreenState();
}

class _SendMoneyScreenState extends ConsumerState<SendMoneyScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _to = TextEditingController();
  final _payerPhone = TextEditingController();
  final _amount = TextEditingController();
  _PayWith _payWith = _PayWith.wallet;
  String? _attemptKey;
  String? _error;
  Timer? _recipientLookupTimer;
  String? _recipientType;
  String? _recipientNetwork;
  bool _lookingUpRecipient = false;
  var _busy = false;

  @override
  void dispose() {
    _to.dispose();
    _payerPhone.dispose();
    _amount.dispose();
    _recipientLookupTimer?.cancel();
    super.dispose();
  }

  int? get _amountValue => int.tryParse(_amount.text.trim());
  bool get _isHandle => _to.text.trim().startsWith('@');
  bool get _isPhone =>
      RegExp(r'^\+?237\d{9}$|^\d{9}$')
          .hasMatch(_to.text.trim().replaceAll(' ', ''));
  int get _fee {
    final value = _amountValue ?? 0;
    if (_payWith == _PayWith.wallet && _recipientType == 'wallet') return 0;
    return MoneyRepository.feeFor(
      value,
      _payWith == _PayWith.wallet ? 250 : 350,
    );
  }

  bool get _valid =>
      (_isHandle && _payWith == _PayWith.wallet || _isPhone) &&
      (_amountValue ?? 0) >= AppTokens.moneyMinimumXaf &&
      (_amountValue ?? 0) <= AppTokens.moneyMaximumXaf &&
      _recipientType != null &&
      _recipientType != 'invalid' &&
      _recipientType != 'unsupported' &&
      _recipientType != 'unknown' &&
      !_lookingUpRecipient &&
      (_payWith == _PayWith.wallet || _payerPhone.text.trim().isNotEmpty);

  String get _receiverType {
    if (_lookingUpRecipient) return 'Checking recipient…';
    if (_recipientType == 'wallet') return 'LBPay wallet';
    if (_recipientNetwork == 'mtn') return 'MTN Mobile Money';
    if (_recipientNetwork == 'orange') return 'Orange Money';
    if (_recipientType == 'unsupported') return 'This network is not supported';
    return _to.text.isEmpty
        ? 'Enter a phone number or @handle'
        : 'Recipient not found';
  }

  void _lookupRecipient(String value) {
    _recipientLookupTimer?.cancel();
    _recipientType = null;
    _recipientNetwork = null;
    final target = value.trim();
    if (target.isEmpty || (!target.startsWith('@') && !_isPhone)) {
      setState(() {});
      return;
    }
    _recipientLookupTimer = Timer(AppTokens.recipientLookupDebounce, () async {
      if (ref.read(connectivityProvider).asData?.value != true) return;
      if (mounted) setState(() => _lookingUpRecipient = true);
      try {
        final result = await ref
            .read(apiClientProvider)
            .get(
              '/v1/recipients/lookup?to=${Uri.encodeQueryComponent(target)}',
            );
        if (!mounted || _to.text.trim() != target) return;
        setState(() {
          _recipientType = result['type'] as String?;
          _recipientNetwork = result['network'] as String?;
        });
      } on ApiException catch (error) {
        if (mounted) setState(() => _error = error.message);
      } finally {
        if (mounted) setState(() => _lookingUpRecipient = false);
      }
    });
  }

  Future<void> _submit() async {
    final online = ref.read(connectivityProvider).asData?.value == true;
    if (!online || !_valid || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _attemptKey ??= await ref
          .read(moneyRepositoryProvider)
          .createAttempt(
            kind: MoneyKind.transfer,
            amountXaf: _amountValue!,
            counterparty: _to.text.trim(),
            payload: {
              'to': _to.text.trim(),
              'amount': _amountValue,
              'payWith': _payWith.name,
              if (_payWith != _PayWith.wallet)
                'payerPhone': _payerPhone.text.trim(),
            },
          );
      final key = _attemptKey!;
      if (!mounted) return;
      Future<void> send(
        String? pin, {
        bool closePinSheetOnError = false,
      }) async {
        try {
          final transaction = await ref
              .read(moneyRepositoryProvider)
              .submit(key, pin: pin);
          if (!mounted) return;
          _attemptKey = transaction.isPending ? key : null;
          await Navigator.of(context)
              .pushNamed('/result', arguments: transaction);
        } on ApiException catch (error) {
          if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
          if (!error.retryable && error.code != 'PIN_VERIFICATION_FAILED') {
            _attemptKey = null;
          }
          if (mounted) {
            setState(() => _error = error.message);
            if (closePinSheetOnError) Navigator.of(context).pop();
          }
        }
      }

      if (_payWith == _PayWith.wallet) {
        await showPinEntrySheet(
          context,
          onSubmit: (pin) => send(pin, closePinSheetOnError: true),
        );
      } else {
        await send(null);
      }
    } on ApiException catch (error) {
      if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
      if (!error.retryable && error.code != 'PIN_VERIFICATION_FAILED') {
        _attemptKey = null;
      }
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _back() => Navigator.of(context).maybePop();

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(connectivityProvider).asData?.value == true;
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: const AppMenuDrawer(),
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: 'Send money',
        onBack: _back,
        showBackButton: widget.showBackButton,
        showMenuButton: !widget.showBackButton,
        onMenu: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      body: Column(
        children: [
          const SandboxBanner(),
          Expanded(
            child: !online
                ? const Padding(
                    padding: EdgeInsets.all(AppTokens.screenHorizontalPadding),
                    child: Center(child: OfflineMoneyPanel()),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(
                      AppTokens.screenHorizontalPadding,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        MoneyFormSection(
                          title: 'Pay with',
                          child: ChoiceChipRow(
                            labels: const [
                              'My wallet',
                              'MTN MoMo',
                              'Orange Money',
                            ],
                            selectedIndex: _payWith.index,
                            onSelected: (index) => setState(
                              () => _payWith = _PayWith.values[index],
                            ),
                          ),
                        ),
                        if (_payWith != _PayWith.wallet) ...[
                          const SizedBox(height: AppTokens.formBlockGap),
                          MoneyTextField(
                            label: 'Your MoMo number',
                            controller: _payerPhone,
                            keyboardType: TextInputType.phone,
                            onChanged: (_) => setState(() {}),
                          ),
                        ],
                        const SizedBox(height: AppTokens.formBlockGap),
                        MoneyTextField(
                          label: 'To',
                          controller: _to,
                          hint: 'Phone number or @handle',
                          keyboardType: TextInputType.text,
                          helper: _to.text.isEmpty ? null : _receiverType,
                          onChanged: _lookupRecipient,
                        ),
                        const SizedBox(height: AppTokens.formBlockGap),
                        MoneyTextField(
                          label: 'Amount',
                          controller: _amount,
                          suffix: 'XAF',
                          keyboardType: TextInputType.number,
                          helper: '1,000 to 500,000 XAF',
                          onChanged: (_) => setState(() {}),
                        ),
                        const SizedBox(height: AppTokens.formBlockGap),
                        SummaryCard(
                          rows: [
                            ('Amount', '${_amountValue ?? 0} XAF'),
                            ('Fee', '$_fee XAF'),
                            ('Recipient gets', '${_amountValue ?? 0} XAF'),
                            (
                              'You pay in total',
                              '${(_amountValue ?? 0) + _fee} XAF',
                            ),
                          ],
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: AppTokens.formBlockGap),
                          Text(
                            _error!,
                            style: AppTokens.t12.copyWith(
                              color: AppTokens.formError,
                            ),
                          ),
                        ],
                        const SizedBox(height: AppTokens.formBlockGap),
                        AppButton(
                          label: _busy ? 'Please wait' : 'Review and send',
                          onPressed: _valid && !_busy ? _submit : null,
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class AddMoneyScreen extends _PhoneMoneyScreen {
  const AddMoneyScreen({super.showTopBar = true, super.key})
    : super(kind: MoneyKind.deposit);
}

class WithdrawScreen extends _PhoneMoneyScreen {
  const WithdrawScreen({super.showTopBar = true, super.key})
    : super(kind: MoneyKind.withdrawal);
}

class _PhoneMoneyScreen extends ConsumerStatefulWidget {
  const _PhoneMoneyScreen({
    required this.kind,
    this.showTopBar = true,
    super.key,
  });
  final MoneyKind kind;
  final bool showTopBar;

  @override
  ConsumerState<_PhoneMoneyScreen> createState() => _PhoneMoneyScreenState();
}

class _PhoneMoneyScreenState extends ConsumerState<_PhoneMoneyScreen> {
  final _phone = TextEditingController();
  final _amount = TextEditingController();
  int _network = 0;
  String? _attemptKey;
  String? _error;
  var _busy = false;

  bool get _deposit => widget.kind == MoneyKind.deposit;
  String get _title => _deposit ? 'Add money' : 'Withdraw';
  String get _networkName => _network == 0 ? 'mtn' : 'orange';
  int? get _amountValue => int.tryParse(_amount.text.trim());
  int get _fee =>
      MoneyRepository.feeFor(_amountValue ?? 0, _deposit ? 160 : 250);
  bool get _valid =>
      RegExp(r'^\+?237\d{9}$|^\d{9}$')
          .hasMatch(_phone.text.trim().replaceAll(' ', '')) &&
      (_amountValue ?? 0) >= AppTokens.moneyMinimumXaf &&
      (_amountValue ?? 0) <= AppTokens.moneyMaximumXaf;

  @override
  void dispose() {
    _phone.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(connectivityProvider).asData?.value != true ||
        !_valid ||
        _busy) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      _attemptKey ??= await ref
          .read(moneyRepositoryProvider)
          .createAttempt(
            kind: widget.kind,
            amountXaf: _amountValue!,
            counterparty: _phone.text.trim(),
            payload: {
              'amount': _amountValue,
              'phone': _phone.text.trim(),
              'network': _networkName,
            },
          );
      final key = _attemptKey!;
      if (!mounted) return;
      Future<void> send(
        String? pin, {
        bool closePinSheetOnError = false,
      }) async {
        try {
          final transaction = await ref
              .read(moneyRepositoryProvider)
              .submit(key, pin: pin);
          if (!mounted) return;
          _attemptKey = transaction.isPending ? key : null;
          await Navigator.of(context)
              .pushNamed('/result', arguments: transaction);
        } on ApiException catch (error) {
          if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
          if (!error.retryable && error.code != 'PIN_VERIFICATION_FAILED') {
            _attemptKey = null;
          }
          if (mounted) {
            setState(() => _error = error.message);
            if (closePinSheetOnError) Navigator.of(context).pop();
          }
        }
      }

      if (_deposit) {
        await send(null);
      } else {
        await showPinEntrySheet(
          context,
          onSubmit: (pin) => send(pin, closePinSheetOnError: true),
        );
      }
    } on ApiException catch (error) {
      if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
      if (!error.retryable && error.code != 'PIN_VERIFICATION_FAILED') {
        _attemptKey = null;
      }
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(connectivityProvider).asData?.value == true;
    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: widget.showTopBar
          ? DetailTopBar(
              title: _title,
              onBack: () => Navigator.of(context).maybePop(),
            )
          : null,
      body: !online
          ? const Padding(
              padding: EdgeInsets.all(AppTokens.screenHorizontalPadding),
              child: Center(child: OfflineMoneyPanel()),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(AppTokens.screenHorizontalPadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MoneyFormSection(
                    title: 'Network',
                    child: ChoiceChipRow(
                      labels: const ['MTN MoMo', 'Orange Money'],
                      selectedIndex: _network,
                      onSelected: (value) => setState(() => _network = value),
                    ),
                  ),
                  const SizedBox(height: AppTokens.formBlockGap),
                  MoneyTextField(
                    label: 'Phone number',
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: AppTokens.formBlockGap),
                  MoneyTextField(
                    label: 'Amount',
                    controller: _amount,
                    suffix: 'XAF',
                    keyboardType: TextInputType.number,
                    helper: 'Minimum 1,000 XAF',
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: AppTokens.formBlockGap),
                  SummaryCard(
                    rows: _deposit
                        ? [
                            ('Amount', '${_amountValue ?? 0} XAF'),
                            ('Fee (1.6%)', '$_fee XAF'),
                            (
                              'You receive',
                              '${(_amountValue ?? 0) - _fee} XAF',
                            ),
                          ]
                        : [
                            ('Amount', '${_amountValue ?? 0} XAF'),
                            ('Fee (2.5%)', '$_fee XAF'),
                            ('You get', '${_amountValue ?? 0} XAF'),
                            (
                              'Total debited',
                              '${(_amountValue ?? 0) + _fee} XAF',
                            ),
                          ],
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppTokens.formBlockGap),
                    Text(
                      _error!,
                      style: AppTokens.t12.copyWith(color: AppTokens.formError),
                    ),
                  ],
                  const SizedBox(height: AppTokens.formBlockGap),
                  AppButton(
                    label: _busy ? 'Please wait' : _title,
                    onPressed: _valid && !_busy ? _submit : null,
                  ),
                ],
              ),
            ),
    );
  }
}

class MoneyResultScreen extends ConsumerStatefulWidget {
  const MoneyResultScreen({required this.transaction, super.key});
  final MoneyTransaction transaction;

  @override
  ConsumerState<MoneyResultScreen> createState() => _MoneyResultScreenState();
}

class _MoneyResultScreenState extends ConsumerState<MoneyResultScreen> {
  late MoneyTransaction _transaction = widget.transaction;
  Timer? _pollTimer;
  Timer? _countdownTimer;
  DateTime? _pollUntil;
  int _secondsLeft = AppTokens.waitingCountdownSeconds;
  bool _polling = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_transaction.isPending) _startPolling();
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startPolling() {
    _pollUntil = DateTime.now().add(AppTokens.moneyPollDuration);
    _pollTimer = Timer.periodic(
      AppTokens.moneyPollInterval,
      (_) => _checkStatus(),
    );
    _countdownTimer = Timer.periodic(AppTokens.moneyCountdownTick, (_) {
      if (!mounted || _pollUntil == null) return;
      final left = _pollUntil!.difference(DateTime.now()).inSeconds;
      setState(
        () => _secondsLeft = left.clamp(0, AppTokens.waitingCountdownSeconds),
      );
      if (left <= 0) {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
      }
    });
  }

  Future<void> _checkStatus() async {
    if (!_transaction.isPending || _polling) return;
    setState(() {
      _polling = true;
      _error = null;
    });
    try {
      final next = await ref
          .read(moneyRepositoryProvider)
          .checkStatus(_transaction.id, _transaction.kind);
      if (mounted) setState(() => _transaction = next);
      if (!next.isPending) {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
      }
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _polling = false);
    }
  }

  void _done() {
    Navigator.of(context).pushNamedAndRemoveUntil('/', (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final sandbox =
        ref.watch(localProfileProvider).asData?.value?.mode != 'live';
    final pendingExpired = _transaction.isPending && _secondsLeft <= 0;
    if (_transaction.isPending && !pendingExpired) {
      return Scaffold(
        backgroundColor: AppTokens.background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppTokens.resultPadding),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: AppTokens.waitingSpinnerSize,
                    height: AppTokens.waitingSpinnerSize,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: AppTokens.primary,
                    ),
                  ),
                  const SizedBox(height: AppTokens.resultGap),
                  Text(
                    sandbox
                        ? 'Waiting for the test result'
                        : _transaction.kind == MoneyKind.deposit
                        ? 'Approve on your phone'
                        : 'Waiting for approval',
                    textAlign: TextAlign.center,
                    style: AppTokens.t28bold.copyWith(color: AppTokens.text),
                  ),
                  const SizedBox(height: AppTokens.gap8),
                  Text(
                    sandbox
                        ? 'Test mode: no real MTN or Orange prompt is sent and no real money moves. The result will appear here.'
                        : _transaction.ussdHint ??
                              'Check your phone for the approval prompt from ${_networkLabel(_transaction.network)} and enter your PIN to confirm.',
                    textAlign: TextAlign.center,
                    style: AppTokens.body.copyWith(color: AppTokens.text),
                  ),
                  const SizedBox(height: AppTokens.resultGap),
                  Text(
                    '${_secondsLeft ~/ 60}:${(_secondsLeft % 60).toString().padLeft(2, '0')}',
                    style: AppTokens.t16medium.copyWith(
                      color: AppTokens.slate600,
                    ),
                  ),
                  const SizedBox(height: AppTokens.gap8),
                  AppButton(
                    label: _polling ? 'Checking…' : 'Check status',
                    onPressed: _polling ? null : _checkStatus,
                    variant: AppButtonVariant.text,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: AppTokens.gap8),
                    Text(
                      _error!,
                      style: AppTokens.t12.copyWith(color: AppTokens.formError),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }
    if (_transaction.isPending) {
      return _waitingExpired();
    }
    return _result();
  }

  String _networkLabel(String? network) =>
      network == 'orange' ? 'Orange Money' : 'MTN MoMo';

  Widget _waitingExpired() => Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.resultPadding),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Still waiting',
                style: AppTokens.t28bold.copyWith(color: AppTokens.text),
              ),
              const SizedBox(height: AppTokens.gap8),
              Text(
                'Your payment is still pending. You can check its status again.',
                textAlign: TextAlign.center,
                style: AppTokens.body.copyWith(color: AppTokens.text),
              ),
              const SizedBox(height: AppTokens.resultGap),
              AppButton(
                label: _polling ? 'Checking…' : 'Check status',
                onPressed: _polling ? null : _checkStatus,
              ),
              const SizedBox(height: AppTokens.resultButtonGap),
              AppButton(
                label: 'Done',
                variant: AppButtonVariant.text,
                onPressed: _done,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _result() {
    final success = _transaction.isSuccess;
    final deposit = _transaction.kind == MoneyKind.deposit;
    final pending = _transaction.isPending;
    final title = success
        ? (deposit ? 'Added' : 'Sent')
        : pending
        ? 'Waiting for approval'
        : 'Didn’t go through';
    final badge = success
        ? AppTokens.panelEmptyBg
        : pending
        ? AppTokens.pendingBg
        : AppTokens.panelErrorBg;
    final icon = success
        ? LucideIcons.circleCheck
        : pending
        ? LucideIcons.clock
        : LucideIcons.circleAlert;
    final message = success
        ? (deposit
              ? 'Your wallet has been credited.'
              : 'Your payment was sent successfully.')
        : pending
        ? 'Your payment is still being processed.'
        : (_transaction.errorCode ?? 'Please try again.');
    return Scaffold(
      backgroundColor: AppTokens.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.resultPadding),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: AppTokens.resultBadgeSize,
                  height: AppTokens.resultBadgeSize,
                  decoration: BoxDecoration(
                    color: badge,
                    borderRadius: BorderRadius.circular(
                      AppTokens.resultBadgeRadius,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: AppTokens.resultIconSize,
                    color: AppTokens.text,
                  ),
                ),
                const SizedBox(height: AppTokens.resultGap),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: AppTokens.t28bold.copyWith(color: AppTokens.text),
                ),
                const SizedBox(height: AppTokens.gap8),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: AppTokens.body.copyWith(color: AppTokens.text),
                ),
                const SizedBox(height: AppTokens.resultGap),
                SummaryCard(
                  rows: switch (_transaction.kind) {
                    MoneyKind.deposit => [
                      ('Amount', '${_transaction.amountXaf} XAF'),
                      ('Fee (1.6%)', '${_transaction.feeXaf} XAF'),
                      (
                        'Wallet receives',
                        '${_transaction.creditedXaf ?? (_transaction.amountXaf - _transaction.feeXaf)} XAF',
                      ),
                    ],
                    MoneyKind.withdrawal => [
                      ('Amount', '${_transaction.amountXaf} XAF'),
                      ('Fee (2.5%)', '${_transaction.feeXaf} XAF'),
                      (
                        'Total debited',
                        '${_transaction.amountXaf + _transaction.feeXaf} XAF',
                      ),
                    ],
                    MoneyKind.transfer => [
                      ('Amount', '${_transaction.amountXaf} XAF'),
                      ('Fee', '${_transaction.feeXaf} XAF'),
                      (
                        'Total',
                        '${_transaction.amountXaf + _transaction.feeXaf} XAF',
                      ),
                    ],
                  },
                ),
                const SizedBox(height: AppTokens.gap8),
                SelectableText(
                  'Reference: ${_transaction.reference}',
                  style: AppTokens.t12.copyWith(color: AppTokens.slate600),
                ),
                const SizedBox(height: AppTokens.resultGap),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(label: 'Done', onPressed: _done),
                ),
                const SizedBox(height: AppTokens.resultButtonGap),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    label: 'View in history',
                    variant: AppButtonVariant.text,
                    onPressed: () =>
                        Navigator.of(context).pushNamed('/history'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
