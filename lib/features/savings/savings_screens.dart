import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/tokens.dart';
import '../../data/remote/api_client.dart';
import '../../data/repositories/repository_providers.dart';
import '../../data/repositories/savings_repository.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../../widgets/app_button.dart';
import '../../widgets/detail_top_bar.dart';
import '../../widgets/money_form_widgets.dart';
import '../../widgets/pin_entry_sheet.dart';
import '../../widgets/state_panel.dart';
import '../../widgets/app_menu_drawer.dart';

class SavingsListScreen extends ConsumerStatefulWidget {
  const SavingsListScreen({this.showBackButton = true, super.key});

  final bool showBackButton;

  @override
  ConsumerState<SavingsListScreen> createState() => _SavingsListScreenState();
}

class _SavingsListScreenState extends ConsumerState<SavingsListScreen> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshIfOnline());
    ref.listenManual(connectivityProvider, (previous, next) {
      if (next.asData?.value == true && previous?.asData?.value != true) {
        unawaited(_refreshIfOnline());
      }
    });
  }

  Future<void> _refreshIfOnline() async {
    if (ref.read(connectivityProvider).asData?.value != true) return;
    try {
      await ref.read(savingsRepositoryProvider).refreshPots();
    } on ApiException {
      // Cached pots remain visible when the API is unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final potsState = ref.watch(savingsPotsProvider);
    final online = ref.watch(connectivityProvider).asData?.value == true;
    final pots = potsState.asData?.value ?? const <SavingsPot>[];
    final savedThisMonth =
        ref.watch(savingsSavedThisMonthProvider).asData?.value ?? 0;
    return Scaffold(
      key: _scaffoldKey,
      endDrawer: const AppMenuDrawer(),
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: 'Savings',
        onBack: () => Navigator.of(context).maybePop(),
        showBackButton: widget.showBackButton,
        showMenuButton: !widget.showBackButton,
        onMenu: () => _scaffoldKey.currentState?.openEndDrawer(),
      ),
      body: potsState.isLoading && pots.isEmpty
          ? const SizedBox.shrink()
          : potsState.hasError && pots.isEmpty
          ? _listPanel(
              title: 'Can’t load savings',
              message: 'Try again to see your savings pots.',
              action: 'Try again',
              onPressed: _refreshIfOnline,
              kind: StatePanelKind.error,
            )
          : pots.isEmpty
          ? _listPanel(
              title: 'No savings pots yet',
              message: 'Pick a goal and save a little at a time.',
              action: 'Create a pot',
              onPressed: () => Navigator.of(context).pushNamed('/savings/new'),
              kind: StatePanelKind.empty,
            )
          : Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(
                      AppTokens.potListScreenPadding,
                    ),
                    children: [
                      _SavingsSummary(
                        pots: pots,
                        savedThisMonth: savedThisMonth,
                        onCreate: () =>
                            Navigator.of(context).pushNamed('/savings/new'),
                      ),
                      const SizedBox(height: 24),
                      _GroupHeading(label: 'YOUR POTS', count: pots.length),
                      const SizedBox(height: 12),
                      for (final pot in pots) ...[
                        _PotCard(
                          pot: pot,
                          onTap: () =>
                              Navigator.of(context)
                                  .pushNamed('/savings/${pot.id}'),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 12),
                      const _GroupHeading(label: 'HOW POTS WORK'),
                      const SizedBox(height: 12),
                      const _HowPotsWork(),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(
                    AppTokens.potListBottomButtonMargin,
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: AppButton(
                      label: 'New pot',
                      onPressed: online
                          ? () =>
                                Navigator.of(context).pushNamed('/savings/new')
                          : null,
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _listPanel({
    required String title,
    required String message,
    required String action,
    required VoidCallback onPressed,
    required StatePanelKind kind,
  }) => Padding(
    padding: const EdgeInsets.all(AppTokens.potListScreenPadding),
    child: Center(
      child: StatePanel(
        kind: kind,
        title: title,
        message: message,
        actionLabel: action,
        onAction: onPressed,
      ),
    ),
  );
}

class _PotCard extends StatelessWidget {
  const _PotCard({required this.pot, required this.onTap});

  final SavingsPot pot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Open ${pot.name} savings pot',
    child: Material(
      color: AppTokens.background,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: AppTokens.slate300),
        borderRadius: BorderRadius.circular(AppTokens.potCardRadius),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTokens.potCardRadius),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.potCardPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CustomProgressRing(
                    size: 60,
                    progress: pot.progressPercent / 100,
                    label: '${pot.progressPercent}%',
                    labelStyle: AppTokens.t12bold.copyWith(
                      color: AppTokens.text,
                    ),
                  ),
                  const SizedBox(width: AppTokens.potCardGap),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pot.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTokens.action.copyWith(
                            color: AppTokens.text,
                          ),
                        ),
                        const SizedBox(height: AppTokens.gap2),
                        Text(
                          '${_money(pot.balanceXaf)} of ${_money(pot.goalXaf)} XAF',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTokens.t14.copyWith(
                            color: AppTokens.slate600,
                          ),
                        ),
                        Text(
                          '${_money(pot.balanceXaf)} of ${_money(pot.goalXaf)} XAF',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTokens.t14.copyWith(
                            color: AppTokens.slate600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppTokens.gap8),
                  if (pot.streak > 0) _StreakChip(streak: pot.streak),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: AppTokens.slate300),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Next save ${_money(pot.amountXaf)} XAF, ${_whenDue(pot.nextDueAt)}',
                      style: AppTokens.t12.copyWith(color: AppTokens.slate600),
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pushNamed('/savings/${pot.id}'),
                    child: Text(
                      'Save now',
                      style: AppTokens.action.copyWith(
                        color: AppTokens.primary,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  _PotChip(_rhythmLabel(pot.rhythm)),
                  _PotChip('Auto-save ${pot.autoSave ? 'on' : 'off'}'),
                  _PotChip('Skip penalty ${pot.penaltyPct}%'),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

String _rhythmLabel(String rhythm) =>
    '${rhythm[0].toUpperCase()}${rhythm.substring(1)}';

class _PotChip extends StatelessWidget {
  const _PotChip(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: AppTokens.charcoal100,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      label,
      style: AppTokens.t12.copyWith(color: AppTokens.charcoal700),
    ),
  );
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading({required this.label, this.count});
  final String label;
  final int? count;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(
        label,
        style: AppTokens.t12bold.copyWith(
          color: AppTokens.slate600,
          letterSpacing: .8,
        ),
      ),
      if (count != null) ...[const SizedBox(width: 8), _PotChip('$count')],
    ],
  );
}

class _SavingsSummary extends StatelessWidget {
  const _SavingsSummary({
    required this.pots,
    required this.savedThisMonth,
    required this.onCreate,
  });
  final List<SavingsPot> pots;
  final int savedThisMonth;
  final VoidCallback onCreate;
  @override
  Widget build(BuildContext context) {
    final total = pots.fold<int>(0, (sum, pot) => sum + pot.balanceXaf);
    final active = pots.where((pot) => pot.status == 'active').length;
    final best = pots.fold<int>(
      0,
      (value, pot) => value > pot.bestStreak ? value : pot.bestStreak,
    );
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTokens.emerald800, AppTokens.emerald900],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Total saved',
            style: AppTokens.t12.copyWith(
              color: AppTokens.background.withValues(alpha: .8),
            ),
          ),
          Text(
            formatBalance(total),
            style: AppTokens.balance.copyWith(color: AppTokens.background),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _Stat('$active', 'Active pots')),
              const _StatDivider(),
              Expanded(
                child: _Stat(formatBalance(savedThisMonth), 'Saved this month'),
              ),
              const _StatDivider(),
              Expanded(child: _Stat('$best', 'Best streak')),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              label: 'New pot',
              backgroundColor: AppTokens.background,
              foregroundColor: AppTokens.primary,
              onPressed: onCreate,
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value, label;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        value,
        style: AppTokens.t16medium.copyWith(color: AppTokens.background),
      ),
      Text(
        label,
        style: AppTokens.t12.copyWith(
          color: AppTokens.background.withValues(alpha: .8),
        ),
      ),
    ],
  );
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 32,
    margin: const EdgeInsets.symmetric(horizontal: 8),
    color: AppTokens.background.withValues(alpha: .5),
  );
}

