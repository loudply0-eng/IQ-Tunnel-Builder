# gomobile's native JNI runtime resolves helper methods by exact names through
# GetStaticMethodID/FindClass. R8 cannot infer those native lookups, so preserve
# the complete runtime classes and every member (including private static methods).
-keep class go.** { *; }

# Preserve generated libXray binding classes and callback interfaces crossing
# the JNI boundary. Their Java names and signatures must remain stable.
-keep class libXray.** { *; }

# WorkManager persists the fully qualified Worker name and recreates it
# reflectively after process death and across app upgrades. Keep the class,
# constructor and members stable so scheduled checks survive R8 and OTA updates.
-keep class com.iqtunnel.xray.UpdateAvailabilityWorker { *; }

# Room instantiates its generated databases through getDeclaredConstructor().
# Full-mode R8 no longer implicitly keeps default constructors. Preserve the
# name and no-argument constructor, including WorkDatabase_Impl at startup.
-keep class * extends androidx.room.RoomDatabase { void <init>(); }
-keep class androidx.work.impl.WorkDatabase_Impl { void <init>(); }
