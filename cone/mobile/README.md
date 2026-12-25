# Cone for iPhone

Use the `cone-mobile` branch of [ConeDigital/cone-buzz-mobile](https://github.com/ConeDigital/cone-buzz-mobile).
It starts at [mobile-v1.15.0-rc.37](https://github.com/block/buzz-mobile/tree/db0dc30d1a0bc0c0daa5fa651df05d4bd1e0a386)
in the standalone Flutter repository. The tag is the last candidate for the
1.15.0 version listed by Apple when this port began. A tag alone does not
prove the provenance of a particular App Store binary.

The upstream project lives at the repository root. Cone changes only
`cone/mobile/` and `.github/workflows/cone-mobile.yml`. The build applies
the branding to a clean working copy, checks the product and restores the
sources. Upstream's regular recipes still build Buzz.

## Check the port

Use a dedicated clean checkout on macOS with Git, Perl and Node 24.17.0.
Use [upstream's setup](../../README.md) for Flutter 3.47.9 and Xcode 27.2.
Fetch the upstream tag even if your checkout has only the Cone branch.

```bash
git fetch --no-tags https://github.com/block/buzz-mobile.git \
  refs/tags/mobile-v1.15.0-rc.37:refs/tags/mobile-v1.15.0-rc.37
cone/mobile/shallow-check.sh
cone/mobile/build-env.sh
cone/mobile/rebrand.sh check
bash cone/mobile/apply-test.sh
bin/just -f cone/mobile/cone-mobile.just cone-mobile-build-sim
```

The two Cone PR jobs check the tag and changed paths, exercise the overlay
in temporary repositories, and build an unsigned simulator app. They run
alongside the upstream checks. No CI job here installs a device build,
signs for distribution, uploads to TestFlight or contacts a live community.

## What changes during the build

- `AppOverrides.xcconfig` sets the display name to Cone and the app ID to
  `digital.cone.mobile`. The built app must contain the NotificationService,
  ShareExtension and Widgets identifiers under that prefix. The Swift module
  and executable stay named Buzz. Existing `buzz://` links still work.
- `build.env` supplies the fallback relay. The recipes clear inherited
  `BUZZ_*`, Dart defines and external Xcode settings. No Builderlab
  configuration, push gateway or relay unread flag is supplied.
- The word rule checks the counts in `rebrand/strings.tsv`. Keep rules
  protect the huddle protocol, user agent, product references and the
  upstream terms attribution. Other reviewed exceptions include the
  Buzzies avatar pack. The image manifests pin the files to replace or
  keep. Review each new image visually before updating the manifests.
- The check refuses existing overrides and edits to input files. Keep this
  checkout idle during a build. If interrupted after applying, inspect
  `git status` and use `cone/mobile/rebrand.sh restore`. If files changed
  after applying, preserve those changes before resolving the interruption.
  Never commit transformed sources or generated overrides.

## Device and distribution

Only a maintainer with an authorized development team, provisioning and an
explicit target device should run the separate `cone-mobile-dev` recipe.
It uses automatic development signing and installs on the selected iPhone.
A simulator build cannot verify signing, real pairing, an invite journey,
or device access to app groups and the keychain. Check those separately.
There is no distribution workflow in this overlay. Android branding is
outside this port.

## Updating the upstream version

Review the release line and pin the new tag and commit in both the
workflow and `UPSTREAM` where applicable. Audit the incoming file list,
extension identifiers, entitlements, toolchain and environment settings.
Run `cone/mobile/rebrand.sh hits` to review each replacement before updating
counts. Validate in a fresh checkout and inspect the resulting app before
requesting a human merge. Keep workflow changes, credentials, signing,
tags, releases and repository settings with maintainers.
