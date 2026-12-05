## What and why

<!-- What does this change, and what problem does it solve? Link the issue if there is one. -->

## How it was tested

- [ ] `scripts/ci.sh` passes locally
- [ ] Checked in the Simulator (light and dark)
- [ ] Checked on a real iPhone (required for anything touching capture, intents or notifications)

<!-- Say what you actually looked at. Add screenshots for UI changes. -->

## Checklist

- [ ] Money is `Decimal`, never `Double`
- [ ] No network calls, analytics or third-party dependencies added
- [ ] New logic has unit tests
- [ ] `CHANGELOG.md` updated under "Unreleased" (user-visible changes only)
- [ ] `DEVICE_TESTS.md` updated if there is something new to verify on a device
- [ ] Data model changed? A migration plan is described above
