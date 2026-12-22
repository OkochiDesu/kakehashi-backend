plugins {
    kotlin("jvm") version "2.4.21"
    kotlin("plugin.spring") version "2.4.21"
    id("org.springframework.boot") version "4.2.1"
    id("io.spring.dependency-management") version "1.1.7"
    id("org.jlleitschuh.gradle.ktlint") version "15.0.1"
    id("org.jetbrains.kotlinx.kover") version "0.9.11"
}

group = "com.kakehashi"
version = "0.0.1-SNAPSHOT"
description = "kakehashi-backend"

java {
    toolchain {
        languageVersion = JavaLanguageVersion.of(25)
    }
}

repositories {
    mavenCentral()
}

dependencies {
    implementation("org.springframework.boot:spring-boot-starter-actuator")
    implementation("org.springframework.boot:spring-boot-starter-webmvc")
    implementation("org.jetbrains.kotlin:kotlin-reflect")
    implementation("tools.jackson.module:jackson-module-kotlin")
    testImplementation("org.springframework.boot:spring-boot-starter-actuator-test")
    testImplementation("org.springframework.boot:spring-boot-starter-webmvc-test")
    testImplementation("org.jetbrains.kotlin:kotlin-test-junit5")
    testImplementation("com.tngtech.archunit:archunit-junit5:1.4.1")
    testImplementation("org.testcontainers:testcontainers-postgresql")
    testRuntimeOnly("org.postgresql:postgresql")
    testRuntimeOnly("org.junit.platform:junit-platform-launcher")
}

kotlin {
    compilerOptions {
        freeCompilerArgs.add("-Xjsr305=strict")
    }
}

tasks.withType<Test> {
    useJUnitPlatform()
}

// ktlint の版。Dependabot は更新しないので、手で上げる（docs/TODO.md）。上げたら、下の useVersion の Kotlin の版も合わせる
ktlint {
    version.set("1.8.0")
}

// Spring Boot の BOM が ktlint 内の Kotlin のバージョンを 2.4.21 に上書きし、ktlint が動かなくなる。
// ktlint 用の設定だけ、ktlint が使う Kotlin のバージョンに戻す。
// 値は ktlint の ktlint-rule-engine の POM にある kotlin-compiler-embeddable の版（ktlint 1.8.0 は 2.2.21）
configurations.matching { it.name.startsWith("ktlint") }.configureEach {
    resolutionStrategy.eachDependency {
        if (requested.group == "org.jetbrains.kotlin") {
            useVersion("2.2.21")
        }
    }
}

// ./gradlew build でカバレッジの HTML レポート（build/reports/kover/html/）も作る
tasks.named("check") {
    dependsOn("koverHtmlReport")
}
