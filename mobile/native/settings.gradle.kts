pluginManagement {
    repositories {
        // maven.google.com 在这台 NAS 上完全不通（15s 超时），
        // 所以把阿里云镜像放在最前面，google() 只作为兜底。
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/central") }
        maven { url = uri("https://maven.aliyun.com/repository/gradle-plugin") }
        google {
            content {
                includeGroupByRegex("com\\.android.*")
                includeGroupByRegex("com\\.google.*")
                includeGroupByRegex("androidx.*")
            }
        }
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        maven { url = uri("https://maven.aliyun.com/repository/google") }
        maven { url = uri("https://maven.aliyun.com/repository/central") }
        google()
        mavenCentral()
    }
}

// 这里只保留原生能力模块；应用壳由 Flutter 工程 mobile/ 负责。
rootProject.name = "OctopMobileNative"
include(":mika-core")
include(":mika-phone")
