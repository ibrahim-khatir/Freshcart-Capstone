#!/usr/bin/env bash
# Run this in a second terminal during drills (rollouts, drains, pod deletions)
# to see whether users would notice anything.
URL="${URL:-http://localhost:8080}/api/info"
while true; do
  out=$(curl -s -m 2 -w ' HTTP%{http_code}' "$URL" || echo " FAILED")
  printf '%s %s\n' "$(date +%T)" "$(echo "$out" | sed -E 's/.*"pod":"([^"]+)".*"version":"([^"]+)".*(HTTP[0-9]+)/pod=\1 version=\2 \3/')"
  sleep 0.5
done
