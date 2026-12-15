plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.tunner.studio"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = providers.gradleProperty("tunner.ndkVersion").get()

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "org.tunner.studio"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    val distributionKeystore = System.getenv("TUNNER_ANDROID_KEYSTORE")
    val distributionSigning = if (distributionKeystore != null) {
        signingConfigs.create("distribution") {
            storeFile = file(distributionKeystore)
            storePassword = requireNotNull(System.getenv("TUNNER_ANDROID_STORE_PASSWORD"))
            keyAlias = requireNotNull(System.getenv("TUNNER_ANDROID_KEY_ALIAS"))
            keyPassword = requireNotNull(System.getenv("TUNNER_ANDROID_KEY_PASSWORD"))
        }
    } else null
    if (System.getenv("TUNNER_DISTRIBUTION_BUILD") == "true") {
        require(distributionSigning != null) { "Distribution signing is required" }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Local and CI builds use debug signing unless distribution is requested.
            signingConfig = distributionSigning ?: signingConfigs.getByName("debug")
        }
    }
}

flutter {
    source = "../.."
}
