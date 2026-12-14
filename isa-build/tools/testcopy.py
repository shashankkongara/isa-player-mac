"""Shared guard for the Python test tools: they may only drive the test build
(bundle id com.isaplayer.app.test, its own settings), never a copy that shares the user's preferences."""
import os, plistlib, sys

def require_test_copy(app):
    info = os.path.join(app, "Contents", "Info.plist")
    try:
        bid = plistlib.load(open(info, "rb")).get("CFBundleIdentifier")
    except OSError:
        bid = None
    if bid != "com.isaplayer.app.test":
        sys.exit(f"Not a test build ({bid}): {app}\nBuild one with: ISA_DERIVED=build-test.noindex zsh isa-build/build.sh")
