plugins {
    id("com.android.application")
}

android {
    namespace = "app.orbit.browser"
    compileSdk = 35

    defaultConfig {
        applicationId = "app.orbit.browser"
        minSdk = 26
        targetSdk = 35
        versionCode = 1
        versionName = "1.0.0"
    }

    sourceSets {
        getByName("main") {
            assets.srcDir("../../../ui")
        }
    }
}

dependencies {
    implementation("androidx.webkit:webkit:1.12.1")
}
