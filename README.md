Dotfiles
========

Bootstrap a macOS machine with Strap, apply a minimal set of up‑to‑date macOS defaults, and restore configs using GNU Stow. Configs live at the repo root; `.stow-local-ignore` prevents non-config files from being symlinked. `.stowrc` configures Stow behavior.

Quick Start
-----------

- One‑liner (recommended):
  - `STRAP_GIT_NAME="Your Name" STRAP_GIT_EMAIL="you@example.com" STRAP_GITHUB_USER="your-github" /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/your-github/dotfiles/HEAD/setup.sh)"`

- Local run (after cloning):
  - `export STRAP_GIT_NAME="Your Name"`
  - `export STRAP_GIT_EMAIL="you@example.com"`
  - `export STRAP_GITHUB_USER="your-github"`
  - `./setup.sh`

What Happens
------------

- Download ZIP: Builds `https://github.com/${STRAP_GITHUB_USER}/dotfiles/archive/refs/heads/main.zip` and syncs into `~/.dotfiles` (aborts if it already exists).
- Run Strap: Executes local `strap.sh` with your env (`STRAP_GIT_NAME`, `STRAP_GIT_EMAIL`, `STRAP_GITHUB_USER`, optional `STRAP_GITHUB_TOKEN`).
- Post‑strap: Runs `scripts/strap-after-setup.sh` which:
  - Executes `~/.dotfiles/.macos` (modern minimal defaults for Sonoma/Sequoia).
  - Runs `stow .` (uses `.stowrc` and `.stow-local-ignore`).
  - Prompts to insert a YubiKey, fixes perms on `~/.gnupg`/`~/.ssh`, exports agent ECDSA/RSA public keys.
  - Ensures `~/.dotfiles` is a git repo.
  - Restores the ICM memory database from the `icm-backup` branch, then installs the launch agent that keeps it backed up (see ICM Memory Backups).

Environment
-----------

- Required: `STRAP_GIT_NAME`, `STRAP_GIT_EMAIL`, `STRAP_GITHUB_USER`.
- Optional: `STRAP_GITHUB_TOKEN` (for private taps/repos during Homebrew operations).
- Overrides: create `~/.dotfiles/.strap.env` to override/env‑inject before running Strap.

Scripts
-------

- `.macos`: Minimal, safe defaults (Finder, Dock, keyboard, trackpad, screenshots, no deprecated keys).
- `scripts/strap-after-setup.sh`: Runs `.macos`, stows configs, git ssh keys setup, ICM restore, backup and weekly report agents.
- `scripts/claude-data-backup.sh`: The daily backup job. Runs each backup below in turn; one that fails does not stop the next. `--no-push` is passed on to each.
- `scripts/icm-db-backup.sh`: Snapshots the ICM memory database to the `icm-backup` branch. `--no-push` commits locally only.
- `scripts/claude-sessions-backup.sh`: Mirrors the Claude Code transcripts and file-history to the `claude-sessions` branch, encrypted.
- `scripts/claude-sessions-restore.sh`: Restores another machine's sessions. `--list` shows the machines, `--from <machine>` picks one, `--map OLD=NEW` maps its paths onto this machine's.
- `scripts/icm-db-restore.sh`: Restores that snapshot. `--list` shows available ones, `--commit <sha>` picks an older one, `--force` replaces an existing database.
- `scripts/gcloud-shim/gcloud`: Shadows the SDK `gcloud` on `PATH`. When a non-interactive call (agents, `gke-gcloud-auth-plugin`, terraform) fails on an expired Google Cloud session, it opens the browser login once, waits for the approval, and re-runs the command. `GCLOUD_SHIM_DISABLE=1` bypasses it.
- `scripts/gcloud-shim/terraform`: Shadows `terraform` on `PATH`. When a command fails on an expired Google Cloud session (`invalid_rapt`), `init`, `plan`, `validate`, `show`, `output`, `providers`, `graph` and `version` get one browser login through the gcloud shim and run again. Other subcommands, and calls inside the Claude Code sandbox, end with a message to run `gcloud auth login --update-adc`. `TERRAFORM_SHIM_DISABLE=1` bypasses it.

