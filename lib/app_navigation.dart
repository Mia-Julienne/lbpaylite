import 'package:flutter/material.dart';

final appNavigatorKey = GlobalKey<NavigatorState>();

enum MainTab { send, save, home, history, account }

void Function()? resetAppProviderContainer;
