import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// Only the debug/profile app can use Google's public demo placement.
val liveApp = providers.gradleProperty("spingoAdMobAppId").orNull.orEmpty().trim()
val liveReward = providers.gradleProperty("spingoRewardedAdUnitId").orNull.orEmpty().trim()
val audience = providers.gradleProperty("spingoAdAudience").orNull.orEmpty().trim()
val appPattern = Regex("ca-app-pub-[0-9]{16}~[0-9]{10}")
val unitPattern = Regex("ca-app-pub-[0-9]{16}/[0-9]{10}")
val audiences = setOf("child", "teen", "adult")
val verifyPlayConfig = tasks.register("verifyPlayConfig") {
    doLast {
        check(appPattern.matches(liveApp) && unitPattern.matches(liveReward) &&
            liveApp.substringBefore('~') == liveReward.substringBefore('/') &&
            !liveApp.startsWith("ca-app-pub-3940256099942544~")) {
            "Set production spingoAdMobAppId and spingoRewardedAdUnitId with the same publisher in local Gradle properties."
        }
        check(audience in audiences) { "Review the Play audience and set spingoAdAudience to child, teen or adult." }
        check(keystorePropertiesFile.isFile) { "The existing Play upload key configuration is required for release." }
    }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(verifyPlayConfig) }

android {
    namespace = "com.bamnamulab.spingo"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = "28.2.13676358"

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    defaultConfig {
        applicationId = "com.bamnamulab.spingo"
        manifestPlaceholders["spingoLabel"] = "SpinGo Test"
        resValue("string", "admob_app_id", "ca-app-pub-3940256099942544~3347511713")
        resValue("string", "rewarded_unit_id", "ca-app-pub-3940256099942544/5224354917")
        resValue("string", "ad_audience", "child")
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        resValue("string", "play_games_project_id",
            providers.gradleProperty("spingoPlayGamesProjectId").orElse("").get())
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.isFile) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
        }
        getByName("profile") {
            // Don't advertise other ABIs just because a dependency ships a .so.
            if (project.findProperty("target-platform") == "android-arm64" &&
                project.findProperty("split-per-abi") != "true") {
                ndk.abiFilters.clear()
                ndk.abiFilters.add("arm64-v8a")
            }
        }
        release {
            manifestPlaceholders["spingoLabel"] = "SpinGo"
            resValue("string", "admob_app_id", liveApp.takeIf(appPattern::matches) ?: "")
            resValue("string", "rewarded_unit_id", liveReward.takeIf(unitPattern::matches) ?: "")
            resValue("string", "ad_audience", audience.takeIf { it in audiences } ?: "")
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

// Flutter copies the profile build type into plugin libraries, so override
// only the application variant, never a library's applicationIdSuffix.
androidComponents.onVariants(androidComponents.selector().withBuildType("profile")) {
    it.applicationId.set("com.bamnamulab.spingo.adtest")
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_11)
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation("com.google.android.gms:play-services-ads:25.5.0")
    implementation("com.google.android.ump:user-messaging-platform:4.0.0")
    implementation("com.google.android.gms:play-services-games-v2:22.1.0")
}
