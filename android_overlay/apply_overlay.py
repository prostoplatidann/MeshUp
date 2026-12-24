#!/usr/bin/env python3
"""Applies MEShUp Android customizations, biometrics, notifications & security onto ./android."""
import os
import pathlib
import re
import shutil
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID_DIR = ROOT / "android"
OVERLAY_DIR = ROOT / "android_overlay"


def _dev_id_suffix() -> str:
    """Optional `MESHUP_ID_SUFFIX` (for example `.dev`) makes a local build
    installable *next to* the user's release app instead of replacing it, so a
    development APK never touches the real diary data."""
    raw = os.environ.get("MESHUP_ID_SUFFIX", "").strip()
    if not raw:
        return ""
    if not re.fullmatch(r"\.[a-z0-9_]{1,20}", raw):
        raise ValueError(f"Invalid MESHUP_ID_SUFFIX: {raw!r}")
    return raw


def patch_gradle() -> None:
    kts = ANDROID_DIR / "app" / "build.gradle.kts"
    groovy = ANDROID_DIR / "app" / "build.gradle"
    target = kts if kts.exists() else groovy
    if not target.exists():
        raise FileNotFoundError("Could not find android/app/build.gradle(.kts)")

    text = target.read_text(encoding="utf-8")
    if target.suffix == ".kts":
        text = re.sub(
            r"minSdk\s*=\s*(?:flutter\.minSdkVersion|\d+)",
            "minSdk = 24",
            text,
            count=1,
        )
        dep_lines = []
        if "androidx.biometric:biometric" not in text:
            dep_lines.append('    implementation("androidx.biometric:biometric:1.1.0")')
        if "androidx.core:core-ktx" not in text:
            dep_lines.append('    implementation("androidx.core:core-ktx:1.13.1")')
        if "xms-wearable-lib_1.4_release.aar" not in text:
            dep_lines.append('    implementation(files("libs/xms-wearable-lib_1.4_release.aar"))')
        if "dev.rikka.shizuku:api" not in text:
            dep_lines.append('    implementation("dev.rikka.shizuku:api:13.1.5")')
        if "dev.rikka.shizuku:provider" not in text:
            dep_lines.append('    implementation("dev.rikka.shizuku:provider:13.1.5")')
        if dep_lines:
            text = text.rstrip() + "\n\ndependencies {\n" + "\n".join(dep_lines) + "\n}\n"
    else:
        text = re.sub(
            r"minSdkVersion\s+(?:flutter\.minSdkVersion|\d+)",
            "minSdkVersion 24",
            text,
            count=1,
        )
        dep_lines = []
        if "androidx.biometric:biometric" not in text:
            dep_lines.append("    implementation 'androidx.biometric:biometric:1.1.0'")
        if "androidx.core:core-ktx" not in text:
            dep_lines.append("    implementation 'androidx.core:core-ktx:1.13.1'")
        if "xms-wearable-lib_1.4_release.aar" not in text:
            dep_lines.append("    implementation files('libs/xms-wearable-lib_1.4_release.aar')")
        if "dev.rikka.shizuku:api" not in text:
            dep_lines.append("    implementation 'dev.rikka.shizuku:api:13.1.5'")
        if "dev.rikka.shizuku:provider" not in text:
            dep_lines.append("    implementation 'dev.rikka.shizuku:provider:13.1.5'")
        if dep_lines:
            text = text.rstrip() + "\n\ndependencies {\n" + "\n".join(dep_lines) + "\n}\n"

    # Both versions of the Flutter wrapper declare an android {} application block.
    if "// MEShUp: fast release" not in text:
        crunch = "isCrunchPngs" if target.suffix == ".kts" else "crunchPngs"
        block = (
            "android {\n    // MEShUp: fast release\n"
            "    lint {\n        checkReleaseBuilds = false\n        abortOnError = false\n    }\n"
            f'    buildTypes.getByName("release") {{ {crunch} = false }}'
        )
        text, n = re.subn(r"(?m)^android\s*\{", block, text, count=1)
        if n != 1:
            raise ValueError("Android Gradle plugin block not found")
    if "buildFeatures" not in text:
        text = text.replace(
            "// MEShUp: fast release",
            "// MEShUp: fast release\n    buildFeatures { aidl = true }"
            if target.suffix == ".kts" else
            "// MEShUp: fast release\n    buildFeatures { aidl true }",
            1,
        )
    if "proguard-meshup.pro" not in text:
        text = text.replace(
            "// MEShUp: fast release",
            "// MEShUp: fast release\n    buildTypes.getByName(\"release\") { "
            "proguardFiles(getDefaultProguardFile(\"proguard-android-optimize.txt\"), \"proguard-meshup.pro\") }"
            if target.suffix == ".kts" else
            "// MEShUp: fast release\n    buildTypes.getByName(\"release\") { "
            "proguardFiles getDefaultProguardFile(\"proguard-android-optimize.txt\"), \"proguard-meshup.pro\" }",
            1,
        )
    # Local development APK: a separate applicationId keeps it side by side with
    # the installed release app (no data loss, no signature clash).
    suffix = _dev_id_suffix()
    if suffix and "// MEShUp: dev id" not in text:
        marker = "// MEShUp: fast release"
        dev_block = (
            "    // MEShUp: dev id\n"
            f'    defaultConfig {{ applicationIdSuffix = "{suffix}" }}\n'
            if target.suffix == ".kts" else
            "    // MEShUp: dev id\n"
            f'    defaultConfig {{ applicationIdSuffix "{suffix}" }}\n'
        )
        text = text.replace(marker, marker + "\n" + dev_block.rstrip("\n"), 1)

    if "// MeshUp Frog CPU" not in text:
        if target.suffix == ".kts":
            text += '\n// MeshUp Frog CPU\nandroid { externalNativeBuild { cmake { path = file("src/main/cpp/CMakeLists.txt") } } }\n'
        else:
            text += '\n// MeshUp Frog CPU\nandroid { externalNativeBuild { cmake { path file("src/main/cpp/CMakeLists.txt") } } }\n'

    # --target-platform selects Flutter AOT targets, but native dependencies in
    # Android libraries can still contribute other ABIs. Match the actual APK
    # packaging filters to the phone architectures chosen by the workflow.
    # Local builds keep their usual debug/emulator configuration.
    start, end = "// MEShUp: CI APK", "// MEShUp: end CI APK"
    text = re.sub(rf"\n{re.escape(start)}\n.*?{re.escape(end)}\n", "\n", text, flags=re.S)
    ref = os.environ.get("GITHUB_REF", "")
    branch, tag = ref.startswith("refs/heads/"), ref.startswith("refs/tags/v")
    if branch or tag:
        abis = ["arm64-v8a", "armeabi-v7a"] if tag else ["arm64-v8a"]
        lines = [start, "android {", "    defaultConfig {", "        ndk {", "            abiFilters.clear()"]
        lines.extend(f'            abiFilters.add("{abi}")' for abi in abis)
        lines.extend(["        }", "    }"])
        if branch:
            # Test APKs are still Dart AOT release, but do not need R8 shrinking.
            flags = ("isMinifyEnabled = false; isShrinkResources = false"
                     if target.suffix == ".kts" else "minifyEnabled false; shrinkResources false")
            lines.append('    buildTypes.getByName("release") { ' + flags + ' }')
        text = text.rstrip() + "\n\n" + "\n".join([*lines, "}", end]) + "\n"
    target.write_text(text, encoding="utf-8")
    print("Patched Gradle (minSdk=24 + androidx.biometric) in", target.relative_to(ROOT))


