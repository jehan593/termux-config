# Termux configuration reviews

**Check Git history before every change.** Read the relevant commit messages
and diffs for the affected files or behavior. Check tests and standing
preferences to understand what earlier fixes protected and why previous
approaches were dropped. Reverse a decision or retry a discarded approach
only if the owner asks or new evidence warrants it. Explain what changed
and verify that earlier failures stay fixed.

Keep changes proportional to the task. Reuse existing configuration and
shared helpers first. Never duplicate workflows or add speculative fallbacks,
abstractions or recovery paths. Preserve safeguards for user data, later
edits and failed installs. Review the diff and remove unnecessary code.
Leave working code alone when the only benefit is fewer lines.

## Review and verification

Compare shared behavior with both twin projects in broad reviews. For focused
tasks, read the relevant scripts, tests and recent commits in the affected twin.

- [arch-config](https://github.com/jehan593/arch-config) covers Bash startup,
  package helpers, update reporting, WPM, links, setup and reset.
- [windows-config](https://github.com/jehan593/windows-config) covers update
  reporting, Neovim, font installation, tunnel backups and preserving local edits.

Prioritize everyday use on the phone. Flag fixes worth porting in either direction.
Keep Android-specific choices such as Termux runit services, a live IP display,
and the shared-storage symlink. Explain the benefit and reversal of changes.

Run Bash syntax checks and the scripts under `tests/`. Use a temporary home and
prefix for destructive cases. Distinguish simulated failures from live checks.
On an authorized device, check the installed versions and actual effects.
Verify SSH with a new connection before closing the existing session.

## Current implementation only

Never add or retain backward-compatibility code for superseded implementations.
Remove obsolete paths, formats, templates, aliases and migration logic when you
encounter them, along with tests and documentation that exist only to support
them. Keep setup, updates and reset focused on the current implementation.

Handle any authorized one-time migration directly on the affected device,
outside the repository. Preserve user files, local edits and normal backup
and recovery safeguards.
