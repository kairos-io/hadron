# Repository rulesets

GitHub keeps rulesets in the repository settings, not in git. The files in this
directory hold the expected state of the rulesets an administrator keeps in
place, so that a change in the settings can be compared with git and a lost
ruleset can be imported again (Settings, Rules, Rulesets, New ruleset, Import a
ruleset).

- `release-tags-immutable.json` stops anyone, administrators included, from
  moving or deleting a tag that matches `v*`. A tag starts a release, so a
  moved tag would build a release from a revision nobody released. The bypass
  list is empty on purpose. Creating a new `v*` tag is not restricted: the
  `Release` workflow creates its tags with `gh release create --target` and the
  workflow token, and GitHub does not accept the GitHub Actions app as a bypass
  actor. A mistaken release is never fixed by deleting its tag: reject it and
  cut the next version.

The same file is used in `kairos-io/kairos`. When a ruleset changes in the
settings, change its file in the same pull request.