def patch_gradle_properties() -> None:
    path = ANDROID_DIR / "gradle.properties"
    flags = {
        "org.gradle.jvmargs": "-Xmx4g -XX:+UseParallelGC -XX:MaxMetaspaceSize=1g -Dfile.encoding=UTF-8",
        "org.gradle.parallel": "true",
        "org.gradle.caching": "true",
        "org.gradle.configuration-cache": "false",
        "kotlin.incremental": "true",
        "android.enableJetifier": "false",
    }
    # Keep unrelated wrapper properties, replace (don't append duplicates).
    lines = [line for line in path.read_text().splitlines()
             if line.partition("=")[0].strip() not in flags]
    path.write_text("\n".join(lines + [f"{k}={v}" for k, v in flags.items()]) + "\n")


def _set_or_insert_app_attr(manifest_text: str, attr_name: str, attr_value: str) -> str:
    pattern = rf'{re.escape(attr_name)}="[^"]*"'
    replacement = f'{attr_name}="{attr_value}"'
    if re.search(pattern, manifest_text):
        return re.sub(pattern, replacement, manifest_text, count=1)
    return manifest_text.replace(
        "<application",
        f"<application\n        {replacement}",
        1,
    )


def _ensure_permission(manifest_text: str, perm: str) -> str:
    if perm in manifest_text:
        return manifest_text
    return manifest_text.replace(
        "<application",
        f'    <uses-permission android:name="{perm}"/>\n    <application',
        1,
    )


