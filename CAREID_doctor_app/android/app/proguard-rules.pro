# Flutter / Android R8 keep rules for CareID Doctor App
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep Firebase & Google Play Services
-keepattributes *Annotation*
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

# Keep MLKit / Mobile Scanner
-keepclassmembers class * {
    @com.google.android.gms.common.annotation.KeepName *;
}
-keepclassmembers class * {
    @com.google.android.apps.common.proguard.UsedByReflection *;
}

# Keep Printing / Pdfium native bridge
-keep class net.nfet.flutter.printing.** { *; }

# Flutter deferred components (Play Core optional dependency)
-dontwarn com.google.android.play.core.**
