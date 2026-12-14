#!/bin/bash
# usage: pull.sh <remote abs or project-relative path> <local out>  (chunked, any size)
R="$(dirname "$0")/remote.sh"; : > "$2.b64"
n=$("$R" "base64 -w0 '$1' | wc -c" | head -1); i=0
while [ $i -lt $n ]; do "$R" "base64 -w0 '$1' | cut -c$((i+1))-$((i+500000))" | head -1 >> "$2.b64"; i=$((i+500000)); done
base64 -d "$2.b64" > "$2"; rm "$2.b64"; ls -la "$2"
