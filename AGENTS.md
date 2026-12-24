# Agent instructions

## Releases

RaidSummon Forever is released by pushing a `v*` tag. The release workflow
(`.github/workflows/release.yml`) runs the Lua tests, builds the addon zip,
attaches it to a GitHub release, and uploads it to CurseForge project 1896741
(set by `## X-Curse-Project-ID` in the TOC, with the `CF_API_KEY` repository
secret as the upload token).

Each merged change that players notice must:

1. Bump `## Version` in `RaidSummonForever/RaidSummonForever.toc`. Use the next
   version: a fix is a patch, a new feature or behaviour is a minor.
2. Add a dated entry for that version at the top of `CHANGES.md`, in the same
   style as the entries below it. The packager reads this file as the changelog.
3. After the change is merged to `master`, push a tag named `v` plus the new
   version (for example `v1.3.0`) pointing at that merge commit. Never tag before
   the merge, and never tag a version whose TOC version or `CHANGES.md` entry is
   missing or different.

Changes players do not notice (tests, CI, documentation, packaging config) get no
version bump and no tag.
