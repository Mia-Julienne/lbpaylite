import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';
import '../data/repositories/repository_providers.dart';
import 'state_panel.dart';

class MoneyTextField extends StatelessWidget {
  const MoneyTextField({
    required this.label,
    required this.controller,
    this.hint,
    this.suffix,
    this.helper,
    this.error,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.onChanged,
    this.semanticLabel,
    super.key,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final String? suffix;
  final String? helper;
  final String? error;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final ValueChanged<String>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: AppTokens.t14medium.copyWith(color: AppTokens.slate600),
      ),
      const SizedBox(height: AppTokens.formLabelGap),
      _MoneyInputBox(
        controller: controller,
        hint: hint,
        suffix: suffix,
        keyboardType: keyboardType,
        textCapitalization: textCapitalization,
        obscureText: obscureText,
        onChanged: onChanged,
        semanticLabel: semanticLabel ?? label,
      ),
      if (error != null || helper != null) ...[
        const SizedBox(height: AppTokens.formHelperGap),
        Text(
          error ?? helper!,
          style: AppTokens.t12.copyWith(
            color: error != null ? AppTokens.formError : AppTokens.slate600,
          ),
        ),
      ],
    ],
  );
}

class _MoneyInputBox extends StatefulWidget {
  const _MoneyInputBox({
    required this.controller,
    required this.semanticLabel,
    this.hint,
    this.suffix,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String semanticLabel;
  final String? hint;
  final String? suffix;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final bool obscureText;
  final ValueChanged<String>? onChanged;

  @override
  State<_MoneyInputBox> createState() => _MoneyInputBoxState();
}

class _MoneyInputBoxState extends State<_MoneyInputBox> {
  var _focused = false;

  @override
  Widget build(BuildContext context) => Semantics(
    textField: true,
    label: widget.semanticLabel,
    child: Focus(
      onFocusChange: (focused) => setState(() => _focused = focused),
      child: Container(
        height: AppTokens.formFieldHeight,
        padding: const EdgeInsets.symmetric(
          horizontal: AppTokens.formFieldHorizontalPadding,
        ),
        decoration: BoxDecoration(
          color: AppTokens.background,
          border: Border.all(
            color: _focused ? AppTokens.primary : AppTokens.slate300,
            width: AppTokens.formFieldBorderWidth,
          ),
          borderRadius: BorderRadius.circular(AppTokens.formFieldRadius),
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: widget.controller,
                keyboardType: widget.keyboardType,
                textCapitalization: widget.textCapitalization,
                obscureText: widget.obscureText,
                onChanged: widget.onChanged,
                style: AppTokens.body.copyWith(color: AppTokens.text),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: widget.hint,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: AppTokens.formFieldVerticalPadding,
                  ),
                ),
              ),
            ),
            if (widget.suffix != null)
              Text(
                widget.suffix!,
                style: AppTokens.t16medium.copyWith(color: AppTokens.slate600),
              ),
          ],
        ),
      ),
    ),
  );
}

class ChoiceChipRow extends StatelessWidget {
  const ChoiceChipRow({
    required this.labels,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (var index = 0; index < labels.length; index++) ...[
          if (index > 0) const SizedBox(width: AppTokens.formChipGap),
          Semantics(
            button: true,
            selected: selectedIndex == index,
            label: labels[index],
            child: ExcludeSemantics(
              child: InkWell(
                onTap: () => onSelected(index),
                borderRadius: BorderRadius.circular(AppTokens.formChipRadius),
                child: SizedBox(
                  height: AppTokens.formChipTapHeight,
                  child: Center(
                    child: Container(
                      height: AppTokens.formChipHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppTokens.gap16,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selectedIndex == index
                            ? AppTokens.primary
                            : AppTokens.background,
                        border: selectedIndex == index
                            ? null
                            : Border.all(color: AppTokens.slate300),
                        borderRadius: BorderRadius.circular(
                          selectedIndex == index
                              ? AppTokens.formSelectedChipRadius
                              : AppTokens.formChipRadius,
                        ),
                      ),
                      child: Text(
                        labels[index],
                        style:
                            (selectedIndex == index
                                    ? AppTokens.action
                                    : AppTokens.t16medium)
                                .copyWith(
                                  color: selectedIndex == index
                                      ? AppTokens.background
                                      : AppTokens.text,
                                ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

class SummaryCard extends StatelessWidget {
  const SummaryCard({required this.rows, super.key});

  final List<(String, String)> rows;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppTokens.summaryPadding),
    decoration: BoxDecoration(
      color: AppTokens.charcoal50,
      borderRadius: BorderRadius.circular(AppTokens.summaryRadius),
    ),
    child: Column(
      children: [
        for (var index = 0; index < rows.length; index++) ...[
          if (index > 0) const SizedBox(height: AppTokens.summaryRowGap),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                rows[index].$1,
                style:
                    (index == rows.length - 1
                            ? AppTokens.action
                            : AppTokens.t14)
                        .copyWith(color: AppTokens.text),
              ),
              Text(
                rows[index].$2,
                style:
                    (index == rows.length - 1
                            ? AppTokens.action
                            : AppTokens.t14)
                        .copyWith(color: AppTokens.text),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class OfflineMoneyPanel extends ConsumerWidget {
  const OfflineMoneyPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => StatePanel(
    kind: StatePanelKind.offline,
    title: 'You’re offline',
    message: 'You need internet to move money',
    actionLabel: 'Try again',
    onAction: () => ref.invalidate(connectivityProvider),
  );
}

class MoneyFormSection extends StatelessWidget {
  const MoneyFormSection({required this.title, required this.child, super.key});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: AppTokens.t14medium.copyWith(color: AppTokens.slate600),
      ),
      const SizedBox(height: AppTokens.formLabelGap),
      child,
    ],
  );
}

IconData get moneyBackIcon => LucideIcons.arrowLeft;
