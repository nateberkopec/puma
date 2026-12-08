# How to Release Puma

Scripts live in `.agents/skills/releasing-puma/scripts/` on `main`. Run them from a `main` checkout, even for a stable release; they need git, Ruby and Docker, and each prints its usage with `--help`. Release several series newest first (8.x before 7.x).

## Prepare

1. **Plan.** Choose the base: `main` for a major or minor release, `<major>-<minor>-stable` for a patch release. Check that CI on its tip passes. Choose the version by [SemVer 2.0](https://semver.org/) and [Versioning](../docs/puma_support.md#versioning). A fix that isn't on `main` yet goes to `main` first. A prerelease is `X.Y.Z.preN` from `main` and follows the same steps.
1. **Backport (patch releases).** On `release-vX.Y.Z` from the stable branch, `git cherry-pick -x` each commit, oldest first. Resolve conflicts so behavior matches `main`, and port each commit's tests. Skip a commit only when the code it fixes doesn't exist on the branch.
1. **Release commit.** On `release-vX.Y.Z`, one commit titled `Release vX.Y.Z` that sets the version in `lib/puma/const.rb` and adds a section at the top of `History.md`. `release-prs <previous tag>` prints the PRs the section must cite and their link definitions. `release-check X.Y.Z <base>` checks the rest of the format, and says what else a minor or major release needs.
   - Write one line per change, newest first, for users: what changed in behavior, not how. Copy the layout of the previous release of the same kind.
   - `* Security` is only for fixes with a published advisory. Hardening goes in `* Security (Hardening)`.
   - Minor and major releases set a new codename; see [the Namer](#the-namer).
1. **PR.** Open a PR from `release-vX.Y.Z` into the base. **STOP** until at least one human has reviewed it and CI, including `Release Checks`, has finished.

## Publish

1. Merge the PR.
1. Sign the merge commit's tag, check it and push it: `git tag -s vX.Y.Z -m "Release vX.Y.Z" <merge commit>`, `git tag -v vX.Y.Z`, `git push origin vX.Y.Z`.
1. `build-gems vX.Y.Z`. The `build-gems` workflow runs on the tag push; its job summary's `SHA256SUMS` must equal yours.
1. `GEM_HOST_API_KEY=<key> push-gems vX.Y.Z tmp/release/build-<sha>/pkg/*.gem`. It asks for one OTP.
1. Run the `release` workflow with input `tag: vX.Y.Z`, once now for a draft GitHub release and once after `push-gems` to publish it.
1. Verify that `https://rubygems.org/api/v1/versions/puma.json` lists both platforms with your SHA256s, and that the GitHub release assets match them.
1. **Patch releases:** open a PR to `main` that adds the new History section and its link definitions, in version order (8.x sections above 7.x). If `VERSION` on `main` is in the released series, the PR also sets it to the new version.

## The "Namer"

We usually let the leader of `git shortlog -s -n --no-merges <LAST_VERSION>..HEAD` name the release. Tag this person on the release PR and ask them to propose a codename.
