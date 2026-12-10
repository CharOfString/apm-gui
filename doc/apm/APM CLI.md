# APM CLI Reference & Return Code Specification (Bridge Integration)

Baseline: APM 2.1.0~beta2 Entrypoint: `/usr/bin/apm` (symlink to `/usr/libexec/apm/apm-main`)

## 1. Global Exit Codes Overview

APM package management and query subcommands do not split failure reasons into fine-grained exit codes. Except for signal interruptions and container exit code passthrough, failures return `1`. Bridge callers should inspect `stderr` log lines to identify the specific failure reason.

| **Return Code** | **Applicable Commands** | **Meaning** |
| --- | --- | --- |
| `0` | All subcommands | Success. Note: `upgrade` with nothing to upgrade, `autoremove` with no orphan packages, `clean` with an empty cache, and `list`/`search` with no matches also return `0`. |
| `1` | All subcommands | General failure: invalid arguments or unknown options, unknown subcommand, missing root privileges, write-lock timeout, network/index fetch failure, GPG signature or SHA256/Size verification failure, dependency resolution failure, blocked outside paths, insufficient disk space, installation transaction rollback/failure, aborted `[Y/n]` prompt or stdin EOF, package not found (`show`/`remove`), or overlayfs mount failure (`run`). |
| `130` | `install`, `reinstall`, `upgrade`, `download`, `run`, `sandbox-run`, `bwrap-run` | Interrupted by `SIGINT` (Ctrl+C) and exited after cleanup. |
| `143` | Progress bar active phase and `run`-family commands | Terminated by `SIGTERM` or `SIGHUP` (during phases with cleanup traps) after restoring cursor or cleaning up overlay mounts. |
| `0 ~ 255` (passthrough) | `run`, `launch`, `sandbox-run`, `bwrap-run` | After entering the container or invoking the launcher, returns the exact exit code of the in-container command or `amber-pm-app-launcher` (e.g., `126` not executable, `127` command not found). |

---

## 2. Package Management Write Operations (Root Required + Exclusive Lock)

All commands below require root privileges (unless `APM_ROOT` test redirection is set) and acquire an exclusive `flock` write lock on `$APM_STATE_DIR/.lock`. By default, acquiring the lock blocks indefinitely; when `APM_LOCK_TIMEOUT=<seconds>` is set, lock timeout exits immediately with `1`.

### 2.1 `apm update`

- Usage: `apm update`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No
- Notes: Force-refreshes `aptss.list`, `apt-fast.conf`, `InRelease` (GPG-verified), and `Packages` (SHA256-verified). Accepts no options.
- Return Codes:
    - `0`: Index refreshed and verified (if fetching `aptss.list`/`apt-fast.conf` fails but existing config succeeds in updating the index, it logs a warning to `stderr` and still returns `0`).
    - `1`: Non-root, write-lock timeout, repository URL undetermined, `InRelease`/`Release.gpg` signature verification failed (without `APM_INSECURE=1`), `Packages` download or SHA256 verification failed, or index decompression/write failed.

### 2.2 `apm install` / `apm reinstall`

- Usage:
    - `apm install [-y|--yes] [--auto] [--reinstall] [--force-outside-paths|--force] [--] <target>...`
    - `apm reinstall [same options as install] <target>...`
- Privileges & Lock: Root required, acquires write lock
- Interactive: Without `-y`/`--yes`, when changes or local `.deb` files are present, prints the plan to `stderr` and reads `[Y/n]` from `stdin`.
- Notes: `<target>` accepts `pkg`, `pkg=version`, globs (`* ? []`), or local `.deb` file paths. `reinstall` is equivalent to `install --reinstall`. Recovers any interrupted prior transactions first, and implicitly refreshes an expired index unless `APM_NO_AUTO_UPDATE=1` is set (auto-refresh failure only warns and falls back to the existing index).
- Return Codes:
    - `0`: All targets installed/upgraded/reinstalled successfully (or already up-to-date).
    - `1`: Missing target, unknown option, non-root, write-lock timeout, glob matched nothing, requested `pkg=ver` unavailable, unknown package, dependency resolution failed, confirmation declined or `stdin` EOF (always happens in non-TTY bridges without `-y`), local `.deb` parse failure, outside paths blocked (without `--force-outside-paths`), insufficient disk space, prefetch download failure (no packages modified), or any per-package transaction failure (rolled back cleanly; remaining targets still attempted, final exit `1`).
    - `130`: Interrupted by `SIGINT` during prefetch or install loop.

### 2.3 `apm remove` / `apm purge`

- Usage: `apm remove [-y|--yes] [--force] [--] <pkg|glob>...` (`purge` is an identical alias)
- Privileges & Lock: Root required, acquires write lock
- Interactive: Without `-y`/`--yes` and `--force`, prints the removal closure order and prompts `[Y/n]`.
- Notes: Computes the reverse-dependency closure and removes dependents before dependencies, deleting `/var/lib/apm/<pkg>`, database entries, and `~/.apm/<pkg>` across user home directories.
- Return Codes:
    - `0`: All specified packages (including leftover directories) removed.
    - `1`: Missing package, unknown option, non-root, write-lock timeout, glob matched nothing, non-glob package neither installed nor present on disk, confirmation declined or `stdin` EOF, or removal failed for any package.

