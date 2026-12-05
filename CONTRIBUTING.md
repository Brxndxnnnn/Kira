# Working on Kira

How changes get from an idea to the App Store. The short version: branch from `main`, open a pull request, let CI pass, squash-merge; tag `main` to release.

## Branches

| Branch | Purpose | Lifetime |
|---|---|---|
| `main` | Always builds, always passes tests, always releasable. Changed only by pull request. | Permanent |
| `feature/<topic>` | New behaviour, e.g. `feature/ios27-setup-guide` | Until merged |
| `fix/<topic>` | Bug fixes | Until merged |
| `chore/<topic>` | Tooling, CI, docs, refactors with no behaviour change | Until merged |
| `hotfix/<version>` | Urgent fix to a released version (see [Hotfixes](#hotfixes)) | Until released |

Keep branches short-lived: one topic each, merged within days. Rebase on `main` rather than merging `main` into the branch.

## Making a change

1. `git switch main && git pull && git switch -c feature/<topic>`
2. Make the change, with unit tests for new logic.
3. Run `scripts/ci.sh`. It runs the unit tests and a Release build with warnings treated as errors, exactly as CI does.
4. Add a line to `CHANGELOG.md` under **Unreleased** if a user would notice the change.
5. Update `DEVICE_TESTS.md` if there is something that can only be verified on a real iPhone.
6. Push and open a pull request to `main`. Fill in the template honestly: say what you actually tested.
7. When **Build and test** is green, **squash and merge**. The branch is deleted automatically.

### Commits

Write the subject as a short imperative sentence ("Add notification trigger source", not "added stuff"). On squash-merge the pull request title becomes the commit on `main`, so give the pull request a title that reads well in `git log`.

### What CI checks

`.github/workflows/ci.yml` runs on every pull request and on every push to `main`:

- unit tests on the newest iPhone simulator, with warnings as errors;
- a Release-configuration build, with warnings as errors.

It runs on the `xcode-27` runner with Xcode 27.2 selected. When you move to a newer Xcode locally, change `XCODE_APP` in both workflows in the same pull request.

CI cannot test the Wallet automation, notifications or anything else that needs a device. Those stay manual: see `DEVICE_TESTS.md`.

### Setup guide screenshots

The setup guide shows real screenshots of the Shortcuts app, kept in `Kira/Assets.xcassets/Setup`. Refresh them when a new iOS version changes the Shortcuts screens, or when Kira's app icon changes (it appears in several of them):

1. On an iPhone Simulator in light appearance, set the clean status bar and walk through the guide's steps in Shortcuts, saving a screenshot of each screen. `scripts/prepare-setup-screenshots.sh` lists the commands and the file names it expects.
2. Run `scripts/prepare-setup-screenshots.sh <folder>`. It resizes the screenshots and writes them into the asset catalog.
3. Open the guide in the Simulator and check every highlight still sits on the right control. If a screen's layout changed, adjust that screenshot's `crop` and `highlight` in `SetupStep.swift`.

## Versions

- **Version** (`MARKETING_VERSION`, e.g. `1.2.0`) follows semantic versioning: patch for fixes, minor for new features, major for a redesign or a data change users will notice. It lives in the Xcode project and is changed by pull request.
- **Build number** (`CURRENT_PROJECT_VERSION`) is set by the release workflow to its run number, so every upload is unique and increasing. The value in the project (`1`) is only used for local builds.
- **Tags** are `v` plus the version: `v1.2.0`.

## Releasing

1. Open a pull request (`chore/release-1.2.0`) that:
   - sets `MARKETING_VERSION` to the new version (all four places in `project.pbxproj`, or in Xcode's target settings);
   - renames **Unreleased** in `CHANGELOG.md` to `## [1.2.0] - YYYY-MM-DD` and adds a fresh empty **Unreleased** above it.
2. Merge it. Work through `DEVICE_TESTS.md` on a real iPhone with a build of that commit.
3. Tag the merge commit and push the tag:
   ```
   git switch main && git pull
   git tag -a v1.2.0 -m "Kira 1.2.0"
   git push origin v1.2.0
   ```
4. The **Release** workflow then:
   - checks the tag is on `main` (or a `hotfix/*` branch), matches `MARKETING_VERSION`, and has a changelog section (`scripts/check-release.sh`);
   - runs the tests again;
   - waits for approval on the `app-store` environment, if you enabled that;
   - archives, signs and uploads the build to App Store Connect;
   - publishes a GitHub release with the changelog section as its notes, and keeps the debug symbols as a workflow artifact for 90 days.
5. In App Store Connect: wait for the build to finish processing, test it through TestFlight, then submit it for review. Submission for review is deliberately a manual step.

If the workflow fails after the tag is pushed, fix the cause on `main` and release the next patch version. Don't move or reuse a tag.

## Hotfixes

When a released version needs an urgent fix and `main` already contains work that isn't ready:

1. Branch from the released tag and push it: `git switch -c hotfix/1.2.1 v1.2.0 && git push -u origin hotfix/1.2.1`
2. Make the fix on a branch off that one and open a pull request **into `hotfix/1.2.1`**, so CI runs. The same pull request bumps `MARKETING_VERSION` to `1.2.1` and adds the changelog section.
3. Merge, then tag the hotfix branch: `git tag -a v1.2.1 -m "Kira 1.2.1" && git push origin v1.2.1`. The release workflow accepts tags on `main` and on `hotfix/*` branches.
4. Bring the fix back: open a pull request from `hotfix/1.2.1` into `main` (resolve the version and changelog so `main` keeps its own). Delete the hotfix branch once that is merged.

If `main` contains nothing unreleased, skip all this and release a patch from `main` the normal way.

## One-time setup

These are settings on GitHub and in Apple's developer portals. They are not stored in the repository.

### Repository settings

**Settings → General → Pull Requests**
- Allow squash merging only (turn off merge commits and rebase merging).
- Default commit message: pull request title.
- Automatically delete head branches.

**Settings → Rules → Rulesets → New branch ruleset** targeting `main` and `hotfix/*`
- Restrict deletions (for `main`; hotfix branches are deleted after they are merged back, so use a second ruleset without this rule for `hotfix/*` if GitHub won't let you delete them).
- Block force pushes.
- Require linear history.
- Require a pull request before merging. Required approvals: 0 while there is one maintainer (you can't approve your own pull request); raise it when someone else joins.
- Require status checks to pass: add **Build and test**. Require branches to be up to date.

**Settings → Rules → Rulesets → New tag ruleset** targeting `v*`
- Restrict deletions and block force pushes, so a released tag can never be moved.

**Settings → Environments → New environment** named `app-store`
- Deployment branches and tags: selected tags only, `v*`.
- Optional but recommended: add yourself as a required reviewer. Every upload then waits for a click.

### Release credentials

On the `app-store` environment:

| Kind | Name | Value |
|---|---|---|
| Variable | `DEVELOPMENT_TEAM` | Your 10-character Apple Developer Team ID |
| Secret | `APP_STORE_CONNECT_KEY_ID` | Key ID of an App Store Connect API key |
| Secret | `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID shown above the key list |
| Secret | `APP_STORE_CONNECT_KEY_P8` | The full contents of the downloaded `.p8` file |

Create the API key in App Store Connect → Users and Access → Integrations → App Store Connect API, with the **Admin** role (needed for automatic signing to create the distribution certificate and profile). The `.p8` file can be downloaded once: store it in a password manager, never in the repository.

### Before the first upload can succeed

- The bundle identifiers and App Group must be registered to your paid team. The project currently uses the placeholders `app.kira.Kira` (plus `.Widgets` and `.NotificationContent` for the two extensions) and `group.app.kira.Kira`; choose final ones first, because they can't be changed after release.
- An app record with that bundle identifier must exist in App Store Connect.
- The app needs an icon. `Assets.xcassets/AppIcon` is empty, and App Store Connect rejects builds without one.
- The app needs a privacy manifest (`PrivacyInfo.xcprivacy`) declaring its use of `UserDefaults`.
