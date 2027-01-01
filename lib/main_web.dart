import 'main.dart' show runLbPayLite;
import 'preview/database_preview.dart' as preview_database;

void main() => runLbPayLite(
  configureWebDatabase: preview_database.configurePreviewDatabase,
);