### 2.4 `apm autoremove` / `apm autopurge`

- Usage: `apm autoremove [-y|--yes] [--bases] [--force] [<pkg|glob>...]` (`autopurge` is an alias)
- Privileges & Lock: Root required, acquires write lock
- Interactive: Non-interactive without `--bases`; with `--bases`, if unused manually-installed base environments exist and `-y` is omitted, prompts `[Y/n]`.
- Notes: Optionally removes explicit targets first, then iteratively removes unreferenced `Auto=1` packages. Only removes unreferenced manually-installed base packages (`Auto=0`) when `--bases` is passed.
- Return Codes:
    - `0`: Cleanup completed (including when nothing needs removal).
    - `1`: Unknown option, non-root, write-lock timeout, glob matched nothing, confirmation declined or `stdin` EOF under `--bases`, or removal failure.

### 2.5 `apm upgrade` / `apm full-upgrade` / `apm dist-upgrade`

- Usage: `apm upgrade [-y|--yes] [<pkg|glob>...]`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No (`-y`/`--yes` is accepted for compatibility only; no prompt is shown). Any argument other than `-y`/`--yes` is treated as a package name or glob pattern.
- Notes: Upgrades all upgradable packages with `Held != 1` when no target is given, or matches only among installed packages when targets are specified.
- Return Codes:
    - `0`: All upgrades succeeded, or no packages need upgrading.
    - `1`: Non-root, write-lock timeout, glob matched nothing, dependency resolution failed, prefetch download failure (no packages modified), or failure upgrading any package.
    - `130`: Interrupted by `SIGINT` during download or upgrade loop.

### 2.6 `apm hold` / `apm unhold`

- Usage:
    - `apm hold <pkg|glob>...`
    - `apm unhold <pkg|glob>...`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No (does not parse `-y` or other flags).
- Return Codes:
    - `0`: `Held` flag updated (`1` or `0`) for all matching packages.
    - `1`: Non-root, write-lock timeout, glob matched nothing, or at least one target package is not installed.

### 2.7 `apm clean`

- Usage: `apm clean`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No
- Notes: Runs `apm_txn_recover` to clean up interrupted transactions, then removes `$APM_CACHE_DIR/*.deb`.
- Return Codes:
    - `0`: Cleanup finished (returns `0` even if cache is empty).
    - `1`: Non-root or write-lock timeout.

### 2.8 `apm ssinstall`

- Usage: `apm ssinstall [--force-outside-paths|--force] <local.deb>...`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No. Note: `ssinstall` does NOT accept `-y`/`--yes` (passing `-y` causes immediate failure).
- Notes: Compliant privileged entrypoint for external installers such as Spark Store. Accepts local `.deb` paths only; stages a copy to `$APM_STATE_DIR/.ssinstall.*` (`0700` dir / `0600` file) to prevent TOCTOU, verifies `Size` and `SHA256` against the repository index (auto-refreshes index once on mismatch, refuses if still mismatched), and resolves missing dependencies from the repository.
- Return Codes:
    - `0`: All local packages verified and installed.
    - `1`: Missing argument, unknown option (including `-y`), non-root, write-lock timeout, non-`.deb` or missing file, staging copy failure, repository index mismatch or verification failure, unreadable package name, dependency install failure, or transaction failure.

### 2.9 `apm ssaudit`

- Usage: `apm ssaudit [--force-outside-paths|--force] <local.deb>...`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No (likewise does NOT accept `-y`/`--yes`).
- Notes: Same staging and dependency flow as `ssinstall`, except repository verification failure logs a `WARN` and proceeds with installation.
- Return Codes:
    - `0`: Installation completed.
    - `1`: Missing argument, unknown option (including `-y`), non-root, write-lock timeout, non-`.deb` or missing file, staging copy failure, unreadable package name, dependency install failure, or transaction failure.

### 2.10 `apm migrate`

- Usage: `apm migrate [--dry-run] [-y|--yes]`
- Privileges & Lock: Root required, acquires write lock
- Interactive: No
- Notes: Migrates packages from the legacy 1.3.x management environment (`ace-env/var/lib/apm`) to native layout and adopts `/var/lib/apm/` directories missing DB metadata. Removes the legacy environment only when all migrations succeed.
- Return Codes:
    - `0`: All migrations/adoptions succeeded (or `--dry-run` completed).
    - `1`: Unknown option, non-root, write-lock timeout, or at least one package failed to migrate.

---

## 3. Read-Only Query & Download Commands (No Root, No Write Lock)

### 3.1 `apm list`

- Usage: `apm list [--installed|--upgradable|--manual-installed|--all|--all-versions|-a]`
- Interactive: No
- Return Codes:
    - `0`: Listed successfully (including `--help`, fallback to installed-only when no index exists, or empty output).
    - `1`: Unknown option passed.

