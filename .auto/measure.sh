#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -f tmp/benchmark-env.sh ]]; then source tmp/benchmark-env.sh; fi
stock="$PWD/tmp/ratchet-stock"
[[ $(git -C "$stock" rev-parse HEAD) == 73cd4cd554ddb3e4e4cfd7d5ff4bfd7623e0902a ]]
git -C "$stock" diff --quiet HEAD --
work=$(mktemp -d)
pids=()
urls=()
cleanup() {
  for pid in "${pids[@]}"; do
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" || true
  done
  rm -rf "$work"
}
trap cleanup EXIT
apps=(hello many_long_headers realistic_response big_response)
if [[ ${PUMA_VERIFY_HOLDOUT:-0} == 1 ]]; then apps+=(ci_select); fi
for app in "${apps[@]}"; do
  connections=4
  headers=()
  if [[ "$app" == ci_select ]]; then
    connections=12
    headers=(-H 'Body-Conf: c16')
  fi
  for dir in "$stock" "$PWD"; do
    (cd "$dir" && exec bundle exec bin/puma -w 0 -t 4:4 -b tcp://127.0.0.1:0 "test/rackup/$app.ru") >"$work/server" 2>&1 &
    pid=$!
    pids+=("$pid")
    url=
    for ((i=0; i<100; i++)); do
      if ! kill -0 "$pid" 2>/dev/null; then
        tail -30 "$work/server" >&2
        exit 1
      fi
      url=$(awk '/Listening on http:\/\/127\.0\.0\.1:/ {print $NF; exit}' "$work/server")
      if [[ -n "$url" ]] && curl -fsS --max-time 1 -D "$work/headers" -o "$work/body" "${headers[@]}" "$url"; then break; fi
      sleep 0.1
    done
    case "$app" in
      hello) [[ $(<"$work/body") == 'Hello World' ]] ;;
      many_long_headers) [[ $(grep -ic '^x-my-header-' "$work/headers") == 30 && $(<"$work/body") == 'Hello World' ]] ;;
      realistic_response) [[ $(wc -c <"$work/body") -eq 200000 && $(grep -ic '^x-my-header-' "$work/headers") == 25 ]] ;;
      big_response) [[ $(wc -c <"$work/body") -eq 1100000 ]] ;;
      ci_select) [[ $(wc -c <"$work/body") -eq 16384 ]] && grep -iq '^transfer-encoding: chunked' "$work/headers" || exit 1 ;;
    esac
    urls+=("$url")
    wrk -t2 -c"$connections" -d1s "${headers[@]}" "$url" >/dev/null
  done
  for pair in 0 1 2 3; do
    for side in "$((pair % 2))" "$((1 - pair % 2))"; do
      wrk -t2 -c"$connections" -d3s "${headers[@]}" "${urls[$side]}" >"$work/wrk"
      if grep -Eq 'Socket errors|Non-2xx or 3xx responses' "$work/wrk"; then
        tail "$work/wrk" >&2
        exit 1
      fi
      awk -v a="$app" -v p="$pair" -v s="$side" '/^Requests\/sec:/ && $2+0 > 0 {print a, p, s, $2; found=1} END {exit !found}' "$work/wrk" >>"$work/samples"
    done
  done
  for pid in "${pids[@]}"; do kill -INT "$pid"; wait "$pid"; done
  pids=()
  urls=()
done
ruby .auto/score.rb "$work/samples"
