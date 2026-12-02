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

- `org-main.json` is a copy of the `main` ruleset that the `kairos-io`
  organization applies to every repository. Only organization administrators
  can open it in the settings, so the copy is here for everyone else. It
  requires one approval, a review from the code owners (the maintainers, see
  `.github/CODEOWNERS`), and a new approval after every push to the pull
  request.
- `main.json` is the ruleset of this repository for the default branch. It
  repeats the pull request rule of the organization ruleset and adds the
  required checks and the merge queue. Where two rulesets disagree, the
  stricter rule applies, so a copy that is weaker than the organization one has
  no effect.

`make test-rulesets` fails when a pull request rule in these files drops one of
those three requirements.

The tag file is also used in `kairos-io/kairos`. When a ruleset changes in the
settings, change its file in the same pull request.
