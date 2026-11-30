#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -f tmp/benchmark-env.sh ]]; then source tmp/benchmark-env.sh; fi
bundle exec ruby -Itest -e 'ARGV.each { |path| require_relative path }' test/test_response_header.rb test/test_puma_server.rb test/test_rack_server.rb
