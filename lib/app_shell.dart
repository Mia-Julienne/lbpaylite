import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_navigation.dart';
import 'core/tokens.dart';
import 'features/account/account_screen.dart';
import 'features/balance/balance_screen.dart';
import 'features/history/history_screen.dart';
import 'features/money/money_screens.dart';
import 'features/pay_link/pay_link_screen.dart';
import 'features/savings/savings_screens.dart';
import 'widgets/detail_top_bar.dart';
import 'widgets/money_form_widgets.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  MainTab _selected = MainTab.home;
  final Set<MainTab> _visited = {MainTab.home};
  bool _showBar = true;

  void _select(MainTab tab) {
    setState(() {
      _selected = tab;
      _visited.add(tab);
    });
  }

  void _setBarVisible(bool visible) {
    if (mounted && _showBar != visible) setState(() => _showBar = visible);
  }

  void _systemBack() {
    if (_selected != MainTab.home) {
      _select(MainTab.home);
    } else {
      unawaited(SystemNavigator.pop());
    }
  }

  Widget _screen(MainTab tab) {
    if (!_visited.contains(tab)) return const SizedBox.shrink();
    return switch (tab) {
      MainTab.send => const SendMoneyScreen(showBackButton: false),
      MainTab.receive => PayLinkScreen(
        showBackButton: false,
        onModalVisibilityChanged: _setBarVisible,
      ),
      MainTab.save => const SavingsListScreen(showBackButton: false),
      MainTab.home => BalanceScreen(onNavigateTab: _select),
      MainTab.add => const AddWalletScreen(),
      MainTab.history => const HistoryScreen(showBackButton: false),
      MainTab.account => AccountScreen(
        onModalVisibilityChanged: _setBarVisible,
      ),
    };
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) _systemBack();
    },
    child: Scaffold(
      backgroundColor: AppTokens.background,
      body: IndexedStack(
        index: _selected.index,
        children: [
          for (final tab in MainTab.values)
            KeyedSubtree(key: ValueKey<MainTab>(tab), child: _screen(tab)),
        ],
      ),
      bottomNavigationBar: _showBar
          ? BottomTabBar(selected: _selected, onSelected: _select)
          : null,
    ),
  );
}

