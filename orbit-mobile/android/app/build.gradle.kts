plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "app.orbit.browser"
    compileSdk = 34

    defaultConfig {
        applicationId = "app.orbit.browser"
        minSdk = 24
        targetSdk = 34
        versionCode = 1
        versionName = "1.0.0"
    }

    buildTypes {
        release { isMinifyEnabled = false }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }

    // The UI is shared with Windows: orbit-rust/ui holds shared.css, shared.js, sync.js and welcome.html,
    // and orbit-mobile/web holds the phone UI. Both folders are packaged as app assets.
    sourceSets {
        getByName("main") {
            assets.srcDirs("../../web", "../../../orbit-rust/ui")
        }
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.13.1")
}
