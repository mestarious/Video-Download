allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}
// wireguard_flutter pins compileSdk 31, which its own AndroidX deps reject; the app compiles with 37, so skip that check there.
subprojects {
    if (project.name == "wireguard_flutter") {
        tasks.matching { it.name.endsWith("AarMetadata") }.configureEach { enabled = false }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
