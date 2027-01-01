# Flutter discovers plugin implementations through GeneratedPluginRegistrant.
# Keep plugin entrypoints available to R8 and reflective plugin APIs.
-keep class * implements io.flutter.embedding.engine.plugins.FlutterPlugin { *; }

# Preserve plugin annotations and generic signatures used by platform adapters.
-keepattributes RuntimeVisibleAnnotations,RuntimeInvisibleAnnotations,Signature
