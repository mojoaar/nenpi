import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
  alias(libs.plugins.android.application)
  alias(libs.plugins.kotlin.compose)
  alias(libs.plugins.kotlin.serialization)
}

val appVersionName = rootProject.file("version.txt").readText().trim()
val versionParts = appVersionName.split(".").map { it.toIntOrNull() ?: 0 }
val appVersionCode = versionParts.getOrElse(0) { 0 } * 10000 +
  versionParts.getOrElse(1) { 0 } * 100 +
  versionParts.getOrElse(2) { 0 }

val releaseKeystore = System.getenv("NENPI_ANDROID_KEYSTORE")
val releaseKeystorePassword = System.getenv("NENPI_ANDROID_KEYSTORE_PASSWORD")
val releaseKeyAlias = System.getenv("NENPI_ANDROID_KEY_ALIAS")
val releaseKeyPassword = System.getenv("NENPI_ANDROID_KEY_PASSWORD")
val hasReleaseSigning = listOf(
  releaseKeystore,
  releaseKeystorePassword,
  releaseKeyAlias,
  releaseKeyPassword
).all { !it.isNullOrBlank() }

gradle.taskGraph.whenReady {
  val buildsRelease = allTasks.any {
    it.name in setOf(
      "assembleRelease",
      "bundleRelease",
      "packageRelease",
      "installRelease",
      "assemble",
      "bundle"
    )
  }
  if (buildsRelease && !hasReleaseSigning) {
    error(
      "Android release signing requires NENPI_ANDROID_KEYSTORE, " +
        "NENPI_ANDROID_KEYSTORE_PASSWORD, NENPI_ANDROID_KEY_ALIAS, and " +
        "NENPI_ANDROID_KEY_PASSWORD."
    )
  }
}

android {
  namespace = "dev.mojoaar.nenpi"
  compileSdk = 37
  compileSdkMinor = 2

  defaultConfig {
    applicationId = "dev.mojoaar.nenpi"
    minSdk = 26
    targetSdk = 37
    versionCode = appVersionCode
    versionName = appVersionName
  }

  sourceSets["main"].assets.srcDir(rootProject.file("../../shared/locales"))

  signingConfigs {
    if (hasReleaseSigning) {
      create("release") {
        storeFile = file(releaseKeystore!!)
        storePassword = releaseKeystorePassword
        keyAlias = releaseKeyAlias
        keyPassword = releaseKeyPassword
      }
    }
  }

  buildTypes {
    release {
      isMinifyEnabled = true
      if (hasReleaseSigning) {
        signingConfig = signingConfigs.getByName("release")
      }
      proguardFiles(
        getDefaultProguardFile("proguard-android-optimize.txt"),
        "proguard-rules.pro"
      )
    }
  }

  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }

  buildFeatures {
    compose = true
    buildConfig = true
  }
}

kotlin {
  compilerOptions {
    jvmTarget.set(JvmTarget.JVM_17)
  }
}

dependencies {
  implementation(libs.androidx.core.ktx)
  implementation(libs.androidx.activity.compose)
  implementation(libs.androidx.lifecycle.runtime.compose)
  implementation(libs.androidx.lifecycle.viewmodel.compose)
  implementation(platform(libs.androidx.compose.bom))
  implementation(libs.androidx.compose.ui)
  implementation(libs.androidx.compose.ui.tooling.preview)
  implementation(libs.androidx.compose.material3)
  implementation(libs.androidx.glance.appwidget)
  implementation(libs.androidx.work.runtime.ktx)
  implementation(libs.androidx.datastore.preferences)
  implementation(libs.kotlinx.serialization.json)
  implementation(libs.okhttp)
  implementation(libs.kotlinx.coroutines.android)
  debugImplementation(libs.androidx.compose.ui.tooling)
  testImplementation(libs.junit)
}