class _HowPotsWork extends StatelessWidget {
  const _HowPotsWork();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppTokens.charcoal50,
      borderRadius: BorderRadius.circular(16),
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Pick a rhythm'),
        Text('Save on time'),
        Text('Collect free at your goal'),
      ],
    ),
  );
}

class _StreakChip extends StatelessWidget {
  const _StreakChip({required this.streak});
  final int streak;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppTokens.gap8,
      vertical: AppTokens.gap6,
    ),
    decoration: BoxDecoration(
      color: AppTokens.syncOfflineBg,
      borderRadius: BorderRadius.circular(AppTokens.syncPillRadius),
    ),
    child: Text(
      '$streak-day streak',
      style: AppTokens.t12bold.copyWith(color: AppTokens.syncOfflineText),
    ),
  );
}

class CustomProgressRing extends StatelessWidget {
  const CustomProgressRing({
    required this.size,
    required this.progress,
    required this.label,
    required this.labelStyle,
    super.key,
  });

  final double size;
  final double progress;
  final String label;
  final TextStyle labelStyle;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$label complete',
    child: SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _RingPainter(progress: progress),
        child: Center(child: Text(label, style: labelStyle)),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = AppTokens.potRingStrokeWidth;
    final rect =
        Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);
    final background = Paint()
      ..color = AppTokens.charcoal200
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final foreground = Paint()
      ..color = AppTokens.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -1.57079632679, 6.28318530718, false, background);
    if (progress > 0) {
      canvas.drawArc(
        rect,
        -1.57079632679,
        6.28318530718 * progress.clamp(0, 1),
        false,
        foreground,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class NewPotScreen extends ConsumerStatefulWidget {
  const NewPotScreen({super.key});

  @override
  ConsumerState<NewPotScreen> createState() => _NewPotScreenState();
}

class _NewPotScreenState extends ConsumerState<NewPotScreen> {
  final _name = TextEditingController();
  final _goal = TextEditingController();
  final _amount = TextEditingController();
  String _rhythm = 'daily';
  int _penaltyPct = 5;
  bool _autoSave = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _goal.dispose();
    _amount.dispose();
    super.dispose();
  }

  int? get _goalXaf => int.tryParse(_goal.text.trim());
  int? get _amountXaf => int.tryParse(_amount.text.trim());
  int get _days {
    final goal = _goalXaf ?? 0;
    final amount = _amountXaf ?? 0;
    if (goal <= 0 || amount <= 0) return 0;
    final cycles = (goal + amount - 1) ~/ amount;
    final daysPerCycle = switch (_rhythm) {
      'weekly' => 7,
      'monthly' => 30,
      _ => 1,
    };
    return cycles * daysPerCycle;
  }

  int get _penaltyCost => ((_amountXaf ?? 0) * _penaltyPct + 99) ~/ 100;
  bool get _valid =>
      _name.text.trim().isNotEmpty &&
      (_goalXaf ?? 0) > 0 &&
      (_amountXaf ?? 0) > 0;

  Future<void> _create() async {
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
      final pot = await ref
          .read(savingsRepositoryProvider)
          .createPot(
            name: _name.text.trim(),
            goalXaf: _goalXaf!,
            rhythm: _rhythm,
            amountXaf: _amountXaf!,
            penaltyPct: _penaltyPct,
            autoSave: _autoSave,
          );
      if (mounted) {
        Navigator.of(context).pushReplacementNamed('/savings/${pot.id}');
      }
    } on ApiException catch (error) {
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
      appBar: DetailTopBar(
        title: 'New pot',
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppTokens.screenHorizontalPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MoneyTextField(
              label: 'What are you saving for?',
              controller: _name,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppTokens.formBlockGap),
            MoneyTextField(
              label: 'Goal (XAF)',
              controller: _goal,
              suffix: 'XAF',
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppTokens.formBlockGap),
            MoneyFormSection(
              title: 'Rhythm',
              child: ChoiceChipRow(
                labels: const ['Daily', 'Weekly', 'Monthly'],
                selectedIndex: const [
                  'daily',
                  'weekly',
                  'monthly',
                ].indexOf(_rhythm),
                onSelected: (index) => setState(
                  () => _rhythm = const ['daily', 'weekly', 'monthly'][index],
                ),
              ),
            ),
            const SizedBox(height: AppTokens.formBlockGap),
            MoneyTextField(
              label: 'Amount each time (XAF)',
              controller: _amount,
              suffix: 'XAF',
              keyboardType: TextInputType.number,
              helper: _days > 0
                  ? 'You will reach your goal in about $_days days.'
                  : null,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: AppTokens.formBlockGap),
            Text(
              'If you skip, pay a penalty of $_penaltyPct%',
              style: AppTokens.t14medium.copyWith(color: AppTokens.slate600),
            ),
            Slider(
              value: _penaltyPct.toDouble(),
              min: 1,
              max: 25,
              divisions: 24,
              activeColor: AppTokens.primary,
              inactiveColor: AppTokens.charcoal200,
              onChanged: (value) => setState(() => _penaltyPct = value.round()),
            ),
            Text(
              '$_penaltyCost XAF per skip',
              style: AppTokens.t12.copyWith(color: AppTokens.slate600),
            ),
            const SizedBox(height: AppTokens.formBlockGap),
            _AutoSaveSwitch(
              value: _autoSave,
              enabled: online,
              onChanged: (value) => setState(() => _autoSave = value),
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
              label: _busy ? 'Please wait' : 'Create pot',
              onPressed: online && _valid && !_busy ? _create : null,
            ),
          ],
        ),
      ),
    );
  }
}

