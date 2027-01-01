import 'package:sqflite/sqflite.dart' show databaseFactory;
// This file is used only by lib/main_web.dart, the dev-only web preview entrypoint.
// ignore: depend_on_referenced_packages
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart'
    show databaseFactoryFfiWeb;

void configurePreviewDatabase() {
  databaseFactory = databaseFactoryFfiWeb;
}
