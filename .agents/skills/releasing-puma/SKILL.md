---
name: releasing-puma
description: Cut and publish a Puma release. Use for patch releases on X-Y-stable, minor/major releases from main, backporting fixes to stable branches, or building and pushing gems, tags and GitHub releases.
---

Follow [RELEASING.md](../../../governance/RELEASING.md) in order. The scripts in `scripts/` enforce the mechanical rules; run them and fix what they report. This file covers only what they can't check.

The **maintainer** is the human releasing. They hold the GPG key and the RubyGems MFA. Each of these waits for their explicit yes: confirming the series, versions and commit list; pushing the release branch and opening its PR; merging; pushing the tag; pushing the gems; and each PR to `main`.

Work under `tmp/release/` in the repo root.

Stop and ask the maintainer before pushing anything that contains a fix for an unpublished advisory.

## Backports

Prove each skipped commit is not applicable with `git grep` or `git log`, and write down each conflict resolution and its reasoning for the maintainer.

Then get a different model to review the backport, assuming it is wrong until evidence says otherwise:

1. **Fidelity**: `git range-diff` against main's commits. Dropped hunks, dropped tests, extra changes.
2. **Completeness**: older copies of the fixed code that only this branch still has.
3. **Not applicable** claims, verified independently.
4. **Scope**: every file touched outside `lib/`, `ext/`, `test/`.
5. **SemVer**: anything [Versioning](../../../docs/puma_support.md#versioning) calls a breaking change, plus new config or DSL, changed defaults, and raised Ruby or dependency floors. A patch release with any of these needs the maintainer's explicit override.

## Perf

Dispatch `perf.yml` (`base=<previous tag>`) and `benchmark.yml` (`base_ref=<previous tag>`, `head_ref=release-vX.Y.Z`) on the release branch. Save the benchmark report and run `perf-gate` on it. A blocker stops the release. A `RELEASE NOTES` line goes in `History.md` with the workload and delta.

## CI

Before pushing, run `test/local-ci --all --base origin/X-Y-stable` from the release worktree, using `main`'s copy of the script. For a release with unpublished advisory fixes, this is the only test matrix until disclosure.

Classify every failed job. A failure that also happens on the base, or passes on rerun, is a flake and doesn't gate the release. A failure in a test the release added or changed, or one that only happens on the release, goes to the maintainer with the job link and the failing test.

## Publish

To push the gems, ask the maintainer where their RubyGems API key is stored, then hand them one command that sets `GEM_HOST_API_KEY` from that source for this run only. Never read the key yourself.

After publishing, read the release back: two assets, the notes, and latest only on the highest version.

## Security releases

The maintainer can publish an advisory only after its fix is on `main`.

1. After the gems are pushed, push each fix commit to `puma/puma` as branch `ghsa-<id>`. Open one PR per fix into `main`, starting "This PR puts the fix for [GHSA-…](link) on `main`" and naming the releases that have it.
2. Squash-merge each with its fix commit's message, so `Reported-by:` trailers survive.
3. Merge the patch-release History PR after the fixes.
4. Tell the maintainer the advisories are ready to publish.

## Gotchas

- `main` takes PRs only. Stable branches take direct fast-forward pushes.
- Use `git diff --no-ext-diff` when diff output goes to a file or into `git apply`.
