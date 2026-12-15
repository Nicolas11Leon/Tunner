val useCiMavenMirror = System.getenv("TUNNER_CI_MAVEN_MIRROR") == "true"

allprojects {
    if (useCiMavenMirror) {
        buildscript.repositories {
            maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2/") }
        }
    }
    repositories {
        if (useCiMavenMirror) {
            maven { url = uri("https://maven-central.storage-download.googleapis.com/maven2/") }
        }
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
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
