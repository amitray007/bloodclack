# Bloodthock

A Mac app that makes mechanical keyboard sounds, written in Blood. Public, MIT, not for sale. Read `docs/plan.md` for scope and order, and `docs/research.md` for rivals and open questions.

There is no code yet. When the Blood project exists, the check command is `blood check && blood lint && blood test`. Confirm it runs, then delete this sentence and the one before it.

## Invariants

- Sound quality comes first. Do not start the app window before the owner has judged the blind test.
- The sound engine makes no macOS, file or network calls.
- Never store, log or send which keys were pressed. Never add network access.
- Every recording in the repo has a named source and a licence that allows reuse. No sounds taken from other apps.
- Publish only measured numbers, with the machine and the method.

## Blood

- The language is newer than most models know. Read Blood's own skill (`skills/blood/SKILL.md` in `anomalyco/blood`) before writing code.
- Pin the compiler version. Update it in a separate commit.

Commits are Conventional Commits.
