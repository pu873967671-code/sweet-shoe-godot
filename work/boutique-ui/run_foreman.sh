#!/bin/bash
# Foreman chunk: agy Claude first; if agy hits its usage limit, fall back to Kilo Sonnet (user rule 2026-12-11).
cd /workspace/projects/e770d528-6edc-4a71-819a-ed105f9d8939
B=work/boutique-ui
PROMPT="Read $B/BRIEF.md and (if it exists) $B/PROGRESS.md, then continue the job as the foreman. Work until done or about 15 minutes, then update $B/PROGRESS.md. When everything in Acceptance is done, write $B/RESULT.md."
if [ "$1" != kilo ] && [ ! -f $B/.agy_limited ]; then
  timeout 1020 ~/.local/bin/agy --model claude-opus-5-5-high --dangerously-skip-permissions -p "$PROMPT" > $B/.last.log 2>&1; rc=$?
  cat $B/.last.log >> $B/foreman.log
  if grep -q "RESOURCE_EXHAUSTED\|usage limit reached" $B/.last.log; then touch $B/.agy_limited; else echo "chunk(agy) exit $rc $(date)" >> $B/foreman.log; exit 0; fi
fi
echo "== Kilo Sonnet foreman $(date)" >> $B/foreman.log
timeout 1020 ~/.npm-global/bin/kilo run --auto -m kgw/anthropic/claude-sonnet-5.5 "$PROMPT (You are Kilo Claude acting as foreman because Antigravity's Claude is out of quota. You may do the final aesthetic check yourself.)" 2>&1 | grep -v "^INFO" >> $B/foreman.log
echo "chunk(kilo) exit $? $(date)" >> $B/foreman.log
~/.npm-global/bin/kilo stats 2>&1 | grep -v "^INFO" | tail -30 >> $B/kilo_stats.log
