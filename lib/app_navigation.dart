import 'package:material_ui/material_ui.dart';

final appNavigatorKey = GlobalKey<NavigatorState>();

enum MainTab { send, receive, save, home, add, history, account }

void Function()? resetAppProviderContainer;
