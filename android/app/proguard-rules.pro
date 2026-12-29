# Flutter finds this class by name (reflection), so R8 sees no use of it and removes it.
# Without it no plugin registers and the app crashes at launch.
-keep class io.flutter.plugins.GeneratedPluginRegistrant { *; }
