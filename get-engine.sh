#!/bin/zsh
# Fetches the voice engine and voices (about 380 MB). They are too large to keep with the code.
set -e
cd "$(dirname "$0")"
SUM=934b0b1fec7ca040b557f1ceddfa25fba988b31bd6504e38c119ed2dcf6f68a1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
curl -fL --progress-bar -o "$T/engine.zip" https://github.com/Saurabh9650/sage/releases/download/v1.1/Sage-engine.zip
echo "$SUM  $T/engine.zip" | shasum -a 256 -c - >/dev/null || { echo "The download is damaged. Please try again."; exit 1; }
unzip -qo "$T/engine.zip" -d Engine; echo "Voice engine ready."
