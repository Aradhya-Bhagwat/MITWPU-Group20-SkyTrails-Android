# Flutter wrapper & embedding
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep MainActivity & MethodChannel bridge
-keep class com.example.skytrails.MainActivity { *; }

# Google Tink / flutter_secure_storage
-keepclassmembers class * extends com.google.crypto.tink.shaded.protobuf.GeneratedMessageLite { *; }
-dontwarn com.google.crypto.tink.**

# WebView / Chromium JS bridge annotations
-keepattributes *Annotation*
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Preserve line numbers for stack traces if symbolicated
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile
