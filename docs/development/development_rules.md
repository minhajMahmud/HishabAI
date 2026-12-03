# Global Development Rules

Apply to every phase and every panel. Read with the architecture docs before any change.

1. **Minimal dependencies.** Prefer the Flutter/Dart SDK and Python stdlib. Add a package only when the SDK can't do the job in a few lines. Record each new package in an ADR (why it's needed, the SDK alternative considered).
2. **Reuse first.** Use existing packages, services, widgets and config before writing new ones.
3. **Shared files are touched rarely.** Change `core/`, `shared/`, `pubspec.yaml`, `app.dart` or routing only when the task needs it. Keep those diffs small and additive (append, don't reorder).
4. **Role/feature isolation.** Feature code stays inside `lib/features/<feature>/`. Never edit another feature's files to finish your own.
5. **Git-friendly.**
   - Never overwrite or revert uncommitted changes that are not yours. Check `git status` first.
   - No global reformatting, mass renames or import reshuffles.
   - No dependency upgrades unless the task requires one.
   - One logical change per commit.
6. **No architectural rewrites.** Follow `docs/architecture/`. Changes need an ADR first.
7. **Small, testable, mergeable.** Every change is safe to merge alongside parallel work and has a test when it adds logic.
