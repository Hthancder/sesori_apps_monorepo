"""Exercise staged Personal configuration without changing the checkout."""

import plistlib
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "tool" / "prepare_personal_ios.py"


class PreparePersonalIosTest(unittest.TestCase):
    def test_stages_identity_and_removes_only_unsupported_capabilities(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / "app"
            for relative in (
                "ios/Runner/Info.plist",
                "ios/Runner/Runner.entitlements",
                "ios/Runner/RunnerRelease.entitlements",
                "ios/Runner.xcodeproj/project.pbxproj",
            ):
                destination = app / relative
                destination.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(ROOT / "client/app" / relative, destination)

            info_path = app / "ios/Runner/Info.plist"
            original = info_path.read_bytes()
            before = plistlib.loads(original)
            # A future unrelated background capability must survive staging.
            before["UIBackgroundModes"].append("audio")
            info_path.write_bytes(plistlib.dumps(before))
            entitlements_path = app / "ios/Runner/Runner.entitlements"
            entitlements = plistlib.loads(entitlements_path.read_bytes())
            entitlements["example.unrelated-capability"] = True
            entitlements_path.write_bytes(plistlib.dumps(entitlements))

            result = subprocess.run(
                [sys.executable, str(SCRIPT), "--app-dir", str(app)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            info = plistlib.loads(info_path.read_bytes())
            self.assertEqual(info["CFBundleDisplayName"], "Sesori Personal")
            self.assertEqual(info["CFBundleName"], "Sesori Personal")
            self.assertEqual(info["UIBackgroundModes"], ["audio"])
            self.assertFalse(info["FirebaseMessagingAutoInitEnabled"])
            self.assertFalse(info["FirebaseAppDelegateProxyEnabled"])
            self.assertFalse(info["FirebaseMessagingInstallationIdEnabled"])
            self.assertFalse(info["FirebaseCrashlyticsCollectionEnabled"])
            self.assertFalse(info["FIREBASE_ANALYTICS_COLLECTION_ENABLED"])
            self.assertTrue(info["FIREBASE_ANALYTICS_COLLECTION_DEACTIVATED"])
            self.assertFalse(info["GOOGLE_ANALYTICS_DEFAULT_ALLOW_ANALYTICS_STORAGE"])
            self.assertEqual(info["CFBundleURLTypes"], before["CFBundleURLTypes"])
            self.assertEqual(info["NSMicrophoneUsageDescription"], before["NSMicrophoneUsageDescription"])
            self.assertEqual(info["UISupportedInterfaceOrientations"], before["UISupportedInterfaceOrientations"])

            for name in ("Runner.entitlements", "RunnerRelease.entitlements"):
                value = plistlib.loads((app / "ios/Runner" / name).read_bytes())
                self.assertNotIn("aps-environment", value)
                self.assertNotIn("com.apple.developer.associated-domains", value)
                self.assertNotIn("com.apple.developer.applesignin", value)
            self.assertTrue(plistlib.loads(entitlements_path.read_bytes())["example.unrelated-capability"])

            project = (app / "ios/Runner.xcodeproj/project.pbxproj").read_text()
            self.assertEqual(project.count("PRODUCT_BUNDLE_IDENTIFIER = io.github.hthancder.sesori;"), 3)
            self.assertEqual(project.count("PRODUCT_BUNDLE_IDENTIFIER = io.github.hthancder.sesori.RunnerTests;"), 3)
            self.assertEqual(project.count('INFOPLIST_KEY_CFBundleDisplayName = "Sesori Personal";'), 3)
            self.assertNotIn("DEVELOPMENT_TEAM = AQNCF7663C;", project)
            self.assertNotIn("GoogleService-Info.plist", project)


if __name__ == "__main__":
    unittest.main()
