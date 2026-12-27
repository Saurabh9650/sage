#!/bin/zsh
# Fetches the voice engine and voices (367 MB). They are too large to keep with the code.
set -e
cd "$(dirname "$0")"
SUM=a47bcb6b61836fabd025f9ad1d5bd57db7edea4d2cdf9aee0af33308c18944c1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
curl -fL --progress-bar -o "$T/engine.zip" https://github.com/Saurabh9650/sage/releases/download/v1.0/Sage-engine.zip
echo "$SUM  $T/engine.zip" | shasum -a 256 -c - >/dev/null || { echo "The download is damaged. Please try again."; exit 1; }
unzip -qo "$T/engine.zip" -d Engine; echo "Voice engine ready."