class PotDetailScreen extends ConsumerStatefulWidget {
  const PotDetailScreen({required this.potId, super.key});
  final String potId;

  @override
  ConsumerState<PotDetailScreen> createState() => _PotDetailScreenState();
}

class _PotDetailScreenState extends ConsumerState<PotDetailScreen> {
  bool _actionBusy = false;
  bool? _autoSaveOverride;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshIfOnline());
    ref.listenManual(connectivityProvider, (previous, next) {
      if (next.asData?.value == true && previous?.asData?.value != true) {
        unawaited(_refreshIfOnline());
      }
    });
  }

  Future<void> _refreshIfOnline() async {
    if (ref.read(connectivityProvider).asData?.value != true) return;
    try {
      await ref.read(savingsRepositoryProvider).refreshPot(widget.potId);
    } on ApiException {
      // The cached pot and events stay usable offline.
    }
  }

  Future<void> _toggleAutoSave(SavingsPot pot, bool enabled) async {
    if (ref.read(connectivityProvider).asData?.value != true) {
      setState(() => _error = 'You need internet to update auto-save.');
      return;
    }
    setState(() {
      _autoSaveOverride = enabled;
      _error = null;
    });
    try {
      await ref.read(savingsRepositoryProvider).setAutoSave(pot, enabled);
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _autoSaveOverride = null;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _startMoneyAction(
    SavingsPot pot,
    String action, {
    Map<String, Object?> payload = const {},
  }) async {
    if (ref.read(connectivityProvider).asData?.value != true || _actionBusy) {
      if (mounted) setState(() => _error = 'You need internet to move money');
      return;
    }
    final repo = ref.read(savingsRepositoryProvider);
    setState(() {
      _actionBusy = true;
      _error = null;
    });
    try {
      final key = await repo.prepareAction(
        potId: pot.id,
        action: action,
        payload: payload,
      );
      if (!mounted) return;
      await showPinEntrySheet(
        context,
        onSubmit: (pin) async {
          try {
            final updated = await repo.runMoneyAction(
              potId: pot.id,
              action: action,
              idempotencyKey: key,
              payload: payload,
              pin: pin,
            );
            try {
              await ref.read(syncEngineProvider).sync();
            } catch (_) {
              // The successful money response has already updated the local pot.
            }
            try {
              await repo.refreshPot(updated.id);
            } catch (_) {
              // Keep the response's cached pot available if detail refresh fails.
            }
            if (mounted && action == 'quit') {
              Navigator.of(context)
                  .pushReplacementNamed('/savings/${updated.id}');
            }
          } on ApiException catch (error) {
            if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
            if (mounted) {
              setState(() => _error = error.message);
              Navigator.of(context).pop();
            }
          }
        },
      );
    } on ApiException catch (error) {
      if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _actionBusy = false);
    }
  }

  Future<void> _quit(SavingsPot pot) async {
    if (ref.read(connectivityProvider).asData?.value != true) {
      setState(() => _error = 'You need internet to move money');
      return;
    }
    setState(() {
      _actionBusy = true;
      _error = null;
    });
    try {
      final preview = await ref
          .read(savingsRepositoryProvider)
          .quitPreview(pot.id);
      if (!mounted) return;
      final confirmed = await AppBottomSheet.show<bool>(
        context,
        children: [
          Text(
            'Quit early?',
            textAlign: TextAlign.center,
            style: AppTokens.t20bold.copyWith(color: AppTokens.text),
          ),
          Text(
            'This pot will close. The exact cost is shown below before you confirm.',
            textAlign: TextAlign.center,
            style: AppTokens.body.copyWith(color: AppTokens.text),
          ),
          SummaryCard(
            rows: [
              ('Pot balance', '${_money(preview.balanceXaf)} XAF'),
              ('Early-quit cost', '${_money(preview.costXaf)} XAF'),
              ('You receive', '${_money(preview.payoutXaf)} XAF'),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.outlined,
                  onPressed: () => Navigator.of(context).pop(false),
                ),
              ),
              const SizedBox(width: AppTokens.payLinkButtonGap),
              Expanded(
                child: AppButton(
                  label: 'Continue',
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ),
            ],
          ),
        ],
      );
      if (confirmed == true && mounted) {
        setState(() => _actionBusy = false);
        await _startMoneyAction(pot, 'quit');
      }
    } on ApiException catch (error) {
      if (error.code == 'OFFLINE') ref.invalidate(connectivityProvider);
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted && _actionBusy) setState(() => _actionBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(savingsPotProvider(widget.potId));
    final online = ref.watch(connectivityProvider).asData?.value == true;
    final data = state.asData?.value;
    final pot = data?.pot;
    return Scaffold(
      backgroundColor: AppTokens.background,
      appBar: DetailTopBar(
        title: pot?.name ?? 'Savings',
        onBack: () => Navigator.of(context).maybePop(),
      ),
      body: state.isLoading && pot == null
          ? const SizedBox.shrink()
          : pot == null
          ? const Center(child: Text('Savings pot not found'))
          : _detailBody(pot, data?.events ?? const [], online),
    );
  }

  Widget _detailBody(SavingsPot pot, List<PotEvent> events, bool online) {
    final autoSave = _autoSaveOverride ?? pot.autoSave;
    final canCollect = pot.atGoal && pot.status != 'closed';
    final canQuit = pot.status == 'active';
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppTokens.screenHorizontalPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Column(
              children: [
                CustomProgressRing(
                  size: AppTokens.potDetailRingSize,
                  progress: pot.progressPercent / 100,
                  label: '${pot.progressPercent}%',
                  labelStyle: AppTokens.t28bold.copyWith(color: AppTokens.text),
                ),
                const SizedBox(height: AppTokens.gap12),
                Text(
                  'XAF ${_money(pot.balanceXaf)} / ${_money(pot.goalXaf)}',
                  textAlign: TextAlign.center,
                  style: AppTokens.t20medium.copyWith(color: AppTokens.text),
                ),
                if (pot.streak > 0) ...[
                  const SizedBox(height: AppTokens.gap12),
                  _StreakChip(streak: pot.streak),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppTokens.formBlockGap),
          AppButton(
            label: 'Save ${_money(pot.amountXaf)} now',
            onPressed: online && pot.status == 'active' && !_actionBusy
                ? () => _startMoneyAction(
                    pot,
                    'deposit',
                    payload: {'amount': pot.amountXaf},
                  )
                : null,
          ),
          const SizedBox(height: AppTokens.formBlockGap),
          _AutoSaveSwitch(
            value: autoSave,
            enabled: online && pot.status == 'active' && !_actionBusy,
            onChanged: (value) => _toggleAutoSave(pot, value),
          ),
          if (!online) ...[
            const SizedBox(height: AppTokens.formBlockGap),
            const StatePanel(
              kind: StatePanelKind.offline,
              title: 'You’re offline',
              message: 'You need internet to move money',
              actionLabel: 'Try again',
              onAction: _noAction,
              compact: true,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: AppTokens.formBlockGap),
            Text(
              _error!,
              style: AppTokens.t12.copyWith(color: AppTokens.formError),
            ),
          ],
          const SizedBox(height: AppTokens.formBlockGap),
          Text(
            'History',
            style: AppTokens.t18bold.copyWith(color: AppTokens.text),
          ),
          const SizedBox(height: AppTokens.gap8),
          if (events.isEmpty)
            Text(
              'No savings activity yet.',
              style: AppTokens.t14.copyWith(color: AppTokens.slate600),
            )
          else
            for (var index = 0; index < events.length; index++) ...[
              if (index > 0) const SizedBox(height: AppTokens.potEventGap),
              _PotEventRow(event: events[index]),
            ],
          const SizedBox(height: AppTokens.formBlockGap),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  label: 'Collect',
                  variant: AppButtonVariant.text,
                  onPressed: online && canCollect && !_actionBusy
                      ? () => _startMoneyAction(pot, 'collect')
                      : null,
                ),
              ),
              Expanded(
                child: AppButton(
                  label: 'Quit early',
                  variant: AppButtonVariant.text,
                  foregroundColor: AppTokens.formError,
                  onPressed: online && canQuit && !_actionBusy
                      ? () => _quit(pot)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static void _noAction() {}
}

class _PotEventRow extends StatelessWidget {
  const _PotEventRow({required this.event});
  final PotEvent event;

  @override
  Widget build(BuildContext context) {
    final label = switch (event.type) {
      'auto_save' => 'Auto-save',
      'missed' => 'Missed save',
      'penalty' => 'Penalty',
      'collect' => 'Collected',
      'quit' => 'Quit pot',
      _ => 'Deposit',
    };
    final outgoing = event.type == 'penalty';
    return Container(
      padding: const EdgeInsets.all(AppTokens.potEventRowPadding),
      decoration: BoxDecoration(
        color: AppTokens.charcoal50,
        borderRadius: BorderRadius.circular(AppTokens.potEventRadius),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTokens.t14medium.copyWith(color: AppTokens.text),
                ),
                Text(
                  formatWhen(event.createdAt),
                  style: AppTokens.t12.copyWith(color: AppTokens.slate600),
                ),
              ],
            ),
          ),
          Text(
            '${outgoing ? '-' : '+'}${_money(event.amountXaf)} XAF',
            style: AppTokens.t16medium.copyWith(
              color: outgoing ? AppTokens.formError : AppTokens.emerald800,
            ),
          ),
        ],
      ),
    );
  }
}

class _AutoSaveSwitch extends StatelessWidget {
  const _AutoSaveSwitch({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Auto-save',
    toggled: value,
    enabled: enabled,
    child: SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        'Auto-save',
        style: AppTokens.t16medium.copyWith(color: AppTokens.text),
      ),
      value: value,
      activeTrackColor: AppTokens.primary,
      inactiveTrackColor: AppTokens.charcoal200,
      onChanged: enabled ? onChanged : null,
    ),
  );
}

String _money(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

String _whenDue(DateTime due) {
  final now = DateTime.now();
  final days = DateTime(
    due.year,
    due.month,
    due.day,
  ).difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'tomorrow';
  return 'in $days days';
}
