#!/bin/bash
# Notarizes build/ScreenClip.app and produces build/ScreenClip.zip, ready to share.
# Needs NOTARY_KEY (path to .p8), NOTARY_KEY_ID and NOTARY_ISSUER.
set -euo pipefail
cd "$(dirname "$0")/build"
rm -f upload.zip ScreenClip.zip
ditto -c -k --keepParent ScreenClip.app upload.zip
xcrun notarytool submit upload.zip --key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait --timeout 9m
rm upload.zip
xcrun stapler staple ScreenClip.app
ditto -c -k --keepParent ScreenClip.app ScreenClip.zip
