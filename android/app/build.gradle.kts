import java.util.Properties
import java.util.Base64
import java.io.FileInputStream
import javax.xml.parsers.DocumentBuilderFactory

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

// Production credentials stay in the local Gradle configuration.
val liveApp = providers.gradleProperty("spingoAdMobAppId").orNull.orEmpty().trim()
val liveReward = providers.gradleProperty("spingoRewardedAdUnitId").orNull.orEmpty().trim()
val audience = providers.gradleProperty("spingoAdAudience").orNull.orEmpty().trim()
val appPattern = Regex("ca-app-pub-[0-9]{16}~[0-9]{10}")
val unitPattern = Regex("ca-app-pub-[0-9]{16}/[0-9]{10}")
val audiences = setOf("child", "teen", "adult")
val playPackage = "com.bamnamulab.spingo"
val defines = providers.gradleProperty("dart-defines").orNull.orEmpty()
    .split(',').mapNotNull { entry ->
        runCatching { String(Base64.getDecoder().decode(entry), Charsets.UTF_8) }.getOrNull()
    }
// A Play-installed internal build needs the registered app ID and Play signature,
// while continuing to use only Google's public demo placements.
val internalFlags = defines.filter { it.startsWith("SPINGO_INTERNAL_TEST=") }
val internalPlayTest = internalFlags == listOf("SPINGO_INTERNAL_TEST=true")
val gamesXml = file("src/main/res/values/games-ids.xml")
val legacyProject = providers.gradleProperty("spingoPlayGamesProjectId").orNull
val legacyBoards = listOfNotNull(providers.gradleProperty("spingoLeaderboardId").orNull) +
    defines.filter { it.startsWith("SPINGO_LEADERBOARD_ID=") }.map { it.substringAfter('=') }

val verifyPlayConfig = tasks.register("verifyPlayConfig") {
    inputs.file(gamesXml)
    doLast {
        check(internalFlags.isEmpty() || internalPlayTest) { "Invalid SPINGO_INTERNAL_TEST flag." }
        check("SPINGO_TEST_RUN=true" !in defines) { "Do not disable leaderboards in a Play release." }
        val strings = DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(gamesXml).getElementsByTagName("string")
        val ids = (0 until strings.length).associate {
            val node = strings.item(it)
            node.attributes.getNamedItem("name").nodeValue to node.textContent
        }
        val projectNumber = ids.getValue("app_id")
        val boardId = ids.getValue("leaderboard_spingo_world_ranking")
        check(ids["package_name"] == playPackage && projectNumber.toLongOrNull()?.let { it > 0 } == true &&
            boardId.matches(Regex("[a-zA-Z0-9_-]+")) && boardId.any { it.isLetter() }) {
            "Check the SpinGo Play Games export in games-ids.xml."
        }
        check((legacyProject.isNullOrBlank() || legacyProject.trim() == projectNumber) &&
            legacyBoards.all { it.isBlank() || it.trim() == boardId }) {
            "Remove obsolete Play Games overrides. The only source of IDs is games-ids.xml."
        }
        if (!internalPlayTest) {
            check(appPattern.matches(liveApp) && unitPattern.matches(liveReward) &&
                liveApp.substringBefore('~') == liveReward.substringBefore('/') &&
                !liveApp.startsWith("ca-app-pub-3940256099942544~")) {
                "Set production spingoAdMobAppId and spingoRewardedAdUnitId with the same publisher in local Gradle properties."
            }
            check(audience in audiences) { "Review the Play audience and set spingoAdAudience to child, teen or adult." }
        }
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
        applicationId = playPackage
        manifestPlaceholders["spingoLabel"] = "SpinGo Test"
        manifestPlaceholders["spingoGamesEnabled"] = "false"
        resValue("string", "admob_app_id", "ca-app-pub-3940256099942544~3347511713")
        resValue("string", "rewarded_unit_id", "ca-app-pub-3940256099942544/5224354917")
        resValue("string", "ad_audience", "child")
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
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
            manifestPlaceholders["spingoGamesEnabled"] = "true"
            if (internalPlayTest) {
                manifestPlaceholders["spingoLabel"] = "SpinGo Internal"
                versionNameSuffix = "-internal"
            } else {
                manifestPlaceholders["spingoLabel"] = "SpinGo"
                resValue("string", "admob_app_id", liveApp.takeIf(appPattern::matches) ?: "")
                resValue("string", "rewarded_unit_id", liveReward.takeIf(unitPattern::matches) ?: "")
                resValue("string", "ad_audience", audience.takeIf { it in audiences } ?: "")
            }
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

// Explicit test-only agent for static SDK mocks on JDK 21+.
val mockitoAgent by configurations.creating
val mockitoCore = "org.mockito:mockito-core:5.14.2"

tasks.withType<Test>().configureEach {
    doFirst { jvmArgs("-javaagent:${mockitoAgent.singleFile.absolutePath}") }
}

dependencies {
    testImplementation("junit:junit:4.13.2")
    testImplementation(mockitoCore)
    mockitoAgent(mockitoCore) { isTransitive = false }
    implementation("com.google.android.gms:play-services-ads:25.5.0")
    implementation("com.google.android.ump:user-messaging-platform:4.0.0")
    implementation("com.google.android.gms:play-services-games-v2:22.1.0")
}
