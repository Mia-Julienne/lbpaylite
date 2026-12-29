import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';

abstract final class AppBottomSheet {
  static Future<T?> show<T>(
    BuildContext context, {
    required List<Widget> children,
    bool isScrollControlled = false,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      backgroundColor: AppTokens.background,
      barrierColor: AppTokens.scrim,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppTokens.sheetTopRadius),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      isScrollControlled: isScrollControlled,
      isDismissible: true,
      enableDrag: true,
      builder: (context) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.only(
                left: AppTokens.sheetHorizontalPadding,
                right: AppTokens.sheetHorizontalPadding,
                top: AppTokens.sheetHandleTop,
                bottom: AppTokens.sheetBottomPadding,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      width: AppTokens.sheetHandleWidth,
                      height: AppTokens.sheetHandleHeight,
                      decoration: BoxDecoration(
                        color: AppTokens.charcoal500,
                        borderRadius: BorderRadius.circular(
                          AppTokens.sheetHandleHeight,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: AppTokens.gap12),
                  for (var index = 0; index < children.length; index++) ...[
                    children[index],
                    if (index < children.length - 1)
                      SizedBox(height: AppTokens.gap12),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
