#!/bin/bash
# usage: push.sh <path relative to godot-shoeshop> ...   uploads local mirror files to the cloud project (60KB chunks)
D=$(dirname "$0")/../godot-shoeshop
for f in "$@"; do
  b=$(base64 -w0 "$D/$f"); n=${#b}; i=0; first=1
  "$(dirname "$0")/remote.sh" "mkdir -p \$(dirname '$f') && : > /tmp/up.b64" >/dev/null
  while [ $i -lt $n ]; do "$(dirname "$0")/remote.sh" "printf %s '${b:$i:60000}' >> /tmp/up.b64" >/dev/null; i=$((i+60000)); done
  "$(dirname "$0")/remote.sh" "base64 -d /tmp/up.b64 > '$f' && md5sum '$f'"; md5sum "$D/$f"
done