def patch_manifest() -> None:
    manifest_path = ANDROID_DIR / "app" / "src" / "main" / "AndroidManifest.xml"
    text = manifest_path.read_text(encoding="utf-8")

    # Set clean Russian app label
    suffix = _dev_id_suffix()
    label = "МЭШап dev" if suffix else "МЭШап"
    text = re.sub(
        r'android:label="[^"]*"',
        f'android:label="{label}"',
        text,
        count=1,
    )

    # Security hardening attributes on <application>
    text = _set_or_insert_app_attr(text, "android:allowBackup", "false")
    text = _set_or_insert_app_attr(text, "android:fullBackupContent", "@xml/backup_rules")
    text = _set_or_insert_app_attr(text, "android:dataExtractionRules", "@xml/data_extraction_rules")
    text = _set_or_insert_app_attr(text, "android:usesCleartextTraffic", "false")
    text = _set_or_insert_app_attr(text, "android:networkSecurityConfig", "@xml/network_security_config")

    # Required permissions (internet, biometric unlock, local event notifications)
    for perm in (
        "android.permission.INTERNET",
        "android.permission.ACCESS_NETWORK_STATE",
        "android.permission.REQUEST_INSTALL_PACKAGES",
        "android.permission.HIDE_OVERLAY_WINDOWS",
        "android.permission.DETECT_SCREEN_CAPTURE",
        "android.permission.USE_BIOMETRIC",
        "android.permission.POST_NOTIFICATIONS",
        "android.permission.RECEIVE_BOOT_COMPLETED",
        "android.permission.BLUETOOTH_CONNECT",
    ):
        text = _ensure_permission(text, perm)

    if 'android:name="android.permission.BLUETOOTH"' not in text:
        text = text.replace("<application", '<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>\n    <application', 1)
    if ".WatchAutoJob" not in text:
        text = text.replace("</application>", '<service android:name="ru.meshup.meshup_app.WatchAutoJob" android:permission="android.permission.BIND_JOB_SERVICE" android:exported="true"/>\n    </application>', 1)
    if ".BandSerialActivity" not in text:
        text = text.replace("</application>", '<activity android:name="ru.meshup.meshup_app.BandSerialActivity" android:exported="false" android:configChanges="orientation|screenSize|keyboardHidden|uiMode" android:windowSoftInputMode="adjustResize"/>\n    </application>', 1)

    paths = manifest_path.parent / "res" / "xml" / "meshup_updates.xml"
    paths.parent.mkdir(parents=True, exist_ok=True)
    paths.write_text('<paths><cache-path name="updates" path="updates/" /><cache-path name="watch" path="watch/" /><cache-path name="pins" path="meshup_pins_v2/" /><cache-path name="readerpreview" path="meshup_reader_preview/" /></paths>', encoding="utf-8")
    if ".UpdateFileProvider" not in text:
        provider = """
        <provider android:name="ru.meshup.meshup_app.UpdateFileProvider"
            android:authorities="${applicationId}.updates"
            android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS"
                android:resource="@xml/meshup_updates"/>
        </provider>
"""
        text = text.replace("</application>", provider + "    </application>", 1)

    # Shizuku provider: reads Mi Fitness data with the shell (ADB) identity the user granted.
    if "rikka.shizuku.ShizukuProvider" not in text:
        shizuku = (
            "        <provider\n"
            '            android:name="rikka.shizuku.ShizukuProvider"\n'
            '            android:authorities="${applicationId}.shizuku"\n'
            '            android:multiprocess="false"\n'
            '            android:enabled="true"\n'
            '            android:exported="true"\n'
            '            android:permission="android.permission.INTERACT_ACROSS_USERS_FULL" />\n'
        )
        text = text.replace("</application>", shizuku + "    </application>", 1)

    # Register local event notification BroadcastReceiver
    if ".NotificationReceiver" not in text:
        receiver_xml = (
            "        <receiver\n"
            '            android:name=".NotificationReceiver"\n'
            '            android:exported="false">\n'
            "            <intent-filter>\n"
            '                <action android:name="android.intent.action.BOOT_COMPLETED" />\n'
            '                <action android:name="ru.meshup.meshup_app.EVENT_REMINDER" />\n'
            "            </intent-filter>\n"
            "        </receiver>\n"
        )
        text = text.replace("    </application>", f"{receiver_xml}    </application>", 1)

    # Ensure <queries> for url_launcher Custom Tabs / external browser on Android 11+
    if "<queries>" not in text:
        queries_block = (
            "    <queries>\n"
            "        <intent>\n"
            '            <action android:name="android.intent.action.VIEW" />\n'
            '            <data android:scheme="https" />\n'
            "        </intent>\n"
            "        <intent>\n"
            '            <action android:name="android.intent.action.VIEW" />\n'
            '            <data android:scheme="http" />\n'
            "        </intent>\n"
            "    </queries>\n"
        )
        text = text.replace("</manifest>", f"{queries_block}</manifest>", 1)
    elif 'android:scheme="https"' not in text:
        https_intent = (
            "        <intent>\n"
            '            <action android:name="android.intent.action.VIEW" />\n'
            '            <data android:scheme="https" />\n'
            "        </intent>\n"
        )
        text = text.replace("<queries>", f"<queries>\n{https_intent}", 1)

    if ".FrogInferenceService" not in text:
        text=text.replace("</application>", '<service android:name=".FrogInferenceService" android:exported="false" android:isolatedProcess="true" android:process=":frog_inference" /></application>',1)
    manifest_path.write_text(text, encoding="utf-8")
    ET.fromstring(text)
    print("Patched AndroidManifest.xml (security, biometrics & notifications)")


