# Components instantiated by name from the manifest
-keep class dev.andromac.feature.NotificationRelay { *; }
-keep class dev.andromac.feature.ClipTile { *; }
-keep class dev.andromac.net.LinkService { *; }
-keep class dev.andromac.feature.FindPhoneStopReceiver { *; }

# Started by name over adb (core/WallpaperPrinter.kt)
-keep class dev.andromac.core.WallpaperPrinter { public static void main(java.lang.String[]); }

# iroh (net/Remote.kt) is called by name through JNA: its native methods, structures and callbacks.
# The rest of its bindings, most of which AndroMac never calls, may go.
-keepclasseswithmembers class computer.iroh.** { native <methods>; }
-keep class computer.iroh.** extends com.sun.jna.Structure { *; }
-keep class computer.iroh.** implements com.sun.jna.Callback { *; }
-keep interface computer.iroh.** extends com.sun.jna.Callback { *; }
-keep class com.sun.jna.** { *; }
-dontwarn java.awt.**
