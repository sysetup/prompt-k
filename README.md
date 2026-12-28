# prompt-kit

```text
   ____             __
  / __/_ _____ ___ / /___ _____ _/|
 _\ \/ // (_-</ -_) __/ // / _ > _<
/___/\_, /___/\__/\__/\_,_/ .__//
    /___/                /_/

> Systems development company.
```

[SYSETUP.COM](https://sysetup.com) · [Architecture](#architecture) · [Installation](#installation) · [Session CLI](#interactive-session-control) · [Configuration](#configuration) · [Clean removal](#clean-removal) · [License](#documentation-contacts-and-license)

Decoupled modular GNU Bash `5.2+` interactive prompt subsystem that runs standalone on a bare `$HOME/.bashrc` or integrates as a single-directory drop-in bundle under `bashrc.d` (`custom.d/prompt/prompt-kit/`).

- **Lifecycle status:** `active` (revision `1.0.0`).
- **Intended readers:** Single-user Linux operators and software engineers running interactive GNU Bash `5.2+`.
- **Scope boundary:** Covers interactive GNU Bash `5.2+` prompts on single-user Linux workstations using printable ASCII chrome and native Bash prompt escapes. Excludes Zsh, Fish, POSIX `/bin/sh`, emojis, Nerd Font glyphs, global `DEBUG` traps, right-aligned prompts, prompt animations, multi-user `/etc/profile.d` setups, and automatic edits to `$HOME/.bashrc`.

## Contents

- [Capabilities and design highlights](#capabilities-and-design-highlights)
- [Architecture](#architecture)
- [Repository layout](#repository-layout)
- [Installation](#installation)
- [Interactive session control](#interactive-session-control)
- [Configuration](#configuration)
- [Documentation, contacts, and license](#documentation-contacts-and-license)

## Capabilities and design highlights

- **Standalone and drop-in parity:** Runs independently from bare `$HOME/.bashrc` via `init.sh` with zero `bashrc.d` files present, or drops 1:1 into `custom.d/prompt/prompt-kit/` with single-directory clean removal.
- **Strict printable ASCII presentation:** Ships five built-in presets (`default`, `minimal`, `twoline`, `ops`, `compact`) and three layout shapes (`singleline`, `twoline`, `boxed`) with zero emojis and Readline-safe `\[...\]` SGR wrapping.
- **Global and per-feature toggles:** Master `ENABLED` switch detaches `_prompt_kit_precmd` and restores the pre-activation `PS1`; disabling any of the `15` `FEAT_*` toggles short-circuits both sensor execution and segment rendering.
- **Hardened parsing and prompt sanitization:** Parses `prompt.conf` strictly as non-executing `UTF-8`/`LF` `KEY=value` data against a `25`-key allowlist, verifies non-symlink/owner/`mode & 022 == 0` trust on every loaded script and config file, and strips control/C1 escapes with two-pass `promptvars` escaping on all untrusted strings.
- **Hook coexistence and accessibility:** Appends `_prompt_kit_precmd` idempotently while preserving scalar or indexed-array `PROMPT_COMMAND` type (compatible with `direnv` and `zoxide`), preserves foreground `$?`, honors `NO_COLOR` and `TERM=dumb`, and sheds Tier-3 segments on narrow terminals.
- **In-memory session control:** Exposes the `prompt-kit` shell function with `12` subcommands operating strictly in session memory with zero config-file writes and zero `exit` calls.

## Architecture

`prompt-kit` uses a three-tier acyclic module graph separating passive leaf libraries (`lib/bash/pk_*.sh`), the pipeline binder (`lib/bash/pk_composed.sh`), the passive plugin entrypoint (`prompt-kit.sh`), the session CLI (`lib/bash/prompt-kit.sh`), and the standalone opt-in bootstrapper (`init.sh`).

```mermaid
flowchart LR
    Standalone["Bare ~/.bashrc Opt-In"] --> Init["init.sh (Standalone Bootstrap)"]
    Managed["bashrc.d modules/prompt.sh"] --> Entry["prompt-kit.sh (Passive Entry)"]
    Init --> Entry
    Entry --> Cli["lib/bash/prompt-kit.sh (Session CLI)"]
    Entry --> Composed["lib/bash/pk_composed.sh (Presets and Binder)"]
    Composed --> Context["lib/bash/pk_context.sh (Sensors)"]
    Composed --> Segments["lib/bash/pk_segments.sh (Sanitizer and Segments)"]
    Composed --> Layout["lib/bash/pk_layout.sh (Flat Plan Compiler)"]
    Composed --> Render["lib/bash/pk_render.sh (Theme Adapter and Encoder)"]
```

- **Dual-mode trust verification:** Uses host `safe_source_check` when loaded under `bashrc.d`, or an equivalent built-in verifier in standalone mode (`! -L`, `-f`, `-r`, `-O`, ancestor root containment, `mode & 022 == 0`).
- **Dual-mode semantic themes:** Reads host `THEME_COLORS` when `THEME=auto` under `bashrc.d` (`modules/theme.sh`), or falls back to built-in standalone palettes (`mono`, `green`, `ocean`, `cyberpunk`, `none`).
- **Demand-driven steady state:** Outside Git repositories, `_prompt_kit_precmd` uses pure Bash builtins with zero external forks; inside repositories, it executes at most one bounded `git --no-optional-locks` probe when `FEAT_GIT=true`.

## Repository layout

Live `prompt.conf` is ignored in version control so user tunings never pollute upstream updates. Copy [prompt.conf.example](prompt.conf.example) only when customizing settings.

| Path | Role | Mode |
| --- | --- | --- |
| `init.sh` | Standalone `$HOME/.bashrc` opt-in bootstrapper; silent in non-interactive shells and clears scratch variables | `0600` |
| `prompt-kit.sh` | Passive plugin entrypoint (`prompt_style_render`, `prompt_style_teardown`), `25`-key config parser, trust verifier, and `PROMPT_COMMAND` hook adapter | `0600` |
| `prompt.conf.example` | Neutral `25`-key declarative configuration template | `0600` |
| `lib/bash/pk_context.sh` | Demand-driven pure-Bash and bounded Git context sensors | `0600` |
| `lib/bash/pk_segments.sh` | Two-pass `promptvars`/C1 sanitizer and `12` printable ASCII segment formatters | `0600` |
| `lib/bash/pk_layout.sh` | Flat layout plan and deduplicated active sensor compiler with narrow-width shedding | `0600` |
| `lib/bash/pk_render.sh` | Runtime host-theme adapter, built-in palettes, `NO_COLOR`/`dumb` kill-switches, and `PS1`/ANSI encoder | `0600` |
| `lib/bash/pk_composed.sh` | Five named presets (`default`, `minimal`, `twoline`, `ops`, `compact`) and compiled render pipeline | `0600` |
| `lib/bash/prompt-kit.sh` | Passive session-scoped `prompt-kit` CLI (`12` subcommands, zero disk writes) | `0600` |
| `LICENSE` | MIT License notice | `0600` |

## Installation

> [!IMPORTANT]
> Installation is strictly manual user-scoped file copy (`0700` directories, `0600` files, zero symlinks). No script self-installs, invokes `sudo`, or modifies `$HOME/.bashrc` automatically.

### Prerequisites

- **Supported operating system and shell:** Linux with GNU Bash `5.2+`, GNU coreutils (`stat`, `install`), and `rsync`. Non-Bash shells (Zsh, Fish, POSIX `/bin/sh`) are unsupported.
- **Optional host binaries:** `git` (for `FEAT_GIT` status segments) and `tput` / `ncurses-bin` (for terminal color capability detection). Missing optional binaries degrade safely without aborting interactive shells.

### Standalone installation

`prompt-kit` is a sourced interactive Bash subsystem rather than a standalone executable on `$PATH`, so it installs strictly for the invoking user under `$HOME/.local/share/prompt-kit/` (zero `$HOME/.local/bin` entry and zero `sudo` required). Copying files decouples the active shell runtime from workspace edits and satisfies the non-symlink trust verifier; symlinks are rejected fail-closed.

1. From the `prompt-kit` repository root, copy the runtime files with owner-only permissions:

```bash
install -d -m 0700 -- "${HOME}/.local/share/prompt-kit" &&
  rsync -rp --chmod=D0700,F0600 --exclude='.git' --exclude='.gitignore' -- \
    LICENSE README.md prompt.conf.example init.sh prompt-kit.sh lib \
    "${HOME}/.local/share/prompt-kit/"
```

1. Optional: create a personal configuration file from the neutral template under `${XDG_CONFIG_HOME:-${HOME}/.config}/prompt-kit/prompt.conf` (or inside `${HOME}/.local/share/prompt-kit/prompt.conf`):

```bash
install -d -m 0700 -- "${XDG_CONFIG_HOME:-${HOME}/.config}/prompt-kit" &&
  install -m 0600 -- prompt.conf.example \
    "${XDG_CONFIG_HOME:-${HOME}/.config}/prompt-kit/prompt.conf"
```

1. Manually add the opt-in hook to `$HOME/.bashrc` (after `direnv` and `zoxide` hooks if present, or at any point since `_prompt_kit_precmd` appends idempotently):

```bash
if [[ -r "${HOME}/.local/share/prompt-kit/init.sh" ]]; then
  . "${HOME}/.local/share/prompt-kit/init.sh"
fi
```

### Drop-in integration with bashrc.d

> [!NOTE]
> Loading `prompt-kit` as a `bashrc.d` drop-in requires a `bashrc.d` host whose `PROMPT_STYLE` allowlist accepts hyphens (`-`) in `lib/config.sh` and `modules/prompt.sh`. Hosts restricted to `^[a-z0-9][a-z0-9_]*$` reject hyphenated style names and fall back to `default` until updated separately.

For hosts managed by `bashrc.d` (supporting bundled `custom.d/prompt/<name>/<name>.sh`), drop `prompt-kit` directly into a single directory with zero edits to `bashrc.d` core files and zero `sudo`:

1. From the `prompt-kit` repository root, copy the bundle with owner-only permissions (excluding `.git` and `.gitignore`):

```bash
install -d -m 0700 -- "${HOME}/.bashrc.d/custom.d/prompt/prompt-kit" &&
  rsync -rp --chmod=D0700,F0600 --exclude='.git' --exclude='.gitignore' -- \
    LICENSE README.md prompt.conf.example init.sh prompt-kit.sh lib \
    "${HOME}/.bashrc.d/custom.d/prompt/prompt-kit/"
```

1. Optional: copy `prompt.conf.example` to `${HOME}/.bashrc.d/custom.d/prompt/prompt-kit/prompt.conf` (`0600`) and edit desired keys.
1. Set `PROMPT_STYLE=prompt-kit` in `${HOME}/.bashrc.d/config.conf` (or test live in an existing session with `prompt_apply prompt-kit`).

### Verification

Open a new interactive shell from a neutral working directory (such as `/tmp`) and verify silence, permissions, diagnostics, and preview output:

```bash
cd /tmp &&
  bash --noprofile --norc -c 'printf ok' &&
  stat -c '%a %u:%g %n' -- "${HOME}/.local/share/prompt-kit" "${HOME}/.local/share/prompt-kit/prompt-kit.sh"
```

Inside the new interactive Bash session, run:

```bash
prompt-kit doctor
prompt-kit status
prompt-kit preview minimal
```

Expected results: non-interactive execution prints strictly `ok` with zero stderr; `stat` reports modes `700` and `600` owned by the invoking user; `prompt-kit doctor` exits `0` with all trust checks `ok`; `prompt-kit status` displays active settings and all `15` `FEAT_*` toggles; and `prompt-kit preview minimal` prints a clean preview without modifying `PS1`. For `bashrc.d` drop-in installs, substitute `${HOME}/.bashrc.d/custom.d/prompt/prompt-kit` in the `stat` command.

### Clean removal

- **Standalone uninstall:** Remove the opt-in `init.sh` block from `$HOME/.bashrc`, open a new terminal, and delete the installed runtime (plus optional XDG config directory):

```bash
rm -rf -- "${HOME}/.local/share/prompt-kit" \
  "${XDG_CONFIG_HOME:-${HOME}/.config}/prompt-kit"
```

- **Managed `bashrc.d` single-directory removal:** Set `PROMPT_STYLE` in `${HOME}/.bashrc.d/config.conf` back to `default`, `distro`, or another installed style, delete strictly the `prompt-kit` bundle directory, and open a new terminal:

```bash
rm -rf -- "${HOME}/.bashrc.d/custom.d/prompt/prompt-kit"
```

Native `bashrc.d` styles (`default`, `distro`, and any flat styles under `custom.d/prompt/`) remain operational with zero broken references.

## Interactive session control

Once active, the `prompt-kit` shell function controls prompt behavior strictly in session memory. It never modifies files on disk, never calls `exit`, and returns deterministic statuses: `0` (success), `1` (operational or diagnostic failure), and `2` (usage or input validation error).

| Subcommand | Class | Behavior |
| --- | --- | --- |
| `prompt-kit status` | Query | Prints `ENABLED`, `ACTIVE`, runtime mode, hook status, preset, shape, symbols, theme, color depth, `NO_COLOR`/`TERM`, and all `15` `FEAT_*` states |
| `prompt-kit on` / `off` | Command | Enables or disables `prompt-kit` in session, attaching or detaching `_prompt_kit_precmd` and restoring pre-activation `PS1` on `off` |
| `prompt-kit enable` / `disable <toggle>` | Command | Toggles one of `userhost`, `userhost_ssh_only`, `cwd`, `readonly`, `git`, `git_dirty`, `git_ahead_behind`, `exit_status`, `jobs`, `venv`, `ssh`, `chroot`, `container`, `time`, `root_mark`, `color`, `adaptive_width`, recompiles the layout plan, and re-renders `PS1` |
| `prompt-kit preset <name>` | Command | Applies `default`, `minimal`, `twoline`, `ops`, or `compact`, recompiles the plan, and re-renders `PS1` |
| `prompt-kit shape <name>` | Command | Applies `singleline`, `twoline`, or `boxed`, recompiles the plan, and re-renders `PS1` |
| `prompt-kit theme <name>` | Command | Applies `auto`, `none`, `0`, `mono`, `green`, `ocean`, `cyberpunk`, or a readable host palette in integrated mode, and re-renders `PS1` |
| `prompt-kit reload` | Command | Clears session overrides, re-verifies trust, and atomically reloads `prompt.conf` from disk (preserving active state on error) |
| `prompt-kit preview [preset]` | Query | Renders the current configuration or named preset to stdout using unwrapped ANSI (or plain ASCII under `NO_COLOR`/`dumb`) without mutating `PS1` |
| `prompt-kit doctor` | Query | Reports Bash version, runtime mode, resolved root, file trust modes, `PROMPT_COMMAND` type and detected hooks (`direnv`/`zoxide`), `promptvars`, `NO_COLOR`/`TERM`/color depth, optional binaries (`git`, `tput`), and single-render elapsed time |
| `prompt-kit help` / `--help` / `-h` | Query | Prints usage synopsis, subcommands, allowed enums, return statuses, and examples (zero arguments prints the compact technical screen) |

### Built-in ASCII presets

```text
default  (singleline, ascii):    [err:1] [ssh] user@host ~/src/app [ro] [git:main *+1] (venv) [jobs:1] $
minimal  (singleline, plain):    ~/src/app (main*) $
twoline  (twoline, ascii):       +--[user@host] [~/src/app] [git:main*] (venv)
                                 +--$
ops      (twoline, brackets):    +-[14:32:01]-[ctr]-[ssh]-[user@host]-[~/src/app]-[ro]-(main*)-[err:1]
                                 +->
compact  (singleline, plain):    app (main*) $
```

## Configuration

### Grammar and precedence

`prompt.conf` is parsed as non-executing `UTF-8`/`LF` data (`read -r` with zero `source` or `eval`). Blank lines and whole-line `#` comments are ignored; values after the first `=` are literal (do not wrap values in quotes or append inline comments). NUL bytes, UTF-8 BOM, CR bytes, unknown keys, duplicate keys, and invalid values fail closed atomically while preserving the prior valid state.

Configuration layers apply in strict ascending order (working-directory `./prompt.conf` auto-discovery is prohibited):

1. Built-in defaults
1. Active `PRESET` profile
1. Optional bundle `${root}/prompt.conf` (`0600`)
1. Optional standalone `${XDG_CONFIG_HOME:-${HOME}/.config}/prompt-kit/prompt.conf` (`0600`, when distinct and trusted)
1. Session-scoped `prompt-kit` overrides (in-memory only)

### Canonical 25-key schema

Reference template: [prompt.conf.example](prompt.conf.example).

| Key | Allowed values | Default | Purpose |
| --- | --- | --- | --- |
| `ENABLED` | `true` \| `false` | `true` | Master activation switch |
| `PRESET` | `default` \| `minimal` \| `twoline` \| `ops` \| `compact` | `default` | Base shape, symbol profile, path style, and default `FEAT_*` bundle |
| `SHAPE` | `inherit` \| `singleline` \| `twoline` \| `boxed` | `inherit` | Layout geometry (`inherit` follows active `PRESET`) |
| `SYMBOLS` | `inherit` \| `ascii` \| `brackets` \| `plain` | `inherit` | Printable ASCII chrome profile (`inherit` follows active `PRESET`) |
| `THEME` | `auto` \| `none` \| `0` \| `^[a-z0-9][a-z0-9_]*$` (`<= 64`) | `auto` | Semantic palette (`auto` delegates to host `THEME_COLORS` else standalone `mono`) |
| `COLOR` | `true` \| `false` | `true` | ANSI color toggle (overridden by `NO_COLOR` or `TERM=dumb`) |
| `ADAPTIVE_WIDTH` | `true` \| `false` | `true` | Sheds Tier-3 segments and compacts `cwd` when `COLUMNS < NARROW_THRESHOLD` |
| `NARROW_THRESHOLD` | integer `40`..`200` | `60` | Column threshold for narrow layout degradation |
| `PATH_STYLE` | `full` \| `short` \| `basename` | `short` | Working directory display format |
| `PATH_MAX_LEN` | integer `12`..`120` | `36` | Visible character budget when `PATH_STYLE=short` |
| `FEAT_USERHOST` | `true` \| `false` | `true` | Toggle `user@host` segment |
| `FEAT_USERHOST_SSH_ONLY` | `true` \| `false` | `false` | Restrict `user@host` strictly to SSH sessions or `EUID == 0` |
| `FEAT_CWD` | `true` \| `false` | `true` | Toggle working directory segment |
| `FEAT_READONLY` | `true` \| `false` | `true` | Toggle `[ro]` indicator when `PWD` is not writable |
| `FEAT_GIT` | `true` \| `false` | `true` | Toggle Git segment (`false` performs zero `.git` walks and zero `git` forks) |
| `FEAT_GIT_DIRTY` | `true` \| `false` | `true` | Toggle working-tree dirty markers (`*`/`?`) |
| `FEAT_GIT_AHEAD_BEHIND` | `true` \| `false` | `true` | Toggle upstream `+N`/`-M` tracking counters |
| `FEAT_EXIT_STATUS` | `true` \| `false` | `true` | Toggle `[err:N]` non-zero exit indicator |
| `FEAT_JOBS` | `true` \| `false` | `true` | Toggle `[jobs:N]` background job count |
| `FEAT_VENV` | `true` \| `false` | `true` | Toggle Python/Conda/Pyenv virtual environment badge |
| `FEAT_SSH` | `true` \| `false` | `true` | Toggle `[ssh]` session badge |
| `FEAT_CHROOT` | `true` \| `false` | `true` | Toggle `(chroot)` badge from `debian_chroot` |
| `FEAT_CONTAINER` | `true` \| `false` | `true` | Toggle container badge (`container`, `/.dockerenv`, `/run/.containerenv`) |
| `FEAT_TIME` | `true` \| `false` | `false` | Toggle `[HH:MM:SS]` local clock badge |
| `FEAT_ROOT_MARK` | `true` \| `false` | `true` | Toggle `ERROR`-colored `#` prompt mark when `EUID == 0` |

### Environment variables

| Variable | Consumer | Purpose |
| --- | --- | --- |
| `XDG_CONFIG_HOME` | `prompt-kit.sh` | Standalone config base directory (must be absolute; defaults to `$HOME/.config`) |
| `NO_COLOR` | `lib/bash/pk_render.sh` | Nonempty value unconditionally disables ANSI escapes |
| `TERM` / `COLORTERM` | `lib/bash/pk_render.sh` | Color capability and depth detection (`dumb` or empty forces colorless output) |
| `COLUMNS` | `lib/bash/pk_composed.sh` | Terminal width input for `ADAPTIVE_WIDTH` narrow-mode shedding |
| `VIRTUAL_ENV`, `CONDA_DEFAULT_ENV`, `PYENV_VERSION` | `lib/bash/pk_context.sh` | Active virtual environment name for `FEAT_VENV` |
| `SSH_CONNECTION`, `SSH_TTY`, `debian_chroot`, `container` | `lib/bash/pk_context.sh` | Session context inputs for `FEAT_SSH`, `FEAT_CHROOT`, and `FEAT_CONTAINER` |

## Documentation, contacts, and license

- **Configuration template:** [prompt.conf.example](prompt.conf.example)
- **Maintainer and contacts:** `Carlos HRG` (`Software Developer`, `SYSETUP.COM`). Report defects through the owning repository issue tracker and report security issues privately to the maintainer.
- **License:** `MIT` — see [LICENSE](LICENSE) (`Copyright (c) 2026 Carlos HRG (SYSETUP.COM)`).
