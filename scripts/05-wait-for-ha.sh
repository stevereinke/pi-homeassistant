#!/usr/bin/env bash
# After the first boot, waits until Home Assistant offers onboarding.
#
# Usage: scripts/05-wait-for-ha.sh IP [MINUTES]   (default: 40 minutes)

source "$(dirname "$0")/lib.sh"

ip="${1:?Usage: $0 IP [MINUTES]}"
minutes="${2:-40}"
deadline=$(( SECONDS + minutes * 60 ))

echo "Waiting for http://$ip:8123 ..."
while (( SECONDS < deadline )); do
  # -L: during onboarding, :8123 redirects to the onboarding page on port 80.
  code="$(curl -sL -m 5 -o /dev/null -w '%{http_code}' "http://$ip:8123/api/onboarding" || true)"
  if [[ "$code" == "200" ]]; then
    echo "Ready after ${SECONDS}s – open http://$ip:8123 to set up."
    exit 0
  fi
  sleep 10
done

observer="$(curl -s -m 5 "http://$ip:4357/" | grep -oiE 'unhealthy|healthy' | head -1 || true)"
die "Not ready after $minutes minutes (HTTP $code, observer: ${observer:-unreachable})"
