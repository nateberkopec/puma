#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
pid=
cleanup() {
  if [[ -n "$pid" ]]; then
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" || true
  fi
  rm -rf "$work"
}
trap cleanup EXIT
for app in hello many_long_headers realistic_response big_response; do
  bundle exec bin/puma -w 0 -t 4:4 -b tcp://127.0.0.1:0 "test/rackup/$app.ru" >"$work/server" 2>&1 &
  pid=$!
  url=
  for ((i=0; i<100; i++)); do
    if ! kill -0 "$pid" 2>/dev/null; then
      tail -30 "$work/server" >&2
      exit 1
    fi
    url=$(awk '/Listening on http:\/\/127\.0\.0\.1:/ {print $NF; exit}' "$work/server")
    if [[ -n "$url" ]] && curl -fsS --max-time 1 -D "$work/headers" -o "$work/body" "$url"; then break; fi
    sleep 0.1
  done
  case "$app" in
    hello) [[ $(<"$work/body") == 'Hello World' ]] ;;
    many_long_headers) [[ $(grep -ic '^x-my-header-' "$work/headers") == 30 && $(<"$work/body") == 'Hello World' ]] ;;
    realistic_response) [[ $(wc -c <"$work/body") -eq 200000 && $(grep -ic '^x-my-header-' "$work/headers") == 25 ]] ;;
    big_response) [[ $(wc -c <"$work/body") -eq 1100000 ]] ;;
  esac
  wrk -t2 -c4 -d1s "$url" >/dev/null
  for ((i=0; i<3; i++)); do
    wrk -t2 -c4 -d4s "$url" >"$work/wrk"
    if grep -Eq 'Socket errors|Non-2xx or 3xx responses' "$work/wrk"; then
      tail "$work/wrk" >&2
      exit 1
    fi
    awk -v app="$app" '/^Requests\/sec:/ && $2+0 > 0 {print app, $2; found=1} END {exit !found}' "$work/wrk" >>"$work/samples"
  done
  kill -INT "$pid"
  wait "$pid"
  pid=
done
ruby .auto/score.rb "$work/samples"
