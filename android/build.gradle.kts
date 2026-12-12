import java.io.File
import java.nio.file.FileVisitResult
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.SimpleFileVisitor
import java.nio.file.attribute.BasicFileAttributes
import java.nio.file.attribute.DosFileAttributeView

fun clearWindowsReadOnlyDirs(root: File) {
    val osName = System.getProperty("os.name").orEmpty()
    if (!osName.contains("Windows", ignoreCase = true) || !root.exists()) return
    Files.walkFileTree(
        root.toPath(),
        object : SimpleFileVisitor<Path>() {
            override fun preVisitDirectory(dir: Path, attrs: BasicFileAttributes): FileVisitResult {
                runCatching {
                    val view = Files.getFileAttributeView(dir, DosFileAttributeView::class.java)
                    if (view != null && view.readAttributes().isReadOnly) {
                        view.setReadOnly(false)
                    }
                }
                return FileVisitResult.CONTINUE
            }

            override fun visitFileFailed(file: Path, exc: java.io.IOException): FileVisitResult {
                return FileVisitResult.CONTINUE
            }
        }
    )
}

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
val buildDirFile: File = newBuildDir.asFile

gradle.taskGraph.whenReady {
    clearWindowsReadOnlyDirs(buildDirFile)
}

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
    tasks.matching { it.name.startsWith("merge") || it.name.startsWith("package") }.configureEach {
        doFirst {
            clearWindowsReadOnlyDirs(buildDirFile)
        }
    }
}
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    doFirst {
        clearWindowsReadOnlyDirs(buildDirFile)
    }
    delete(rootProject.layout.buildDirectory)
}
