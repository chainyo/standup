#!/bin/sh

set -eu

SCRIPT_DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
REPOSITORY_DIR=$(dirname "$SCRIPT_DIR")
APP_DIR="$REPOSITORY_DIR/dist/Standup.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"

cd "$REPOSITORY_DIR"

swift build -c release --product Standup
BIN_DIR=$(swift build -c release --show-bin-path)

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR"

cp "$BIN_DIR/Standup" "$MACOS_DIR/Standup"
cp "$REPOSITORY_DIR/Resources/Info.plist" "$CONTENTS_DIR/Info.plist"

codesign --force --sign - "$APP_DIR"

printf '%s\n' "Built $APP_DIR"
