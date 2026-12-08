# TLA+ model of the thread pool

`ThreadPool.tla` models `Puma::ThreadPool` and, with queue requests off, the accept loop in `Puma::Server#handle_servers`. A model checker explores every interleaving of threads for small pool sizes. Each file in `models/` opens with the property it checks, and `modeled_code.json` lists each method of `lib/puma/thread_pool.rb` as modeled or not, with a reason.

```sh
ruby test/tla/check_drift.rb     # fails, and says what to do, when modeled Ruby changes
ruby test/tla/check_models.rb    # needs tla-rs on PATH
TLA_CHECKER=tlc TLA2TOOLS_JAR=tla2tools.jar ruby test/tla/check_models.rb
```

`.github/workflows/tla.yml` pins the versions of [tla-rs](https://github.com/bbcvc/tla-rs/releases) and [TLC](https://github.com/tlaplus/tlaplus/releases) that CI runs.
