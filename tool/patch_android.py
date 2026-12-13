"""Patches the Android project that `flutter create` generates in CI:
Firebase (google-services) plugin, minSdk for Firebase Auth, and release
signing with the permanent key when it is provided via environment."""
import os
import re
import sys
from pathlib import Path

android = Path("android")


def fail(msg: str) -> None:
    print(f"::error::patch_android: {msg}")
    sys.exit(1)


def edit(path: Path, fn) -> None:
    if not path.exists():
        fail(f"{path} not found")
    text = path.read_text()
    new = fn(text)
    path.write_text(new)
    print(f"patched {path}")


kts = (android / "settings.gradle.kts").exists()
settings = android / ("settings.gradle.kts" if kts else "settings.gradle")
app = android / "app" / ("build.gradle.kts" if kts else "build.gradle")


def patch_settings(t: str) -> str:
    if "com.google.gms.google-services" in t:
        return t
    line = ('    id("com.google.gms.google-services") version "4.4.2" apply false\n' if kts
            else '    id "com.google.gms.google-services" version "4.4.2" apply false\n')
    m = re.search(r"plugins\s*\{\n", t)
    if not m:
        fail("no plugins block in settings")
    return t[: m.end()] + line + t[m.end():]


def patch_app(t: str) -> str:
    if "com.google.gms.google-services" not in t:
        m = re.search(r"plugins\s*\{\n", t)
        if not m:
            fail("no plugins block in app build file")
        t = t[: m.end()] + ('    id("com.google.gms.google-services")\n' if kts else '    id "com.google.gms.google-services"\n') + t[m.end():]

    # Firebase Auth needs minSdk 23.
    t, n = re.subn(r"minSdk\s*=\s*flutter\.minSdkVersion", "minSdk = maxOf(23, flutter.minSdkVersion)" if kts
                   else "minSdk = Math.max(23, flutter.minSdkVersion)", t)
    if n == 0:
        t, n = re.subn(r"minSdkVersion\s+flutter\.minSdkVersion", "minSdkVersion Math.max(23, flutter.minSdkVersion)", t)
    if n == 0:
        print("::warning::minSdk line not found; leaving as generated")

    if os.environ.get("KEYSTORE_PATH") and os.environ.get("KEYSTORE_PASSWORD"):
        if kts:
            block = (
                '    signingConfigs {\n'
                '        create("release") {\n'
                '            storeFile = file(System.getenv("KEYSTORE_PATH"))\n'
                '            storePassword = System.getenv("KEYSTORE_PASSWORD")\n'
                '            keyAlias = "doctors_calendar"\n'
                '            keyPassword = System.getenv("KEYSTORE_PASSWORD")\n'
                '        }\n'
                '    }\n\n'
            )
            new_cfg = 'signingConfig = signingConfigs.getByName("release")'
        else:
            block = (
                '    signingConfigs {\n'
                '        release {\n'
                '            storeFile file(System.getenv("KEYSTORE_PATH"))\n'
                '            storePassword System.getenv("KEYSTORE_PASSWORD")\n'
                '            keyAlias "doctors_calendar"\n'
                '            keyPassword System.getenv("KEYSTORE_PASSWORD")\n'
                '        }\n'
                '    }\n\n'
            )
            new_cfg = "signingConfig signingConfigs.release"
        m = re.search(r"\n(\s*)buildTypes\s*\{", t)
        if not m:
            fail("no buildTypes block")
        t = t[: m.start() + 1] + block + t[m.start() + 1:]
        t, n = re.subn(r'signingConfig\s*=?\s*signingConfigs\.(getByName\("debug"\)|debug)', new_cfg, t)
        if n == 0:
            fail("release signingConfig line not found")
        print("release signing: permanent key")
    else:
        print("::warning::No KEYSTORE secrets set; release APK is signed with a temporary debug key")
    return t


edit(settings, patch_settings)
edit(app, patch_app)
