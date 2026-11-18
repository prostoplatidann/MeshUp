#!/usr/bin/env python3
"""Applies MEShUp Android customizations & security hardening onto ./android."""
import pathlib
import re
import shutil
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
ANDROID_DIR = ROOT / "android"
OVERLAY_DIR = ROOT / "android_overlay"


def patch_gradle() -> None:
    kts = ANDROID_DIR / "app" / "build.gradle.kts"
    groovy = ANDROID_DIR / "app" / "build.gradle"
    target = kts if kts.exists() else groovy
    if not target.exists():
        raise FileNotFoundError("Could not find android/app/build.gradle(.kts)")

    text = target.read_text(encoding="utf-8")
    if target.suffix == ".kts":
        new_text = re.sub(
            r"minSdk\s*=\s*(?:flutter\.minSdkVersion|\d+)",
            "minSdk = 24",
            text,
            count=1,
        )
    else:
        new_text = re.sub(
            r"minSdkVersion\s+(?:flutter\.minSdkVersion|\d+)",
            "minSdkVersion 24",
            text,
            count=1,
        )
    if new_text == text:
        print("WARN: minSdk pattern not matched directly in", target)
    target.write_text(new_text, encoding="utf-8")
    print("Patched Gradle minSdk=24 in", target.relative_to(ROOT))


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


def patch_manifest() -> None:
    manifest_path = ANDROID_DIR / "app" / "src" / "main" / "AndroidManifest.xml"
    text = manifest_path.read_text(encoding="utf-8")

    # Set clean Russian app label
    text = re.sub(
        r'android:label="[^"]*"',
        'android:label="МЭШап"',
        text,
        count=1,
    )

    # Session & network security hardening:
    # - Disable auto/ADB backups and exclude session vault + WebView cookies from extraction
    # - Enforce strict HTTPS-only (no cleartext HTTP, system CAs only)
    text = _set_or_insert_app_attr(text, "android:allowBackup", "false")
    text = _set_or_insert_app_attr(text, "android:fullBackupContent", "@xml/backup_rules")
    text = _set_or_insert_app_attr(text, "android:dataExtractionRules", "@xml/data_extraction_rules")
    text = _set_or_insert_app_attr(text, "android:usesCleartextTraffic", "false")
    text = _set_or_insert_app_attr(text, "android:networkSecurityConfig", "@xml/network_security_config")

    # Ensure INTERNET permission
    if "android.permission.INTERNET" not in text:
        text = text.replace(
            "<application",
            '    <uses-permission android:name="android.permission.INTERNET"/>\n    <application',
            1,
        )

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

    manifest_path.write_text(text, encoding="utf-8")
    ET.fromstring(text)
    print("Patched AndroidManifest.xml with security rules")


def install_main_activity() -> None:
    kotlin_dir = ANDROID_DIR / "app" / "src" / "main" / "kotlin" / "ru" / "meshup" / "meshup_app"
    kotlin_dir.mkdir(parents=True, exist_ok=True)
    dst = kotlin_dir / "MainActivity.kt"
    shutil.copy2(OVERLAY_DIR / "MainActivity.kt", dst)

    java_dir = ANDROID_DIR / "app" / "src" / "main" / "java"
    if java_dir.exists():
        for p in java_dir.rglob("MainActivity.java"):
            p.unlink()
    print("Installed MainActivity.kt at", dst.relative_to(ROOT))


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
    patch_manifest()
    install_main_activity()
    install_resources()
    print("MEShUp Android overlay applied successfully.")


if __name__ == "__main__":
    main()
