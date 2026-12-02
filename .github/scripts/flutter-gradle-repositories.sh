#!/usr/bin/env bash
set -euo pipefail
init_dir="${GRADLE_USER_HOME:-$HOME/.gradle}/init.d"
mkdir -p "$init_dir"
cat > "$init_dir/flutter-plugin-repositories.gradle" <<'GRADLE'
gradle.beforeSettings { settings ->
    if (settings.settingsDir.name == 'gradle' && settings.settingsDir.parentFile.name == 'flutter_tools') {
        settings.pluginManagement.repositories {
            mavenCentral()
            gradlePluginPortal()
        }
    }
}
GRADLE
