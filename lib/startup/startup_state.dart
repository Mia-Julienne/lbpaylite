import 'package:flutter_riverpod/flutter_riverpod.dart';

const accountSeenKey = 'account_seen';
const signupTokenKey = 'pending_signup_token';
const signupEmailKey = 'pending_signup_email';
const signupEmailVerifiedKey = 'pending_signup_email_verified';

final startupRoutingProvider = NotifierProvider<StartupRoutingController, bool>(
  StartupRoutingController.new,
);

class StartupRoutingController extends Notifier<bool> {
  @override
  bool build() => false;

  void markComplete() => state = true;
}
