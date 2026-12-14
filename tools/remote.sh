#!/bin/bash
# usage: remote.sh '<shell cmd run on cloud machine in /data/home/godot/shoeshop>'  (~110s max; use setsid nohup for longer)
A=https://api.instabox.sh/v1/machines/m_agqyb7wek6juds2ylos4zue4zy
curl -s -X POST $A/wake >/dev/null
jq -n --arg c "cd /data/home/godot/shoeshop && $1" '{cmd:$c}' > /tmp/rb.$$.json
curl -s -m 130 -X POST $A/exec -H 'Content-Type: application/json' --data @/tmp/rb.$$.json | jq -r '.stdout, .stderr'
rm -f /tmp/rb.$$.json
