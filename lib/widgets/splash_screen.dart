import 'package:flutter/material.dart';

import '../core/tokens.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    body: SafeArea(
      child: Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween<double>(begin: 0, end: 1),
          duration: AppTokens.splashFadeDuration,
          curve: Curves.easeIn,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/branding/lbpay_lite_wallet.png',
                width: AppTokens.splashLogoSize,
                height: AppTokens.splashLogoSize,
                fit: BoxFit.contain,
                semanticLabel: 'LB Pay Lite wallet logo',
              ),
              const SizedBox(height: AppTokens.gap12),
              Text.rich(
                const TextSpan(
                  children: [
                    TextSpan(
                      text: 'LBPay ',
                      style: TextStyle(color: AppTokens.text),
                    ),
                    TextSpan(
                      text: 'Lite',
                      style: TextStyle(color: AppTokens.primary),
                    ),
                  ],
                ),
                style: AppTokens.t24bold,
              ),
            ],
          ),
          builder: (context, opacity, child) =>
              Opacity(opacity: opacity, child: child),
        ),
      ),
    ),
  );
}
