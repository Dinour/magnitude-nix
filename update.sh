#!/usr/bin/env nix-shell
#!nix-shell -i bash -p curl jq
# Pin sources.json to a Magnitude release.
#   ./update.sh           latest stable release
#   ./update.sh 0.3.23    that version
# Hashes come from the release's own manifest (magnitude-release.json).
set -euo pipefail
cd "$(dirname "$0")"

repo=magnitudedev/magnitude
prefix='@magnitudedev/cli@'

if [ $# -ge 1 ]; then
  tag="$prefix$1"
else
  tag=$(curl -fsSL "https://api.github.com/repos/$repo/releases?per_page=50" \
    | jq -r --arg p "$prefix" '[.[] | select(.prerelease | not) | .tag_name | select(startswith($p))][0]')
fi

curl -fsSL "https://github.com/$repo/releases/download/$tag/magnitude-release.json" \
  | jq --arg tag "$tag" '
      def artifact(id): first(.artifacts[] | select(.id == id));
      def pin(id): artifact(id) | {file: .filename, sha256};
      {
        version,
        tag: $tag,
        nativeBuild: artifact("icn-base-linux-x64-gnu").nativeBuild,
        "x86_64-linux": {
          cli: pin("cli-only-linux-x64-gnu"),
          engine: pin("icn-base-linux-x64-gnu")
        }
      }' > sources.json.new
mv sources.json.new sources.json
echo "Pinned Magnitude $(jq -r .version sources.json)"
