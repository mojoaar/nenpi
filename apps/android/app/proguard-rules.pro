# Keep kotlinx.serialization serializers used by SnapshotCache and LimitAlertStore
-keepattributes *Annotation*, InnerClasses
-dontnote kotlinx.serialization.SerializationKt
-keepclassmembers class kotlinx.serialization.json.** {
    *** Companion;
}
-keepclasseswithmembers class kotlinx.serialization.json.** {
    kotlinx.serialization.KSerializer serializer(...);
}
-keep,includedescriptorclasses class dev.mojoaar.nenpi.data.**$$serializer { *; }
-keepclassmembers class dev.mojoaar.nenpi.data.** {
    *** Companion;
}
-keepclasseswithmembers class dev.mojoaar.nenpi.data.** {
    kotlinx.serialization.KSerializer serializer(...);
}
