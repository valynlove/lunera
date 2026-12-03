# Preserve flutter_local_notifications receivers, models, and Gson TypeToken
# reflection metadata under R8 full mode so scheduled dose alarms and boot
# restoration deserialize reliably in release builds.
-keepattributes Signature
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
