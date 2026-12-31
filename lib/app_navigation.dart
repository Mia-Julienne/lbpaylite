import 'package:material_ui/material_ui.dart';

final appNavigatorKey = GlobalKey<NavigatorState>();

enum MainTab { send, save, home, history, account }

void Function()? resetAppProviderContainer;
