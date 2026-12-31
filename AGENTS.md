# Bloodclack

A Mac app that makes mechanical keyboard sounds, written in Blood. Public, MIT, not for sale. Read `docs/plan.md` for scope and order, and `docs/research.md` for rivals and open questions.

Check command: `blood check && blood lint && blood test`. Build the app with `scripts/app.sh`, which also installs it in `/Applications`, the DMG for a release with `scripts/dmg.sh`, and the blind test page with `scripts/blind-test.sh`. After a change to the window, draw every state with `scripts/shots.sh` and look at the images in `build/shots/`; it opens no window. `scripts/icon.sh` turns the drawn key into the app icon.

## Invariants

- Sound quality comes first. The owner judges a new sound in a blind test before it ships.
- The sound engine (`engine/`) makes no macOS, file or network calls. Native code lives only in `bridge/`.
- Never store, log or send which keys were pressed. Never add network access.
- Every recording in the repo has a named source and a licence that allows reuse. No sounds taken from other apps.
- Publish only measured numbers, with the machine and the method.

## Blood

- The language is newer than most models know. Read Blood's own skill (`skills/blood/SKILL.md` in `anomalyco/blood`) before writing code.
- Pin the compiler version. Update it in a separate commit.

Commits are Conventional Commits.
