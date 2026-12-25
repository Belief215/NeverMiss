import java.io.FileInputStream
import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// -----------------------------------------------------------------------------
// Android Release 外部签名配置（严禁静默回退 debug 签名）
//
// 读取优先级：
//   1. mobile/android/key.properties（参考 key.properties.example，已被 .gitignore 忽略）
//   2. 环境变量：NEVERMISS_KEYSTORE_PATH / NEVERMISS_KEYSTORE_PASSWORD /
//      NEVERMISS_KEY_ALIAS / NEVERMISS_KEY_PASSWORD
//
// 仅在请求 release 打包/签名任务且缺少有效外部签名时阻断构建，不影响 debug 调试与 flutter test。
// -----------------------------------------------------------------------------
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}

fun resolveSigningValue(propKey: String, envKey: String): String? {
    val fromProp = keystoreProperties.getProperty(propKey)?.trim()
    if (!fromProp.isNullOrEmpty()) return fromProp
    val fromEnv = System.getenv(envKey)?.trim()
    if (!fromEnv.isNullOrEmpty()) return fromEnv
    return null
}

val releaseStoreFilePath = resolveSigningValue("storeFile", "NEVERMISS_KEYSTORE_PATH")
val releaseStorePassword = resolveSigningValue("storePassword", "NEVERMISS_KEYSTORE_PASSWORD")
val releaseKeyAlias = resolveSigningValue("keyAlias", "NEVERMISS_KEY_ALIAS")
val releaseKeyPassword = resolveSigningValue("keyPassword", "NEVERMISS_KEY_PASSWORD")
val releaseStoreFile = releaseStoreFilePath?.let { path ->
    val candidate = file(path)
    if (candidate.isAbsolute) candidate else rootProject.file(path)
}

val hasExternalReleaseSigning =
    releaseStoreFile != null &&
        releaseStoreFile.exists() &&
        !releaseStorePassword.isNullOrEmpty() &&
        !releaseKeyAlias.isNullOrEmpty() &&
        !releaseKeyPassword.isNullOrEmpty()

android {
    namespace = "com.nevermiss.nevermiss_mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.nevermiss.nevermiss_mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasExternalReleaseSigning) {
            create("release") {
                storeFile = releaseStoreFile
                storePassword = releaseStorePassword
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
            }
        }
    }

    buildTypes {
        release {
            // 仅使用外部提供的正式签名配置；未提供时不回退 debug，由下方 taskGraph 守门直接阻断。
            if (hasExternalReleaseSigning) {
                signingConfig = signingConfigs.getByName("release")
            }
        }
    }
}

gradle.taskGraph.whenReady {
    val requiresReleaseSigning = allTasks.any { task ->
        val name = task.name
        name.contains("Release", ignoreCase = false) && (
            name.startsWith("assemble") ||
                name.startsWith("bundle") ||
                name.startsWith("package") ||
                name.startsWith("sign") ||
                name.startsWith("validateSigning")
            )
    }
    if (requiresReleaseSigning && !hasExternalReleaseSigning) {
        val missingDetail = buildString {
            append("Android Release 构建缺少有效的外部签名配置（已禁用 debug 签名回退）。")
            append("请复制 mobile/android/key.properties.example 为 mobile/android/key.properties ")
            append("（或配置环境变量 NEVERMISS_KEYSTORE_PATH / NEVERMISS_KEYSTORE_PASSWORD / ")
            append("NEVERMISS_KEY_ALIAS / NEVERMISS_KEY_PASSWORD），并确认 keystore 文件存在。")
            if (releaseStoreFile != null && !releaseStoreFile.exists()) {
                append(" 当前指定的 keystore 文件不存在: ${releaseStoreFile.path}")
            }
        }
        throw GradleException(missingDetail)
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
