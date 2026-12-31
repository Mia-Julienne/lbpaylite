import 'package:material_ui/material_ui.dart';

import '../core/tokens.dart';

class AppBrandHeader extends StatelessWidget {
  const AppBrandHeader({super.key});

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Image.asset(
        'assets/branding/lbpay_lite_wallet.png',
        width: AppTokens.authWalletIconSize,
        height: AppTokens.authWalletIconSize,
        fit: BoxFit.contain,
        semanticLabel: 'LBPay Lite wallet icon',
      ),
      const SizedBox(height: AppTokens.gap8),
      Image.asset(
        'assets/branding/lbpay_lite_logo.png',
        width: AppTokens.authLogoWidth,
        height: AppTokens.authLogoHeight,
        fit: BoxFit.contain,
        semanticLabel: 'LBPay Lite',
      ),
    ],
  );
}