Structure
---------

- `setup.sh`: Orchestrates download → Strap → post‑strap.
- `strap.sh`: Vendored Strap script to configure macOS, install Homebrew, apply updates, install from `Brewfile`, and run post‑install hooks.
- `.macos`: Modern minimal defaults (Sonoma/Sequoia).
- `scripts/`: Post‑strap hook and tools (`strap-after-setup.sh`).
- `.stow-local-ignore`: Excludes non-configs (scripts, reports, setup, strap, README, etc.).
- `.stowrc`: Stow configuration.

ICM Memory Backups
------------------

The ICM memory database (`~/.config/icm/memories.db`) is deliberately **not** tracked on `main` — it is gitignored. It is snapshotted to a separate `icm-backup` branch instead, because each snapshot is encrypted and therefore never delta-compresses, so committing it to `main` would grow the repo by a full copy every time.

How a snapshot is made:

- `sqlite3 VACUUM INTO` takes a consistent copy including WAL content, without locking or mutating the live database.
- The copy must pass `PRAGMA integrity_check`, so a corrupt database is never backed up over a good snapshot.
- It is dumped to SQL, compressed with `gzip -9n` (`-n` keeps output byte-identical for identical input, so an unchanged database is detected and skipped), then encrypted with `gpg` to the YubiKey's key **before** git sees it. The blob is ciphertext independent of branch or `.gitattributes`; the script refuses to push anything that is not.
- The commit is built with plumbing against a scratch index, so the working tree, the checked-out branch and `main`'s index are never touched.
- Only the newest 20 snapshots are kept. Pruning rewrites the branch, so the push is a `--force-with-lease` — on `icm-backup` only, never `main`.

Schedule: `scripts/claude-data-backup.sh`, run by `~/Library/LaunchAgents/eu.ricardoferreira.claude-data-backup.plist` daily at 13:00. It uses `StartCalendarInterval` rather than `StartInterval` so a slot missed while the laptop is asleep or off fires once on wake, instead of the countdown restarting on every load and starving across reboots. Log: `~/Library/Logs/icm-db-backup.log`.

A backup runs without the YubiKey: encrypting needs only the public key, the ciphertext check reads packets without decrypting, and the push goes over HTTPS with the `gh` credential helper. Restoring needs the YubiKey, because the encryption subkey is a card stub.

Weekly report: `~/Library/LaunchAgents/dev.icm.maintenance.plist` runs `.config/icm/maintenance.sh` on Mondays at 09:00. It appends `icm health`, a prune dry-run and the topics due for consolidation to `~/Library/Logs/icm-maintenance.log`, and never changes the database.

Restore on a fresh machine happens automatically during post-strap. To do it by hand: `scripts/icm-db-restore.sh --list`, then `scripts/icm-db-restore.sh [--commit <sha>]`.

Claude Code Session Backups
---------------------------

The same daily job mirrors `~/.claude/projects` and `~/.claude/file-history` to the `claude-sessions` branch. Each machine owns one folder there and replaces it whole on every run.

- Every file is gzipped and encrypted with the machine's data key before git sees it, and its name on the branch is a hash of its path. The index that maps names back to paths is encrypted the same way. The script refuses to commit anything that is not ciphertext.
- The data key stays in `.git/claude-sessions.key` and is never pushed; the branch holds it encrypted to the YubiKey's key. A backup needs no YubiKey; a restore needs it once, to decrypt that key.
- Only files that changed since the last run are encrypted again. Only the newest 3 commits are kept. Log: `~/Library/Logs/claude-sessions-backup.log`.

Restore on another machine: `scripts/claude-sessions-restore.sh --list`, then `scripts/claude-sessions-restore.sh --from <machine> --map <their path>=<this path>`. The map renames the project folders that `claude --resume` looks up and rewrites the paths inside the transcripts.

Notes
-----

- `~/.dotfiles` must not exist; `setup.sh` exits early if it does.
- GNU Stow is included in the `Brewfile` and will be installed by Strap.
- Place your actual dotfiles/dirs at the repo root. Stow will symlink them into `$HOME`.
