# Components instantiated by name from the manifest
-keep class dev.andromac.feature.NotificationRelay { *; }
-keep class dev.andromac.feature.ClipTile { *; }
-keep class dev.andromac.net.LinkService { *; }
-keep class dev.andromac.feature.FindPhoneStopReceiver { *; }

# Started by name over adb (core/WallpaperPrinter.kt)
-keep class dev.andromac.core.WallpaperPrinter { public static void main(java.lang.String[]); }
