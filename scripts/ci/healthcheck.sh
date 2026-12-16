#!/usr/bin/env bash
# Public HTTPS checks only; this job has no AWS credentials or database secrets.
set -euo pipefail

attempts="${HEALTH_ATTEMPTS:-18}"
[[ "$attempts" =~ ^([1-9]|1[0-8])$ ]] || { echo 'Invalid health retry count'; exit 1; }
response_file="$(mktemp)"
trap 'rm -f -- "$response_file"' EXIT

check_endpoint() {
  local url="$1" expected="$2" code attempt
  for ((attempt=1; attempt<=attempts; attempt++)); do
    # Fail on HTTP errors; require HTTPS and verify the certificate. Do not follow redirects.
    if code=$(curl --silent --show-error --fail --proto '=https' --tlsv1.2 \
      --connect-timeout 5 --max-time 10 --output "$response_file" \
      --write-out '%{http_code}' "$url") && [[ "$code" == '200' ]] && \
      python3 - "$response_file" "$expected" 2>/dev/null <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as response:
    payload = json.load(response)
sys.exit(0 if isinstance(payload, dict) and payload.get("status") == sys.argv[2] else 1)
PY
    then
      echo "Verified $url"
      return 0
    fi
    echo "Health check attempt $attempt/$attempts failed for $url"
    if ((attempt < attempts)); then sleep 5; fi
  done
  # The nonzero exit makes the GitHub job and deployment workflow fail.
  echo "Unhealthy endpoint: $url" >&2
  return 1
}

# Liveness proves the API responds; readiness also checks database access.
check_endpoint 'https://tm.canopyops.faraazmo.co.uk/health' 'ok'
check_endpoint 'https://tm.canopyops.faraazmo.co.uk/health/ready' 'ready'