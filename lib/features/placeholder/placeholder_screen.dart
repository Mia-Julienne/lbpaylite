import 'package:material_ui/material_ui.dart';

import '../../core/tokens.dart';
import '../../widgets/detail_top_bar.dart';

class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({required this.title, super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppTokens.background,
    appBar: DetailTopBar(
      title: title,
      onBack: () => Navigator.of(context).pop(),
    ),
    body: const SizedBox.expand(),
  );
}