def install_kotlin_sources() -> None:
    kotlin_dir = ANDROID_DIR / "app" / "src" / "main" / "kotlin" / "ru" / "meshup" / "meshup_app"
    kotlin_dir.mkdir(parents=True, exist_ok=True)
    for kt_file in ("MainActivity.kt", "FrogModels.kt", "FrogRuntimePolicy.kt", "LocalReaderBridge.kt", "FrogMediaPresence.kt", "ApkUpdater.kt", "WatchInstaller.kt", "BandSerialActivity.kt", "WatchAutoJob.kt", "BandPairingVault.kt", "NotificationReceiver.kt", "WatchSyncBridge.kt", "NativeDiagnostics.kt", "MiFitnessAccess.kt", "ShizukuShellService.kt"):
        dst = kotlin_dir / kt_file
        shutil.copy2(OVERLAY_DIR / kt_file, dst)
        print("Installed", dst.relative_to(ROOT))

    shutil.copytree(OVERLAY_DIR/"frog_engine",ANDROID_DIR/"app"/"src"/"main"/"cpp",dirs_exist_ok=True)

    java_dir = ANDROID_DIR / "app" / "src" / "main" / "java"
    policy_dir = java_dir / "ru" / "meshup" / "meshup_app"
    policy_dir.mkdir(parents=True, exist_ok=True)
    for name in ("PinPenalty.java", "WatchShareGate.java", "PrivatePinCache.java", "ReaderArchive.java"):
        shutil.copy2(OVERLAY_DIR / name, policy_dir / name)
    shutil.copytree(OVERLAY_DIR / "archive_patcher" / "src", java_dir, dirs_exist_ok=True)
    if java_dir.exists():
        for p in java_dir.rglob("MainActivity.java"):
            p.unlink()


def install_watch_libs() -> None:
    """Install the Xiaomi Wearable interconnect SDK (xms-wearable-lib 1.4)."""
    libs_src = OVERLAY_DIR / "libs"
    aar = libs_src / "xms-wearable-lib_1.4_release.aar"
    if not aar.exists():
        raise FileNotFoundError(aar)
    libs_dst = ANDROID_DIR / "app" / "libs"
    libs_dst.mkdir(parents=True, exist_ok=True)
    for item in sorted(libs_src.glob("*.aar")):
        dst = libs_dst / item.name
        shutil.copy2(item, dst)
        print("Installed", dst.relative_to(ROOT))


def install_aidl() -> None:
    """AIDL for the Shizuku user service that reads Mi Fitness data as shell."""
    src = OVERLAY_DIR / "aidl"
    if not src.exists():
        return
    dst = ANDROID_DIR / "app" / "src" / "main" / "aidl"
    shutil.copytree(src, dst, dirs_exist_ok=True)
    print("Installed", dst.relative_to(ROOT))


def install_resources() -> None:
    res_src = OVERLAY_DIR / "res"
    res_dst = ANDROID_DIR / "app" / "src" / "main" / "res"
    anydpi = res_dst / "mipmap-anydpi-v26"
    if anydpi.exists():
        shutil.rmtree(anydpi)
    for folder in res_src.iterdir():
        if folder.is_dir():
            target = res_dst / folder.name
            target.mkdir(parents=True, exist_ok=True)
            for item in folder.iterdir():
                shutil.copy2(item, target / item.name)
    print("Installed MEShUp launcher icons & XML security policies")


def main() -> None:
    patch_gradle()
    patch_gradle_properties()
    patch_manifest()
    install_kotlin_sources()
    install_watch_libs()
    install_aidl()
    install_resources()
    proguard = OVERLAY_DIR / "proguard-meshup.pro"
    if proguard.exists():
        shutil.copyfile(proguard, ANDROID_DIR / "app" / "proguard-meshup.pro")
    assets = ANDROID_DIR / "app/src/main/assets/band"
    assets.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(ROOT / "band-installer/installer.html", assets / "installer.html")
    licenses = assets.parent / "licenses"
    licenses.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(OVERLAY_DIR / "archive_patcher" / "LICENSE", licenses / "archive-patcher.txt")
    print("MEShUp Android overlay applied successfully.")


if __name__ == "__main__":
    main()