### 3.2 `apm search`

- Usage: `apm search <keyword>...`
- Interactive: No
- Return Codes:
    - `0`: Search completed (returns `0` even with zero matches).
    - `1`: No keyword provided.

### 3.3 `apm show`

- Usage: `apm show <pkg|glob>...`
- Interactive: No
- Return Codes:
    - `0`: All matching packages printed.
    - `1`: No package specified, glob matched nothing, or specified package exists in neither repository index nor local DB.

### 3.4 `apm policy` / `apm depends` / `apm rdepends`

- Usage:
    - `apm policy <pkg|glob>...`
    - `apm depends <pkg|glob>...`
    - `apm rdepends <pkg|glob>...`
- Interactive: No
- Return Codes:
    - `0`: Query completed. Note: if a literal package name (no glob) is not found in repo or local DB, these commands print a "not found / no dependencies" message and still return `0`.
    - `1`: No package specified, or glob pattern (`* ? []`) matched zero packages.

### 3.5 `apm download`

- Usage: `apm download [--dry-run|-s|--simulate] [--print-uris|--print-uri] [--directory=<dir>] [--] <pkg|glob>...`
- Notes: Directory must use `--directory=<dir>` with `=`.
- Return Codes:
    - `0`: All packages downloaded (or `--dry-run` / `--print-uris` output succeeded).
    - `1`: No package specified, unknown option, package not in repository, glob matched nothing, index unavailable, or download/verification failed.
    - `130`: Interrupted by `SIGINT` during download.

### 3.6 `apm debug`

- Usage: `apm debug`
- Return Code: `0` (read-only host, APM, repository, base environment, and env override diagnostics).

---

## 4. Container Runtime & Launch Commands (User Space, No Root, No Write Lock)

| **Command** | **Usage** | **Pre-Launch Failure (Return Code)** | **After Launch (Return Code)** |
| --- | --- | --- | --- |
| `apm run` | `apm run <pkg> [EXEC_PATH] [args...]` | `1`: Missing `<pkg>`, `$APM_STATE_DIR/<pkg>` missing, missing base or `ace-run`, or overlayfs mount failed (calling without `EXEC_PATH` delegates to `launch`). | Exact passthrough of in-container command (`ace-run`) exit code (`0~255`); `130` on `SIGINT`, `143` on `SIGTERM`/`SIGHUP`. |
| `apm launch` | `apm launch <pkg> [args...]` | `1`: Missing `<pkg>`, package dir missing, no non-`NoDisplay=true .desktop` file found, or empty `Exec=`. | Exact passthrough of `amber-pm-app-launcher` / launched app exit code (`0~255`). |
| `apm sandbox-run` | `apm sandbox-run <pkg> [EXEC_PATH] [args...]` | Same as `apm run` (sets `APM_USE_SANDBOX=1` and delegates to `run`). | Same as `apm run`. |
| `apm bwrap-run` | `apm bwrap-run <pkg> [EXEC_PATH] [args...]` | Same as `apm run` (sets `APM_USE_BWRAP=1` and delegates to `run`). | Same as `apm run`. |

---

## 5. Help, Version, Removed Commands & Easter Eggs

| **Command** | **Return Code** | **Notes** |
| --- | --- | --- |
| `apm` (no args), `-h`, `--help`, `--help-all` | `0` | Prints help text to `stdout` |
| `-v`, `--version` | `0` | Prints version string to `stdout` |
| `apm moo`, `apm amber`, `apm xmp360`, `apm bronya` | `0` | Easter-egg output |
| `apm changelog` | `1` | Removed in 2.0+; prints error and exits |
| Unknown subcommand | `1` | Prints short help and exits |

---

## 6. Bridge Integration Guidelines

1. Stream Separation: Data output (`list`, `search`, `show`, `policy`, `depends`, `rdepends`, `download --print-uris`, `debug`, `--version`) goes to `stdout`; logs (`[INFO]:`, `[WARN]:`, `[ERROR]:`, `[DEBUG]:`), progress bars, and `[Y/n]` confirmation prompts go to `stderr`.
2. Write Command Invocation Rules:
    - Always pass `-y` and close `stdin` (`< /dev/null`) when calling `install`, `remove`, or `autoremove`.
    - Do NOT pass `-y` to `ssinstall`, `ssaudit`, `update`, `clean`, `hold`, or `unhold`.
    - Pin environment variables: `APM_LANG=en`, `APM_NO_PROGRESS=1`, and optionally `APM_LOCK_TIMEOUT` and `APM_NO_AUTO_UPDATE=1`.
3. Error Granularity Limitation: Because failures in `install`, `update`, `ssinstall`, etc. all return `1`, bridge wrappers must capture and parse `[ERROR]:` lines on `stderr` to distinguish permission errors, lock timeouts, signature failures, checksum mismatches, outside-path rejections, and network failures.