class BottomTabBar extends StatelessWidget {
  const BottomTabBar({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final MainTab selected;
  final ValueChanged<MainTab> onSelected;

  static const _tabs = <(MainTab, String, String, IconData, IconData, bool)>[
    (
      MainTab.send,
      'Send',
      'Send',
      Icons.arrow_circle_up_outlined,
      Icons.arrow_circle_up,
      false,
    ),
    (
      MainTab.receive,
      'Receive',
      'Receive',
      Icons.arrow_circle_down_outlined,
      Icons.arrow_circle_down,
      false,
    ),
    (
      MainTab.save,
      'Save',
      'Save',
      Icons.savings_outlined,
      Icons.savings,
      false,
    ),
    (MainTab.home, 'Home', 'Home', Icons.home_outlined, Icons.home, false),
    (
      MainTab.add,
      'Add',
      'Add to wallet',
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet,
      true,
    ),
    (
      MainTab.history,
      'History',
      'History',
      Icons.receipt_long_outlined,
      Icons.receipt_long,
      false,
    ),
    (
      MainTab.account,
      'Account',
      'Account',
      Icons.person_outline,
      Icons.person,
      false,
    ),
  ];

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Container(
      height: AppTokens.bottomNavigationHeight,
      decoration: const BoxDecoration(
        color: AppTokens.background,
        boxShadow: [
          BoxShadow(
            color: AppTokens.topBarShadowColor,
            offset: AppTokens.bottomNavigationShadowOffset,
            blurRadius: AppTokens.topBarShadowBlur,
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotWidth = constraints.maxWidth / _tabs.length;
          final tapWidth = math.max(
            AppTokens.bottomNavigationMinTapWidth,
            slotWidth,
          );
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (var index = 0; index < _tabs.length; index++)
                Positioned(
                  left: slotWidth * index + (slotWidth - tapWidth) / 2,
                  top: 0,
                  bottom: 0,
                  width: tapWidth,
                  child: _BottomTabItem(
                    label: _tabs[index].$2,
                    semanticLabel: _tabs[index].$3,
                    icon: _tabs[index].$4,
                    selectedIcon: _tabs[index].$5,
                    hasAddBadge: _tabs[index].$6,
                    selected: selected == _tabs[index].$1,
                    position: index + 1,
                    onTap: () => onSelected(_tabs[index].$1),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _BottomTabItem extends StatelessWidget {
  const _BottomTabItem({
    required this.label,
    required this.semanticLabel,
    required this.icon,
    required this.selectedIcon,
    required this.hasAddBadge,
    required this.selected,
    required this.position,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final IconData icon;
  final IconData selectedIcon;
  final bool hasAddBadge;
  final bool selected;
  final int position;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: semanticLabel,
    child: Semantics(
      button: true,
      selected: selected,
      label: '$semanticLabel, Tab $position of 7',
      child: ExcludeSemantics(
        child: Material(
          color: AppTokens.transparent,
          child: InkWell(
            onTap: () {
              unawaited(HapticFeedback.selectionClick());
              onTap();
            },
            child: SizedBox.expand(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedContainer(
                    duration: AppTokens.bottomNavigationAnimation,
                    curve: Curves.easeOutBack,
                    width: AppTokens.bottomNavigationPillWidth,
                    height: AppTokens.bottomNavigationPillHeight,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppTokens.emerald50
                          : AppTokens.transparent,
                      borderRadius: BorderRadius.circular(
                        AppTokens.bottomNavigationPillRadius,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: AnimatedSlide(
                      offset: selected
                          ? Offset(
                              0,
                              -AppTokens.bottomNavigationSelectedLift /
                                  AppTokens.bottomNavigationPillHeight,
                            )
                          : Offset.zero,
                      duration: AppTokens.bottomNavigationAnimation,
                      curve: Curves.easeOutBack,
                      child: AnimatedScale(
                        scale: selected
                            ? AppTokens.bottomNavigationSelectedScale
                            : 1,
                        duration: AppTokens.bottomNavigationAnimation,
                        curve: Curves.easeOutBack,
                        child: Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.center,
                          children: [
                            Icon(
                              selected ? selectedIcon : icon,
                              size: AppTokens.bottomNavigationIconSize,
                              color: selected
                                  ? AppTokens.primary
                                  : AppTokens.charcoal700,
                            ),
                            if (hasAddBadge)
                              Positioned(
                                top: -AppTokens.bottomNavigationBadgeOffset,
                                right: -AppTokens.bottomNavigationBadgeOffset,
                                child: Container(
                                  width: AppTokens.bottomNavigationBadgeSize,
                                  height: AppTokens.bottomNavigationBadgeSize,
                                  decoration: const BoxDecoration(
                                    color: AppTokens.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.add,
                                    size:
                                        AppTokens.bottomNavigationBadgeIconSize,
                                    color: AppTokens.background,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: AppTokens.bottomNavigationLabelGap),
                  SizedBox(
                    height: AppTokens.bottomNavigationLabelLineHeight,
                    child: MediaQuery.withClampedTextScaling(
                      minScaleFactor: AppTokens.bottomNavigationMinTextScale,
                      maxScaleFactor: AppTokens.bottomNavigationMaxTextScale,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          style: AppTokens.bottomNavigationLabel.copyWith(
                            color: selected
                                ? AppTokens.primary
                                : AppTokens.charcoal700,
                            fontWeight: selected
                                ? FontWeight.bold
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class AddWalletScreen extends StatefulWidget {
  const AddWalletScreen({super.key});

  @override
  State<AddWalletScreen> createState() => _AddWalletScreenState();
}

class _AddWalletScreenState extends State<AddWalletScreen> {
  var _selected = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    appBar: DetailTopBar(
      title: 'Add to wallet',
      onBack: () {},
      showBackButton: false,
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: AppTokens.historyFiltersTopMargin,
            left: AppTokens.screenHorizontalPadding,
            right: AppTokens.screenHorizontalPadding,
          ),
          child: ChoiceChipRow(
            labels: const ['Add money', 'Withdraw'],
            selectedIndex: _selected,
            onSelected: (value) => setState(() => _selected = value),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _selected,
            children: const [
              AddMoneyScreen(showTopBar: false),
              WithdrawScreen(showTopBar: false),
            ],
          ),
        ),
      ],
    ),
  );
}
