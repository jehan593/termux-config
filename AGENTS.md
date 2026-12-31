# Termux configuration reviews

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
