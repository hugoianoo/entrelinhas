plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.hugo.entrelinhas"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // Não mudar mais: outro nome vira outro app, com o diário vazio.
        applicationId = "app.entrelinhas"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Celular de verdade é arm64; as outras versões das bibliotecas só pesariam no download.
    if (project.findProperty("target-platform") == "android-arm64") {
        packaging { jniLibs { excludes += listOf("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**") } }
    }

    signingConfigs {
        System.getenv("CHAVE_ARQUIVO")?.let { arquivo ->
            create("entrelinhas") {
                storeFile = file(arquivo)
                storePassword = System.getenv("CHAVE_SENHA")
                keyAlias = "entrelinhas"
                keyPassword = System.getenv("CHAVE_SENHA")
            }
        }
    }

    buildTypes {
        release {
            // Chave só do Entrelinhas, guardada no GitHub (ENTRELINHAS_CHAVE). Sem ela a atualização não instala por cima.
            // Fora do GitHub usa a chave de teste do computador.
            signingConfig = signingConfigs.getByName(if (System.getenv("CHAVE_ARQUIVO") != null) "entrelinhas" else "debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}
