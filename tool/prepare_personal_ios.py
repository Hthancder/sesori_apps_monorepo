"""Apply Personal configuration to a disposable staged mobile app."""

import argparse
from pathlib import Path
import plistlib
import re


def prepare(*, app_dir):
    info_path = app_dir / "ios/Runner/Info.plist"
    info = plistlib.loads(info_path.read_bytes())
    info.update({
        "CFBundleDisplayName": "Sesori Personal",
        "CFBundleName": "Sesori Personal",
        "FirebaseMessagingAutoInitEnabled": False,
        "FirebaseAppDelegateProxyEnabled": False,
        "FirebaseMessagingInstallationIdEnabled": False,
        "FirebaseCrashlyticsCollectionEnabled": False,
        "FIREBASE_ANALYTICS_COLLECTION_ENABLED": False,
        "FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED": True,
        "GOOGLE_ANALYTICS_DEFAULT_ALLOW_ANALYTICS_STORAGE": False,
    })
    background_modes = [mode for mode in info.get("UIBackgroundModes", []) if mode != "remote-notification"]
    if background_modes:
        info["UIBackgroundModes"] = background_modes
    else:
        info.pop("UIBackgroundModes", None)
    info_path.write_bytes(plistlib.dumps(info, sort_keys=False))

    for name in ("Runner.entitlements", "RunnerRelease.entitlements"):
        path = app_dir / "ios/Runner" / name
        entitlements = plistlib.loads(path.read_bytes())
        for key in ("aps-environment", "com.apple.developer.associated-domains", "com.apple.developer.applesignin"):
            entitlements.pop(key, None)
        path.write_bytes(plistlib.dumps(entitlements, sort_keys=False))

    project_path = app_dir / "ios/Runner.xcodeproj/project.pbxproj"
    project = project_path.read_text()
    project = project.replace("PRODUCT_BUNDLE_IDENTIFIER = com.sesori.app;",
                              "PRODUCT_BUNDLE_IDENTIFIER = io.github.hthancder.sesori;")
    project = project.replace("PRODUCT_BUNDLE_IDENTIFIER = com.sesori.app.RunnerTests;",
                              "PRODUCT_BUNDLE_IDENTIFIER = io.github.hthancder.sesori.RunnerTests;")
    project = project.replace("INFOPLIST_KEY_CFBundleDisplayName = Sesori;",
                              'INFOPLIST_KEY_CFBundleDisplayName = "Sesori Personal";')
    project = re.sub(r"DEVELOPMENT_TEAM = [^;]+;", 'DEVELOPMENT_TEAM = "";', project)
    # Do not embed upstream Firebase registration in the Personal app. These
    # references each occupy one line in the checked-in Xcode project.
    project = "".join(line for line in project.splitlines(keepends=True)
                      if "GoogleService-Info.plist" not in line)
    project_path.write_text(project)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app-dir", required=True)
    args = parser.parse_args()
    prepare(app_dir=Path(args.app_dir))


if __name__ == "__main__":
    main()
