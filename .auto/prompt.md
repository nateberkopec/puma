# Puma wrk throughput

Use the existing hello, many_long_headers, realistic_response and big_response Rack apps with a single loopback Puma process, four threads and four keep-alive connections. Do not change the apps, the offered load or the score during a run series. Keep HTTP behavior intact.

Build with `bundle install && bundle exec rake compile`. Put wrk 4.x on PATH, initialize a higher-is-better `combined_rps` experiment, and run `.auto/measure.sh` via pi-autoresearch. Each workload warms up for one second, then contributes the median of three four-second samples. The geometric mean of the four medians is `raw_rps`. To advance the ratchet, beat the previous kept mean by at least 2%, with no individual median falling by more than 3%. Otherwise report the existing score so the extension discards the tie. The score is local to the machine, Ruby build and power settings.

Measure only changes to Puma, and verify apparent gains against the unmodified code again before reporting them. Response and Rack server tests run after measurement. Use only a dedicated worktree: the extension stages changes on keeps and removes untracked files on discards. Ensure Git signs commits when running the extension here.
