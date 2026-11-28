# ProGuard rules for release builds.
# Flutter ships its own rules; keep standard optimizations.
-keep class com.takatracker.app.** { *; }

# Keep appauth classes (it uses reflection for token deserialization).
-keep class net.openid.appauth.** { *; }
-dontwarn net.openid.appauth.**

# Keep drift-generated classes.
-keep class * extends com.squareup.moshi.** { *; }
