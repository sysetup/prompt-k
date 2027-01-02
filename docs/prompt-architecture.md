---
title: "Technical RFC for prompt-k presets and terminal layout"
description: >-
  This proposal defines a declarative layout and styling architecture for a standalone interactive Bash prompt engine with optional host integration. It replaces fixed prompt shapes with configurable multi-row layouts, left and right columns, registered information blocks, freely replaceable block and group delimiters, customizable block and line connectors, and column fill. All visual symbols rely strictly on native operating-system characters, box drawing, arrows, and printable ASCII typography with automatic fallback and zero external icon packs. The specification covers component inheritance, deterministic terminal width fitting, Linux system telemetry, atomic preset persistence, migration boundaries, and phased verification gates.
topics:
  - "bash"
  - "prompt-layout"
  - "terminal-rendering"
  - "presets"
  - "native-symbols"
  - "readline"
  - "shell-integration"
  - "system-metrics"
use_when:
  - "Reviewing the blueprint and contracts for configurable multi-row terminal prompt layouts."
  - "Planning implementation, test harnesses, migration, and acceptance verification for interactive Bash prompts."
  - "Validating the independence boundary between a prompt engine and an optional modular shell host."
not_for:
  - "Looking up CLI subcommands or configuration keys shipped in the current release."
  - "Installing shell startup files, third-party fonts, external icon packs, or external prompt engines."
---

# Technical RFC for prompt-k presets and terminal layout

**Specification ID:** `TECHNICAL-RFC@core`.

## Contents

- [Proposal identity and recommendation](#proposal-identity-and-recommendation)
- [Motivation, goals, and non-goals](#motivation-goals-and-non-goals)
- [Proposed technical design](#proposed-technical-design)
- [Alternatives considered and tradeoffs](#alternatives-considered-and-tradeoffs)
- [Cross-cutting impacts, migration, and risks](#cross-cutting-impacts-migration-and-risks)
- [Open questions, review feedback, and disposition](#open-questions-review-feedback-and-disposition)
- [Baseline evidence appendix](#baseline-evidence-appendix)

## Proposal identity and recommendation

- **Proposal ID:** `PK-RFC-001` (draft revision `2`, updated `2027-01-02`, Classification: `Internal`).
- **Lifecycle state:** `draft` (pending explicit repository-owner review and disposition).
- **Authoring and ownership:** Prepared for `SYSETUP.COM` (`Carlos HRG`, repository owner and maintainer; documentation governance via `Host Documentation Authority`).
- **Affected systems:** `prompt-k` (standalone interactive Bash prompt engine and drop-in bundle) and `bashrc.d` (`modules/prompt.sh` integration boundary only; zero `bashrc.d` source edits required).
- **Review process and deciding authority:** Review proceeds by requirement ID (`R01`–`R22`) and open question (`Q01`–`Q09`) in the commissioning thread. The repository owner alone holds authority to transition this proposal to `accepted`, `rejected`, `deferred`, or request further revision. Silence or review-window expiry never constitutes acceptance. Accepting this RFC remains strictly separate from implementation, release, or host installation.

**Recommendation.** Extend the single pure-Bash engine into a data-driven layout compiler and terminal renderer governed by declarative preset files under `presets/<name>.conf` (built-ins) and `$XDG_CONFIG_HOME/prompt-k/presets/<name>.conf` (user-owned). Separate structural geometry (`lines`: `singleline`, `twoline`, `threeline`) from decoration. Make every visual element—block delimiters, column group delimiters, block connectors, per-block outgoing overrides, line prefixes/suffixes, column fill, native block markers, interior padding, prompt mark, and foreground/background colors—independently configurable literal data. Eliminate all external icon-pack and patched-font integration: build every graphic symbol exclusively from native operating-system printable ASCII and a curated, finite, verified single-cell standard Unicode allowlist (box drawing, block elements, geometric pointers, arrows, and typographic punctuation) with automatic deterministic ASCII fallback.

**Confirmed requester directives vs. open decisions.** This revision incorporates every direction explicitly commissioned by the repository owner: bidirectional independence between `prompt-k` and `bashrc.d`; replacing `shape` with `lines` (`singleline`, `twoline`, `threeline`); per-row multi-block left/right columns with stable block IDs and `enable`/`disable`; full per-component customizability of delimiters (for example `(block)` changed to `[block]`), connectors (`──` changed to `-` or `─╼➤`), line connectors, column fill, colors, and prompt mark; eliminating all external icon integration in favor of native OS characters and ASCII/Unicode line-art; editable, custom, and from-scratch presets; native three-row layout convention (`system info` -> `context` -> `input`); and minimal scope without unrequested features. All remaining design choices that were not explicitly decided by the owner are tracked visibly as `open` in [Open questions, review feedback, and disposition](#open-questions-review-feedback-and-disposition).

## Motivation, goals, and non-goals

### Problem statement and drivers

Baseline inspection of `prompt-k@35fec62` and `bashrc.d@5e488bb` (detailed in [Baseline evidence appendix](#baseline-evidence-appendix)) confirms that independence and trust enforcement already work, while layout composition cannot express the commissioned requirements:

- **Coupled geometry and decoration:** `pk_layout.sh` mixes row count with ASCII framing (`SHAPE=boxed` emits the same single newline as `twoline`) and forces narrow widths down to a single row.
- **Hardcoded topology and presets:** `pk_composed.sh` stores built-in presets in Bash associative arrays, hardcodes segment order and separators in `pk_layout.sh`, and merges `user` and `host` into one `userhost` token inside `pk_segments.sh`.
- **Single-slot color model and missing chrome contracts:** `pk_render.sh` binds one foreground SGR string per token with no background colors, no surface transitions, no group delimiters, and no right-aligned upper columns.
- **Missing test harness and observed hook defect:** `prompt-k` ships no committed `tests/` tree, and real-TTY probes revealed that a scalar `PROMPT_COMMAND` peer hook can mask `[err:N]` even when the next command sees nonzero `$?`.

### Goals and non-goals

**Goals:**

1. Preserve full bidirectional independence between `prompt-k` (standalone via `init.sh`) and `bashrc.d` (optional bundle under `custom.d/prompt/prompt_k/`).
1. Express any `singleline`, `twoline`, or `threeline` layout declaratively from independently styled blocks, columns, group/block delimiters, connectors, fill, and prompt mark.
1. Render crisp, balanced terminal artwork using strictly OS-native Unicode line-art/arrows and printable ASCII with deterministic width accounting and automatic ASCII downgrade.
1. Support native data-file presets, from-scratch custom presets, explicit safe saving/updating of user presets, isolated previews, and pure-Bash Linux telemetry (`time`, `cpu`, `memory`, `battery`).
1. Bound per-prompt execution work, protect Readline cursor integrity across resizes and `promptvars` modes, and establish a committed, zero-dependency automated verification suite.

**Non-goals (explicit exclusions):**

- External icon packs, Nerd Fonts, Powerline Private Use Area (`U+E000`–`U+F8FF`, `U+F0000`+) codepoints, emoji glyphs, font binaries, font installers, or runtime icon-map loaders.
- Executable user plugins, general template languages, `source`/`eval` of configuration data, or per-block external scripts.
- Background daemons, async workers, timers, live-ticking clocks, animations, interactive TUI preset editors, or automatic writes to `$HOME/.bashrc`.
- Global `DEBUG` or `WINCH` traps, right-aligned Readline editing hooks (`RPROMPT`-style input-line editing), command-duration tracking, or telemetry sensors beyond `time`, `cpu`, `memory`, and `battery`.
- Window chrome, drop shadows, or terminal-emulator glow effects visible in reference screenshots.

### Verdict on the proposed component model

Commissioned item 11 requires validating whether the user's proposed component breakdown is sound, minimal, maintainable, and ergonomic before implementation.

| Proposed component | Verdict | Architectural placement and rationale |
| --- | --- | --- |
| Line (`singleline`, `twoline`, `threeline`) | **Confirmed** | Primary vertical container (`1..3` ordered rows). Decoupling line count from framing eliminates the `boxed` category error. |
| Column (left / right) | **Confirmed** | Horizontal anchor per row (`left` on every row, optional `right` on upper rows). Keeping columns as ordered ID lists keeps composition flat and predictable. |
| Block (stable ID) | **Confirmed** | Atomic information unit from a closed 16-ID registry, placed `0..1` times per preset. Enables unambiguous `enable`/`disable` and single-pass sensor deduplication. |
| Block delimiters | **Confirmed** | Per-block `OPEN`/`CLOSE` strings (for example `(cwd)` changed to `[cwd]` or `[[user]]`) inheriting optional preset defaults. Travel with the block and vanish when the block is empty. |
| Block connector | **Confirmed** | Per-column default join (`──`, `-`, `->`, `─╼➤`, `" │ "`) plus optional per-block outgoing override (`AFTER`). Emitted strictly between adjacent visible blocks so hidden blocks leave zero stray punctuation. |
| Line connector | **Confirmed (refined as row properties)** | Modeled as per-row `PREFIX` (`"┌── "`, `"├── "`, `"└── "`, `+--`) and upper-row `SUFFIX` (`──┤`, `--+`) rather than a separate graph entity. Preserves flat parsing and eliminates dangling cross-row state. |
| Column connector | **Confirmed (as repeating fill)** | Single-cell `FILL` (`" "`, `─`, `┄`, `·`, `.`) repeated across `gap = W - L - R` on upper rows with both columns visible. Cleanly separated from block joins. |
| Prompt mark | **Confirmed** | Dedicated required final-row token (`$`, `>`, `❯`, `➤`, `─╼➤`) followed by one ordinary space before Readline input. Keeps root and error policies independent of data blocks. |

**Four minimal structural additions required for completeness without scope creep:**

1. **Column (group) delimiters (`LINE_n_LEFT_OPEN`/`CLOSE`, `LINE_n_RIGHT_OPEN`/`CLOSE`):** Required to enclose an entire row group such as `[ 22:14 | CPU 12% | MEM 34% | BAT 87% ]` (reference screenshot 2), which block-level delimiters alone cannot express.
1. **Interior block padding (`BLOCK_<ID>_PAD`):** Required so colored-background blocks gain clean `1`-cell breathing room without polluting delimiter strings or breaking empty-block suppression.
1. **Native block marker (`BLOCK_<ID>_MARKER`):** Short optional native OS label or single-cell glyph (for example `"CPU "`, `"MEM "`, `"» "`, `"▸ "`) decoupled from formatted data and delimiters, replacing external icon packs cleanly.
1. **Adjacent-surface transition contract (`JOIN_STYLE=surface` + thin divider + end caps):** Required to join contrasting block backgrounds harmoniously using strictly native OS characters (`▌`, `▐`, `▏`, `▕`, `▸`, `◂`, `│`, `|`) without Private Use Area fonts.

With those four bounded additions, the component hierarchy (`Preset -> Line -> Column -> Block`) is minimal, acyclic, representable in flat literal `KEY=value` files, and straightforward to maintain in pure Bash.

### Requirements and acceptance criteria

All requirements below are mandatory for the proposed release. **P0** protects shell usability, cursor integrity, and data safety. **P1** delivers the commissioned layout, typography, telemetry, and preset features. Each ID doubles as a verification case ID. Artifact basenames under `lib/bash/` belong to `prompt-k` unless marked otherwise. **All proposed checks remain unrun until implemented.**

| ID | Priority | Required outcome | Primary owner | Acceptance test | Gate |
| --- | --- | --- | --- | --- | --- |
| `R01` | P0 | Run standalone in bare interactive Bash with zero `bashrc.d` files or symbols. | `init.sh`, `prompt_k.sh` | Activate twice with no host present; verify single hook attachment and clean `PS1` restoration on `off`. | `M0`, `M5` |
| `R02` | P0 | Keep `bashrc.d` fully functional without `prompt-k` and with invalid or valid `prompt_k` bundles. | `bashrc.d/modules/prompt.sh` (test target) | Select `default`, missing, malformed, and valid bundles; switch to `distro`; check stderr, `PS1`, and peer hooks. | `M0`, `M5` |
| `R03` | P0 | Preserve foreground exit status, peer `PROMPT_COMMAND` hooks, and caller shell state across lifecycle. | `prompt_k.sh` | Run `false`, success, and nonzero exit in real PTY prompt loops with scalar, dense-array, and sparse-array peers. | `M0`, `M5` |
| `R04` | P1 | Select exactly `singleline`, `twoline`, or `threeline` independently of borders or framing. | `lib/bash/pk_layout.sh` | Verify `0`, `1`, or `2` intentional newlines at sufficient width; reject `boxed` and any unknown height. | `M1` |
| `R05` | P1 | Support ordered left and right columns on every upper row anchored to screen edges. | `lib/bash/pk_layout.sh`, `pk_render.sh` | Permute blocks on both sides of rows 1 and 2; verify order and final right-edge cell at `80` and `120` columns. | `M2` |
| `R06` | P0 | Keep the final row single-column and Readline-safe for long wrapped input. | `lib/bash/pk_render.sh` | Reject final-row right columns and suffixes; type, wrap, recall, edit, resize, and erase commands with exact cursor sync. | `M2`, `M5` |
| `R07` | P1 | Address every information block by a closed stable ID with `0..1` placement, `enable`/`disable`, and identity mutual exclusion. | `lib/bash/pk_segments.sh`, `pk_layout.sh` | Move each ID across legal slots; reject invalid IDs, duplicate placements, and `userhost` co-placed with `user` or `host`; toggle without reordering neighbors. | `M1` |
| `R08` | P1 | Style every block independently (fg, bg, delimiter fg, marker fg, padding, native marker, delimiters, outgoing join). | `lib/bash/pk_render.sh` | Mutate only `cwd` styling and delimiters; verify zero unintended changes on neighboring blocks except touching surface boundaries. | `M2` |
| `R09` | P1 | Make every delimiter and connector freely replaceable literal data and suppress orphan chrome on empty blocks or columns. | `lib/bash/pk_composed.sh`, `pk_render.sh` | Swap `(cwd)` -> `[cwd]`, `──` -> `-` -> `─╼➤`, group `[ ... ]` -> `( ... )`, line prefixes, fill, and mark; hide first, middle, last, and all blocks verifying zero stray joins or caps. | `M2` |
| `R10` | P1 | Use strictly native OS symbols (printable ASCII + curated 1-cell standard Unicode allowlist) with zero external icon packs and automatic ASCII downgrade. | `lib/bash/pk_render.sh`, `pk_segments.sh` | Verify zero PUA/emoji/external-icon loads; reject non-allowlisted chrome; test `SYMBOL_MODE=unicode` vs `ascii`, `LC_ALL=C`, and `TERM=dumb` for complete readable fallback. | `M3a` |
| `R11` | P1 | Ship all built-in presets (`default`, `minimal`, `compact`, `stacked`, `framed`, `ops`, `blocks`, `system`) as declarative data files under `presets/`. | `presets/*.conf`, `pk_composed.sh` | Load all eight built-ins through the user-preset parser; verify height, three-row convention on `system`, and custom rearrangements. | `M4` |
| `R12` | P1 | Author from-scratch presets as pure data files and discover available presets via `prompt_k presets`. | `prompt_k.sh`, `prompt_k_cli.sh` | Load minimal from-scratch file in both modes; move blocks by editing lists; verify `prompt_k presets` lists native and user presets with source and height. | `M1`, `M4` |
| `R13` | P0 | Persist custom presets strictly on explicit `save` with atomic create and `--force` update for user-owned presets only. | `prompt_k.sh` | Round-trip edited native preset to new name; reject overwrite without `--force`, built-in name clobber, symlinks, and concurrent save races; allow atomic `--force` update of regular user preset. | `M4` |
| `R14` | P0 | Keep `preview` and failed loads isolated and report effective diagnostics in `status` and `doctor`. | `lib/bash/prompt_k_cli.sh` | Diff active state, hooks, CPU baseline, host theme, and files across preview and malformed reload; verify `status`/`doctor` report preset source, height, symbol mode, fallback reason, and per-block state. | `M1`, `M4` |
| `R15` | P0 | Parse presets and dynamic inputs strictly as bounded inert data safe under `promptvars` on and off. | `prompt_k.sh`, `pk_segments.sh`, `pk_render.sh` | Fuzz lengths, control/C1 bytes, NUL/BOM/CR, `$()`, backticks, `\\`, quotes, and colons across paths, branches, and config fields. | `M2`, `M4` |
| `R16` | P0 | Guarantee readable fitting, color downgrade, and light/dark legibility across constrained terminals. | `lib/bash/pk_layout.sh`, `pk_render.sh` | Test widths `20`, `40`, `59`, `60`, `80`, `120`, unset, invalid; test truecolor, 256, 16/8, `NO_COLOR`, `TERM=dumb`, wide CJK paths, and combining marks. | `M2`, `M5` |
| `R17` | P1 | Collect sampled CPU busy percentage via pure Bash `/proc/stat` reads when placed and enabled. | `lib/bash/pk_context.sh` | Verify zero forks, baseline-only first render, known tick deltas, zero-delta skip, counter-decrease reset, and re-enable reset. | `M3b` |
| `R18` | P1 | Collect estimated memory usage percentage via pure Bash `/proc/meminfo` reads when placed and enabled. | `lib/bash/pk_context.sh` | Verify zero forks, matching units, genuine `0%`, missing keys, and nonpositive total rejection. | `M3b` |
| `R19` | P1 | Collect system battery percentage(s) via pure Bash `/sys/class/power_supply` reads with prompt-time TTL cache. | `lib/bash/pk_context.sh` | Verify zero forks, absent battery, peripheral exclusion (`scope=Device`), `present=0`, `0%`, `100%`, multiple batteries (`/`-joined), and TTL reuse without background timers. | `M3b` |
| `R20` | P0 | Bound steady-state per-prompt work and latency. | `lib/bash/pk_composed.sh` | Assert zero subprocesses outside Git, zero sensor reads for disabled/unplaced blocks, zero config I/O on redraw, and p95 latency within budget. | `M3b`, `M5` |
| `R21` | P0 | Provide diagnosable breaking migration diagnostics and clean rollback. | `prompt_k_cli.sh`, `README.md`, `prompt.conf.example` | Exercise deprecated `SHAPE`, `PRESET=twoline`, and `FEAT_*` inputs; verify clear migration diagnostics and full rollback to previous bundle/config pair. | `M5` |
| `R22` | P0 | Deliver a committed, reproducible zero-dependency test harness under `tests/`. | `tests/run_tests.sh`, `tests/*.sh` | Execute full unit, parser, rendering, and `script(1)` PTY suites offline in a clean disposable home with exit `0`. | `M0`, `M5` |

### Commissioned-item traceability

| Commissioned item | Requirement IDs | Primary design sections | Exit milestones |
| --- | --- | --- | --- |
| 0 · Independence `prompt-k` <-> `bashrc.d` | `R01`, `R02`, `R03` | Independence, ownership, and runtime flow | `M0`, `M5` |
| 1 · Composable presets | `R11`, `R12`, `R13` | Configuration schema, key catalog, and storage lifecycle | `M1`, `M4` |
| 2 · Replace `shape` with `lines` (`singleline`, `twoline`, `threeline`) | `R04`, `R21` | Component model; Direct migration guide | `M1`, `M5` |
| 3 · Multi-block rows, independent styling, stable IDs, 1–2 columns | `R05`, `R06`, `R07`, `R08` | Prompt anatomy; Component model; Closed block registry | `M1`, `M2` |
| 4 · Explicit blueprint, labeled components, universal delimiter/connector mutability | `R08`, `R09`, `R15` | Prompt anatomy; Component model; Universal customization | `M1`, `M2` |
| 5 · Per-block backgrounds and harmonious neighbor transitions | `R08`, `R09`, `R16` | Native OS symbol art, width policy, and color craft | `M2`, `M3a` |
| 6 (revised) · Native OS symbols, arrows, box drawing, ASCII art ONLY (zero external icons) | `R10`, `R15`, `R16` | Native OS symbol art, width policy, and color craft | `M3a` |
| 7 · Native, edited, custom, and from-scratch presets | `R11`, `R12`, `R13`, `R14` | Configuration schema; Native presets | `M1`, `M4` |
| 8 · Per-block responsibility, color, background, native marker, enclosure | `R07`, `R08`, `R09`, `R10` | Closed block registry; Universal customization | `M1`, `M2`, `M3a` |
| 9 · Stable block IDs and `enable`/`disable` visibility | `R07`, `R14` | Closed block registry; Session semantics | `M1`, `M4` |
| 10 · Architecture research across 8 reference projects | `R05`, `R09`, `R10`, `R20` | Reference research and component crosswalk | `M0` |
| 11 · Minimal scope and explicit validation of proposed component model | `R04`–`R16`, `R20` | Verdict on the proposed component model; Non-goals | `M0`, `M5` |
| 12 · Standard 3-line convention (`system` -> `context` -> `input`) | `R04`, `R06`, `R11` | Prompt anatomy; Native presets | `M2`, `M4` |
| 13 · Tradeoffs, open questions, requirements, and phased delivery plan | `R01`–`R22` | Alternatives; Impacts and delivery; Open questions | `M0`–`M5` |

## Proposed technical design

### Independence, ownership, and runtime flow

`bashrc.d` selects a **style** (`PROMPT_STYLE=prompt_k`, `default`, or `distro`). Only `prompt-k` interprets **presets**, rows, columns, native symbol modes, and telemetry. Operators select strictly one activation path per interactive shell.

```text
Bare interactive Bash                         bashrc.d host
         |                                          |
      init.sh                               modules/prompt.sh
         |                                 /                 \
         |                         default / distro     trusted bundle
         |                                |                   |
  prompt_k_enable                     host PS1       prompt_style_render
         |                                                    |
         +---------------------> prompt_k.sh <----------------+
                                      |
               trust check -> parse presets/*.conf + prompt.conf
                                      |
                   validate closed schema -> compile flat plan
                                      |
        per-prompt: capture $? -> collect active sensors -> format blocks
                                      |
              filter empty -> measure cells -> fit/shed -> recompute joins
                                      |
                   resolve colors/fallback -> encode PS1 -> Readline
```

| Mode | Activation contract | Failure and release |
| --- | --- | --- |
| Standalone | Source `init.sh` in interactive Bash; trust-checks bundle and calls `prompt_k_enable`. Zero `bashrc.d` globals or files required. | Failed activation leaves prior `PS1` intact; `prompt_k off` restores saved `PS1` and detaches hook. |
| Host alone | `PROMPT_STYLE=default` or `distro` with zero `prompt-k` files installed. | Missing, untrusted, or ambiguous bundle warns to stderr and falls back to built-in host default. |
| Integrated | Drop bundle at `custom.d/prompt/prompt_k/`; `modules/prompt.sh` validates via `safe_source_check`, sources passively, and invokes `prompt_style_render`. | `prompt_style_teardown` detaches hook, clears cached state, and unsets `prompt_k` before switching styles. |
| Non-interactive | Both `init.sh` and `prompt_style_render` return `0` silently. | Zero hooks, file reads, telemetry samples, or stderr noise. |

**Logical module ownership** (single Bash process, zero external daemons or plugin loaders):

| Unit | Owns | Failure boundary |
| --- | --- | --- |
| `presets/*.conf` | Built-in declarative preset data files (`0600`, read-only at runtime) | Trust-checked and parsed identically to user presets; malformed built-in fails activation cleanly. |
| `prompt_k.sh` | Mode detection, trust checks, strict `KEY=value` parser, atomic config/preset commits, hook lifecycle, and atomic `save` | Rejects malformed candidate before mutating active state; keeps last valid revision on reload error. |
| `lib/bash/prompt_k_cli.sh` | Interactive session CLI (`status`, `on`, `off`, `enable`, `disable`, `preset`, `presets`, `lines`, `theme`, `reload`, `preview`, `save`, `doctor`, `help`) | Never calls `exit`; returns `0` success, `1` operational error, `2` usage/validation error; diagnostics on stderr. |
| `lib/bash/pk_composed.sh` | Effective preset resolution, compiled plan reference, isolated preview runner, and frame builder | Publishes complete frames only; preview runs against disposable buffers without advancing live CPU counters. |
| `lib/bash/pk_layout.sh` | Topology validation, registry ID uniqueness, `userhost` exclusivity, sensor deduplication, cell fitting, and overflow shedding | Rejects invalid topology at compile time; width shedding mutates only the current frame. |
| `lib/bash/pk_context.sh` | Demand-driven pure-Bash sensors (`user`, `host`, `cwd`, `readonly`, `exit_status`, `jobs`, `venv`, `ssh`, `chroot`, `container`, `time`, `cpu`, `memory`, `battery`) plus bounded Git probe | Failed optional provider emits absence; zero terminal formatting or escaping here. |
| `lib/bash/pk_segments.sh` | Closed 16-ID registry, data-to-text formatters, two-pass `promptvars`/C1 sanitizer, and native marker selection | Empty or inapplicable sensor emits no visible block. |
| `lib/bash/pk_render.sh` | Color-depth probe, semantic/ANSI/hex palette resolver, native Unicode-to-ASCII downgrade, neighbor-aware joins/surface transitions, and `PS1`/ANSI encoder | Drops unsupported colors or glyphs safely; guarantees Readline `\[...\]` balance and readable fallback. |

**Per-prompt execution and lifecycle invariants:**

1. **Atomic activation and reload:** Verify trust, parse preset + config layers, validate all keys/lengths/charsets/topology, compile the deduplicated sensor plan, and build a trial frame before committing settings, revision counter, and hook ownership together (fixing baseline `prompt_k.sh:422-432,670-690`, which committed config before recompilation).
1. **Prompt redraw (`_prompt_k_precmd`):** Capture `$?` first; recompile only if revision, `COLUMNS`, locale UTF-8 status, or `NO_COLOR`/`TERM`/`COLORTERM` changed; collect each required sensor once; format visible blocks; measure cells and shed on overflow; recompute visible neighbors and surface transitions; encode once; assign `PS1`; return exact original `$?`. Zero config I/O and zero subprocesses outside Git.
1. **Scalar and array `PROMPT_COMMAND` status contract (M0 gate):** Baseline `prompt_k.sh:454-531` appends `_prompt_k_precmd` last, allowing an earlier scalar peer hook to clobber `$?` before capture. At M0, validate real-PTY behavior across scalar, dense-array, and sparse-array `PROMPT_COMMAND` with context-mutating peers (such as `direnv` and `zoxide`). Capture `$?` in a tiny leading capture hook (`_prompt_k_capture_rc`) while keeping `_prompt_k_precmd` after peers that refresh `PWD`/`VIRTUAL_ENV`, OR place a single hook first if peers are purely passive—selecting and proving the exact two-hook vs. single-hook mechanism at M0 without parsing arbitrary user shell commands or mutating peer strings on detach.
1. **Clean release:** `off` detaches strictly `prompt-k` hook entry(ies) and restores saved `PS1`. Teardown additionally clears cached CPU/battery state and unsets `prompt_k`. Never modify user traps, shell options, `PWD`, `umask`, or positional parameters.

### Prompt anatomy

Every logical row composes strictly from left to right using explicit, non-overlapping slots. On upper rows (`1` to `height - 1`), `LINE_n_SUFFIX` anchors strictly at the far right end of the row (after `RIGHT_GROUP` when right blocks are visible, or after `LEFT_GROUP` when only left blocks are visible, and suppressed when the row has zero visible blocks unless explicitly preserved—see `Q04`). On the final (input) row, `LINE_n_RIGHT*`, `LINE_n_FILL*`, and `LINE_n_SUFFIX` are prohibited so Readline owns the rest of the terminal line.

**Full three-row anatomy (`threeline`, native Unicode line-art):**

```text
Row 1 (System telemetry, left column with column/group delimiters):
┌── [ 22:14 │ CPU 12% │ MEM 34% │ BAT 87% ]
│   │  │    │   │     │   │     │   │     │
│   │  │    │   │     │   │     │   │     └─ LINE_1_LEFT_CLOSE (" ]")
│   │  │    │   │     │   │     │   └─────── Block: battery
│   │  │    │   │     │   │     └─────────── LINE_1_LEFT_JOIN (" │ ")
│   │  │    │   │     │   └───────────────── Block: memory
│   │  │    │   │     └───────────────────── LINE_1_LEFT_JOIN (" │ ")
│   │  │    │   └─────────────────────────── Block: cpu
│   │  │    └─────────────────────────────── LINE_1_LEFT_JOIN (" │ ")
│   │  └──────────────────────────────────── Block: time
│   └─────────────────────────────────────── LINE_1_LEFT_OPEN ("[ ")
└─────────────────────────────────────────── LINE_1_PREFIX ("┌── ")

Row 2 (Context left + repeating column fill + right column + optional suffix):
├── dev@box  ~/projects/webapp  » main ────────────────────────── [err:1]──┤
│   │  ││  │         │        │   │             │                 │  │  │  │
│   │  ││  │         │        │   │             │                 │  │  │  └─ LINE_2_SUFFIX ("──┤", optional)
│   │  ││  │         │        │   │             │                 │  │  └──── LINE_2_RIGHT_CLOSE ("]")
│   │  ││  │         │        │   │             │                 │  └─────── Block: exit_status
│   │  ││  │         │        │   │             │                 └────────── LINE_2_RIGHT_OPEN ("[")
│   │  ││  │         │        │   │             └──────────────────────────── LINE_2_FILL ("─", padded)
│   │  ││  │         │        │   └────────────────────────────────────────── Block: git
│   │  ││  │         │        └────────────────────────────────────────────── LINE_2_LEFT_JOIN ("  ")
│   │  ││  │         └─────────────────────────────────────────────────────── Block: cwd
│   │  ││  └───────────────────────────────────────────────────────────────── LINE_2_LEFT_JOIN ("  ")
│   │  │└──────────────────────────────────────────────────────────────────── Block: host
│   │  └───────────────────────────────────────────────────────────────────── BLOCK_USER_AFTER ("@")
│   └──────────────────────────────────────────────────────────────────────── Block: user
└──────────────────────────────────────────────────────────────────────────── LINE_2_PREFIX ("├── ")

Row 3 (Dedicated input row, final left column + prompt mark + mandatory space):
└── ❯ _
│   │ └─ Mandatory single ordinary space + Readline editing cursor
│   └─── MARK ("❯", styled via MARK_FG / MARK_BG; root override MARK_ROOT)
└─────── LINE_3_PREFIX ("└── ")
```

**Single-block interior micro-anatomy and neighbor join:**

```text
  [  ·  »   main  ·  ]  ─╼➤  (  ·  ~/app  ·  )
  │  │  │    │    │  │   │   │  │    │    │  │
  │  │  │    │    │  │   │   │  │    │    │  └─ BLOCK_CWD_CLOSE (")")
  │  │  │    │    │  │   │   │  │    │    └──── BLOCK_CWD_PAD (right)
  │  │  │    │    │  │   │   │  │    └───────── Formatted value ("~/app")
  │  │  │    │    │  │   │   │  └────────────── BLOCK_CWD_PAD (left)
  │  │  │    │    │  │   │   └───────────────── BLOCK_CWD_OPEN ("(")
  │  │  │    │    │  │   └───────────────────── Connector: BLOCK_GIT_AFTER or LINE_n_LEFT_JOIN
  │  │  │    │    │  └───────────────────────── BLOCK_GIT_CLOSE ("]")
  │  │  │    │    └──────────────────────────── BLOCK_GIT_PAD (right)
  │  │  │    └───────────────────────────────── Formatted value ("main")
  │  │  └────────────────────────────────────── BLOCK_GIT_MARKER ("» ", optional native symbol)
  │  └───────────────────────────────────────── BLOCK_GIT_PAD (left)
  └──────────────────────────────────────────── BLOCK_GIT_OPEN ("[")
```

**Upper-row suffix rule (two-column vs. left-only framed row):**

```text
Two columns:   [LINE_n_PREFIX][LEFT_GROUP][FILL][RIGHT_GROUP][LINE_n_SUFFIX]
Left only:     [LINE_n_PREFIX][LEFT_GROUP][LINE_n_SUFFIX]     e.g. +--[user@host]--[~/app]--+
Right only:    [LINE_n_PREFIX][LEADING_SPACES][RIGHT_GROUP][LINE_n_SUFFIX]
```

### Component model and style inheritance

```mermaid
classDiagram
    class Preset {
        +string name
        +enum lines
        +enum symbol_mode
        +string theme
        +string mark
        +string mark_root
        +string path_style
        +int path_max_len
        +string block_default_open
        +string block_default_close
        +int block_default_pad
    }
    class Line {
        +int index
        +string prefix
        +string suffix
        +char fill
        +int fill_pad
        +color fg
        +color bg
    }
    class Column {
        +enum side
        +string group_open
        +string group_close
        +string join
        +enum join_style
        +string thin_join
        +string cap
        +color join_fg
        +color join_bg
    }
    class Block {
        +string id
        +bool enabled
        +string open
        +string close
        +int pad
        +string marker
        +string after
        +color fg
        +color bg
        +color delim_fg
        +color marker_fg
    }
    Preset "1" *-- "1..3" Line : contains
    Line "1" *-- "1..2" Column : anchors
    Column "1" *-- "0..n" Block : orders
```

**Structural invariants:**

1. **Line cardinality:** `singleline` declares `1` line (`1`); `twoline` declares `2` (`1..2`); `threeline` declares `3` (`1..3`). Keys referencing rows above the declared height are rejected.
1. **Column cardinality:** Every row has a `LEFT` column (`LINE_n_LEFT`, possibly empty). Only upper rows (`n < height`) may declare `LINE_n_RIGHT*`, `LINE_n_FILL*`, or `LINE_n_SUFFIX`.
1. **Block placement uniqueness:** Each of the `16` closed registry IDs may appear at most once (`0..1`) across the entire preset. Duplicate IDs fail validation.
1. **Identity mutual exclusion:** A preset MUST NOT place `userhost` together with `user` or `host` (whether enabled or disabled). Use either `userhost` as a single block or `user` and `host` as two separately styled blocks.
1. **Prompt mark invariant:** Exactly one `prompt_mark` renders after the final row's left column, followed by one ordinary space. Empty block lists never suppress the prompt mark.

**Attribute inheritance cascade (highest to lowest priority):**

| Visual attribute | Priority 1 (Specific) | Priority 2 (Column) | Priority 3 (Line) | Priority 4 (Preset) | Priority 5 (Engine default) |
| --- | --- | --- | --- | --- | --- |
| Block text foreground | `BLOCK_<ID>_FG` | — | — | `THEME` semantic slot for `<ID>` | Built-in `mono` semantic slot |
| Block background | `BLOCK_<ID>_BG` | — | — | `BLOCK_DEFAULT_BG` | `default` (terminal bg) |
| Block delimiter fg | `BLOCK_<ID>_DELIM_FG` | — | — | Resolved `BLOCK_<ID>_FG` | Resolved block fg |
| Block delimiter bg | Resolved `BLOCK_<ID>_BG` | — | — | — | Resolved block bg |
| Block marker fg | `BLOCK_<ID>_MARKER_FG` | — | — | Resolved `BLOCK_<ID>_FG` | Resolved block fg |
| Block delimiters (`OPEN`/`CLOSE`) | `BLOCK_<ID>_OPEN`/`CLOSE` | — | — | `BLOCK_DEFAULT_OPEN`/`CLOSE` | Empty `""` |
| Block padding (`PAD`) | `BLOCK_<ID>_PAD` | — | — | `BLOCK_DEFAULT_PAD` | `0` |
| Block connector | `BLOCK_<ID>_AFTER` (iff authored successor remains adjacent) | `LINE_n_<SIDE>_JOIN` | — | — | Single space `" "` |
| Group delimiters fg/bg | `LINE_n_<SIDE>_GROUP_FG`/`BG` | — | `LINE_n_FG`/`BG` | `MUTED` on `default` | `MUTED` on `default` |
| Connector / join fg/bg | `LINE_n_<SIDE>_JOIN_FG`/`BG` (or surface neighbor bgs in `surface` mode) | — | `LINE_n_FG`/`BG` | `MUTED` on `default` | `MUTED` on `default` |
| Line prefix / suffix fg/bg | `LINE_n_PREFIX_FG`/`BG`, `LINE_n_SUFFIX_FG`/`BG` | — | `LINE_n_FG`/`BG` | `MUTED` on `default` | `MUTED` on `default` |
| Column fill fg/bg | `LINE_n_FILL_FG`/`BG` | — | `LINE_n_FG`/`BG` | `MUTED` on `default` | `MUTED` on `default` |

### Closed block registry

Every placeable block references one of the `16` closed registry IDs below. IDs select the data provider, formatter, visibility predicate, default semantic slot, native marker, and overflow shedding tier (Tier `1`: critical status; Tier `2`: core navigation/identity; Tier `3`: secondary environment and system telemetry).

| Block ID | Data provider and shared deps | Formatter and visibility rule | Default slot | Default native marker (`ascii` / `unicode`) | Default delimiters (`default` preset) | Shed tier |
| --- | --- | --- | --- | --- | --- | --- |
| `user` | Pure Bash `\u`, `EUID`; optional `ssh` if `OPT_USERHOST_SSH_ONLY=true` | Username; hidden when `OPT_USERHOST_SSH_ONLY=true` and neither SSH nor root | `PRIMARY` (`ERROR` if root) | `""` / `""` | `""` / `""` | 2 |
| `host` | Pure Bash `\h`, `EUID`; optional `ssh` if `OPT_USERHOST_SSH_ONLY=true` | Short hostname; same SSH/root visibility rule as `user` | `SECONDARY` | `""` / `""` | `""` / `""` | 2 |
| `userhost` | Shares `user`, `host`, `is_root`, optional `ssh` | `user@host` (or `user` alone if host empty); mutually exclusive with `user`/`host` | `PRIMARY` (`ERROR` if root) | `""` / `""` | `""` / `""` | 2 |
| `cwd` | Pure Bash `PWD`, `HOME` | Formatted per `PATH_STYLE` (`full`, `short`, `basename`) and `PATH_MAX_LEN` | `ACCENT` | `""` / `""` | `""` / `""` | 1 (compacts first) |
| `readonly` | Pure Bash `[[ ! -w "$PWD" ]]` | Visible only when current directory is non-writable (`ro`) | `WARN` | `""` / `""` | `[` / `]` | 2 |
| `git` | Pure Bash `.git` walk + single bounded `git --no-optional-locks` probe | Branch or `@shortoid` inside repos; appends dirty (`*`/`?`) and `+A`/`-B` per `OPT_GIT_*` | `SUCCESS` (`WARN` if dirty) | `"git:"` / `"» "` | `[` / `]` | 2 |
| `exit_status` | Captured foreground `$?` | Visible when `$? > 0` (`err:N`; optional success display tracked in `Q05`) | `ERROR` | `"err:"` / `"✗ "` | `[` / `]` | 1 (retained) |
| `jobs` | Pure Bash `\j` | Visible only when background job count `> 0` (`jobs:N`) | `CONTEXT` | `"jobs:"` / `"• "` | `[` / `]` | 3 |
| `venv` | `VIRTUAL_ENV`, `CONDA_DEFAULT_ENV`, `PYENV_VERSION` | Visible only when an active environment name is nonempty | `SECONDARY` | `""` / `""` | `(` / `)` | 3 |
| `ssh` | `SSH_CONNECTION`, `SSH_TTY` | Visible only inside an SSH session (`ssh`) | `WARN` | `""` / `""` | `[` / `]` | 3 |
| `chroot` | `debian_chroot` | Visible only when `debian_chroot` is nonempty | `CONTEXT` | `""` / `""` | `(` / `)` | 3 |
| `container` | `container` env, `/.dockerenv`, `/run/.containerenv` | Visible only inside a detected container (`ctr` or `ctr:<name>`) | `CONTEXT` | `""` / `""` | `[` / `]` | 3 |
| `time` | Pure Bash `printf '%(%H:%M:%S)T' -1` (or `%(%H:%M)T` per `TIME_FORMAT`) | Local clock snapshot at prompt render time | `MUTED` | `""` / `""` | `[` / `]` | 3 |
| `cpu` | Pure Bash `/proc/stat` aggregate `cpu` delta | Whole `%` busy since prior prompt; absent on first sample or invalid delta | `CONTEXT` | `"CPU "` / `"CPU "` | `[` / `]` | 3 |
| `memory` | Pure Bash `/proc/meminfo` (`MemTotal`, `MemAvailable`) | Whole `%` used; absent on unreadable/invalid totals; preserves genuine `0%` | `CONTEXT` | `"MEM "` / `"MEM "` | `[` / `]` | 3 |
| `battery` | Pure Bash `/sys/class/power_supply/*` (`type=Battery`, non-`Device`, present) | Whole `%` (multi-battery `N%/M%` in sorted device order); absent when no system battery exists | `SUCCESS` (`WARN` `<= 20%`, `ERROR` `<= 10%`) | `"BAT "` / `"BAT "` | `[` / `]` | 3 |

**Non-placeable controls (separate namespace):** Behavioral switches cannot appear in `LINE_n_LEFT` or `LINE_n_RIGHT`. They use dedicated prefixes (`OPT_*` and top-level global controls) so block keys (`BLOCK_<ID>_*`) and behavioral modifiers never collide: `OPT_USERHOST_SSH_ONLY`, `OPT_GIT_DIRTY`, `OPT_GIT_AHEAD_BEHIND`, `OPT_ROOT_MARK`, `TIME_FORMAT`, `COLOR`, `ADAPTIVE_WIDTH`, `NARROW_THRESHOLD`, `PATH_STYLE`, `PATH_MAX_LEN`, `SYMBOL_MODE`, and `THEME`. Shared sensors stay active whenever any enabled consumer needs them (for instance, hiding the `ssh` block still reads SSH detection when `OPT_USERHOST_SSH_ONLY=true`).

### Configuration schema, key catalog, and storage lifecycle

**Unified declarative storage (native presets as data):**

- **Built-in presets:** Shipped as read-only declarative files in `<bundle-root>/presets/<name>.conf` (directory mode `0700`, files mode `0600`). Verified by the same trust verifier (`safe_source_check` under `bashrc.d`, which falls back cleanly to `stat` without modifying `bashrc.d`, or the built-in verifier in standalone mode) and parsed by the exact same closed parser as user presets.
- **User presets:** Stored in `$XDG_CONFIG_HOME/prompt-k/presets/<name>.conf` (`0700` dir, `0600` file; unset, empty, or relative `XDG_CONFIG_HOME` resolves to `$HOME/.config` when `$HOME` is absolute). Both standalone and integrated modes may select a user preset by name.
- **Session/host configuration:** `<bundle-root>/prompt.conf` (both modes) and `$XDG_CONFIG_HOME/prompt-k/prompt.conf` (standalone mode only, skipped in integrated mode). Keep `prompt.conf` sparse so global defaults do not shadow preset choices.
- **Resolution precedence (lowest to highest):** Engine defaults -> Selected preset file (`presets/<name>.conf`) -> Bundle `prompt.conf` -> Standalone XDG `prompt.conf` -> Active session edits.

**Grammar and security parsing rules:** Read strictly as UTF-8 with LF line endings via pure Bash `read -r` (zero `source`, zero `eval`). Split on the first `=`, treat everything after `=` as literal data (no quote stripping, no inline comments), ignore blank lines and whole-line `#` comments. Fail closed before mutating active state on NUL bytes, UTF-8 BOM, CR bytes, invalid UTF-8, disallowed control/C1 bytes, unknown keys, duplicate keys, scope mismatches (`LINE_*`/`BLOCK_*` in `prompt.conf` or `PRESET`/`ENABLED` in a preset file), out-of-range lengths, or invalid values. `LINES` is a configuration key name only; never overwrite Bash's shell `LINES` or `COLUMNS` variables.

**Complete key catalog with bounds and allowed character classes:**

Character-class shorthand below: **Safe-Chrome** = printable ASCII (`U+0020`–`U+007E`) plus the finite verified 1-cell native OS Unicode allowlist defined in [Native OS symbol art, width policy, and color craft](#native-os-symbol-art-width-policy-and-color-craft); zero C0/C1 controls, zero TAB/CR/LF/NUL, zero ANSI escapes, zero PUA, zero emoji, zero combining marks, zero wide characters. **Color** = semantic slot (`PRIMARY`, `SECONDARY`, `ACCENT`, `MUTED`, `CONTEXT`, `ERROR`, `SUCCESS`, `WARN`), `default`, `ansi:<0..255>`, or `#RRGGBB` (case-insensitive 6 hex digits). **Name** = `^[a-z0-9][a-z0-9_]*$`.

| Key or key family | File scope | Type and allowed values | Default | Max length (cells / bytes) | Allowed charset |
| --- | --- | --- | --- | --- | --- |
| `ENABLED` | `prompt.conf` | Boolean (`true` \| `false`) | `true` | `5` chars / `5` B | ASCII letters |
| `PRESET` | `prompt.conf` | Preset identifier (`Name`) | `default` | `64` chars / `64` B | `^[a-z0-9][a-z0-9_]*$` |
| `LINES` | Preset (required); `prompt.conf` (optional override) | Enum (`singleline` \| `twoline` \| `threeline`) | Preset's own value | `10` chars / `10` B | ASCII lowercase |
| `SYMBOL_MODE` | Both | Enum (`ascii` \| `unicode` \| `auto`) | `auto` (Unicode on UTF-8 TTY, else ASCII) | `7` chars / `7` B | ASCII lowercase |
| `THEME` | Both | `auto` \| `none` \| `0` \| `Name` | `auto` | `64` chars / `64` B | `^[a-z0-9][a-z0-9_]*$` |
| `COLOR` | `prompt.conf` | Boolean (`true` \| `false`) | `true` | `5` chars / `5` B | ASCII letters |
| `ADAPTIVE_WIDTH` | `prompt.conf` | Boolean (`true` \| `false`) | `true` | `5` chars / `5` B | ASCII letters |
| `NARROW_THRESHOLD` | `prompt.conf` | Integer `40`..`200` | `60` | `3` chars / `3` B | ASCII digits |
| `PATH_STYLE` | Both | Enum (`full` \| `short` \| `basename`) | `short` | `8` chars / `8` B | ASCII lowercase |
| `PATH_MAX_LEN` | Both | Integer `12`..`120` | `36` | `3` chars / `3` B | ASCII digits |
| `TIME_FORMAT` | Both | Enum (`hms` (`HH:MM:SS`) \| `hm` (`HH:MM`)) | `hms` | `3` chars / `3` B | ASCII lowercase |
| `OPT_USERHOST_SSH_ONLY`, `OPT_GIT_DIRTY`, `OPT_GIT_AHEAD_BEHIND`, `OPT_ROOT_MARK` | Both | Boolean (`true` \| `false`) | `false`, `true`, `true`, `true` | `5` chars / `5` B | ASCII letters |
| `LINE_n_LEFT`, `LINE_n_RIGHT` | Preset (`RIGHT` upper rows only) | Comma-separated unique registry IDs (zero spaces) or empty | Empty `""` | `<= 16` IDs / `256` B | `a-z`, `_`, `,` |
| `LINE_n_PREFIX`, `LINE_n_SUFFIX` | Preset (`SUFFIX` upper rows only) | Literal string | Empty `""` | `0..12` cells / `<= 36` B | Safe-Chrome |
| `LINE_n_FILL` | Preset (upper rows only) | Single literal cell | Space `" "` | Exactly `1` cell / `<= 4` B | Safe-Chrome (1 cell) |
| `LINE_n_FILL_PAD` | Preset (upper rows only) | Integer `0` \| `1` | `1` (non-space fill), `0` (space) | `1` char / `1` B | `0` or `1` |
| `LINE_n_LEFT_OPEN`, `LINE_n_LEFT_CLOSE`, `LINE_n_RIGHT_OPEN`, `LINE_n_RIGHT_CLOSE` | Preset (`RIGHT` upper rows only) | Column/group delimiters | Empty `""` | `0..8` cells / `<= 24` B | Safe-Chrome |
| `LINE_n_LEFT_JOIN`, `LINE_n_RIGHT_JOIN` | Preset (`RIGHT` upper rows only) | Literal block connector | Single space `" "` | `0..8` cells / `<= 24` B | Safe-Chrome |
| `LINE_n_LEFT_JOIN_STYLE`, `LINE_n_RIGHT_JOIN_STYLE` | Preset (`RIGHT` upper rows only) | Enum (`literal` \| `surface`) | `literal` | `7` chars / `7` B | ASCII lowercase |
| `LINE_n_LEFT_THIN_JOIN`, `LINE_n_RIGHT_THIN_JOIN` | Preset (`RIGHT` upper rows only) | Same-background surface divider | `│` (Unicode) / `\|` (ASCII) | `0..4` cells / `<= 12` B | Safe-Chrome |
| `LINE_n_LEFT_CAP`, `LINE_n_RIGHT_CAP` | Preset (`RIGHT` upper rows only) | Optional outer cap in `surface` mode | Empty `""` | `0..4` cells / `<= 12` B | Safe-Chrome |
| `LINE_n_FG`, `LINE_n_BG`, `LINE_n_PREFIX_FG`/`BG`, `LINE_n_SUFFIX_FG`/`BG`, `LINE_n_FILL_FG`/`BG`, `LINE_n_LEFT_GROUP_FG`/`BG`, `LINE_n_RIGHT_GROUP_FG`/`BG`, `LINE_n_LEFT_JOIN_FG`/`BG`, `LINE_n_RIGHT_JOIN_FG`/`BG` | Preset | Color token | `MUTED` / `default` (or inherit `LINE_n_*`) | `<= 10` chars / `10` B | Color |
| `BLOCK_DEFAULT_OPEN`, `BLOCK_DEFAULT_CLOSE` | Preset | Preset-wide default block delimiters | Empty `""` | `0..8` cells / `<= 24` B | Safe-Chrome |
| `BLOCK_DEFAULT_PAD` | Preset | Integer `0` \| `1` \| `2` | `0` | `1` char / `1` B | `0`..`2` |
| `BLOCK_DEFAULT_BG` | Preset | Color token | `default` | `<= 10` chars / `10` B | Color |
| `BLOCK_<ID>_ENABLED` | Both | Boolean (`true` \| `false`) | `true` for placed IDs | `5` chars / `5` B | ASCII letters |
| `BLOCK_<ID>_OPEN`, `BLOCK_<ID>_CLOSE` | Preset | Per-block opening/closing delimiter | Inherits `BLOCK_DEFAULT_*` | `0..8` cells / `<= 24` B | Safe-Chrome |
| `BLOCK_<ID>_PAD` | Preset | Integer `0` \| `1` \| `2` | Inherits `BLOCK_DEFAULT_PAD` | `1` char / `1` B | `0`..`2` |
| `BLOCK_<ID>_MARKER` | Preset | Optional native OS prefix label/symbol | Registry default (empty suppresses) | `0..8` cells / `<= 24` B | Safe-Chrome |
| `BLOCK_<ID>_AFTER` | Preset | Outgoing connector override to authored successor | Omitted (uses column join); empty `""` touches next block | `0..8` cells / `<= 24` B | Safe-Chrome |
| `BLOCK_<ID>_FG`, `BLOCK_<ID>_BG`, `BLOCK_<ID>_DELIM_FG`, `BLOCK_<ID>_MARKER_FG` | Preset | Color token | Registry slot / `default` / inherit fg | `<= 10` chars / `10` B | Color |
| `MARK`, `MARK_ROOT` | Preset | Nonempty literal prompt symbol | `$` / `#` | `1..8` cells / `<= 24` B | Safe-Chrome (nonempty) |
| `MARK_FG`, `MARK_BG`, `MARK_ROOT_FG`, `MARK_ROOT_BG` | Preset | Color token | `PRIMARY`/`default`; `ERROR`/`default` | `<= 10` chars / `10` B | Color |

In key names, `n` is a single decimal digit (`1`..`3`) and `<ID>` is the exact uppercase registry identifier (for example `EXIT_STATUS`, `USERHOST`, `CWD`). Reject partial or unrecognized prefixes fail-closed.

**Explicit persistence and update lifecycle (`save`):**

1. `prompt_k save <name>` serializes the effective configured preset (prior to width shedding, environmental suppression, or live sensor readings) to `$XDG_CONFIG_HOME/prompt-k/presets/<name>.conf`. It preserves hidden placements, theme/symbol references, and explicit session edits. It NEVER writes `PS1`, `PWD`, username, hostname, environment variables, hook text, or expanded host palette codes.
1. Built-in preset names (`default`, `minimal`, `compact`, `stacked`, `framed`, `ops`, `blocks`, `system`) are permanently reserved and cannot be saved over.
1. Without `--force`, `prompt_k save <name>` writes to a unique `0600` temp file inside the destination `0700` directory, round-trip validates it with the parser, and publishes via non-clobbering link/rename (`noclobber`/atomic create); an existing target fails cleanly without modification.
1. With `--force` (`prompt_k save --force <name>`), updating an existing **user-owned regular non-symlink** preset is allowed: validate ownership and non-symlink status, write and round-trip parse the new `0600` temp file in the same directory, then atomically `mv -f` over the target so an interrupted write or invalid draft never corrupts the previous preset. Clean up strictly the writer's temp file on exit or failure.
1. Saving never activates `<name>` automatically. Persist selection explicitly by setting `PRESET=<name>` in `prompt.conf`.

**Session CLI contract (`prompt_k`):**

| Subcommand | Behavior |
| --- | --- |
| `status` | Prints active state, mode, hook status, preset name and source (`builtin` vs `user`), configured vs effective `LINES`, `SYMBOL_MODE` (and active fallback reason), theme/color depth, and per-block state (`visible`, `hidden-empty`, `disabled`, `width-shed`, `unplaced`). |
| `presets` | Lists all built-in and trusted user presets with source (`builtin` \| `user`), declared `LINES`, and active marker. |
| `preset <name>` | Loads `<name>`, clears prior per-preset session overrides, recompiles atomically, and updates `PS1`. |
| `lines <height>` | Projects the current session layout to `singleline`, `twoline`, or `threeline` in memory (never mutates files on disk). |
| `enable` / `disable <id\|opt>` | Toggles a placed block (`BLOCK_<ID>_ENABLED`) or behavioral option (`color`, `adaptive_width`, `git_dirty`, `git_ahead_behind`, `userhost_ssh_only`, `root_mark`) in place. Enabling an unplaced block ID returns status `2` with a placement diagnostic. |
| `theme <name>` | Selects `auto`, `none`, `0`, standalone palette, or integrated host palette without calling `theme_apply` during preview/redraw. |
| `save [--force] <name>` | Explicitly persists or atomically updates a user-owned preset file. |
| `preview [name]` | Renders the current configuration or candidate preset to stdout in unwrapped ANSI (or plain text under `NO_COLOR`/`dumb`) with zero mutation of `PS1`, active plan, or live CPU counters. |
| `reload` | Clears session overrides, re-verifies trust, and atomically reloads active preset and `prompt.conf` (keeps prior valid state on error). |
| `on` / `off` / `doctor` / `help` | Master activation, clean hook/PS1 restoration, trust/environment/fallback/timing diagnostics, and registry-derived CLI help. |

**Deterministic height projection (`prompt_k lines <height>`):** When the requested height matches the active preset's declared `LINES`, keep every authored position and decoration untouched. When heights differ, flatten placed IDs in deterministic top-to-bottom, left-then-right order (retaining disabled IDs):

- Target `singleline`: place all IDs into `LINE_1_LEFT` before `MARK`; clear upper-row prefixes, suffixes, fill, and right columns.
- Target `twoline`: place all IDs into `LINE_1_LEFT`; leave `LINE_2_LEFT` empty for `MARK`.
- Target `threeline`: partition stably into telemetry IDs (`time`, `cpu`, `memory`, `battery`) in `LINE_1_LEFT` and remaining context IDs in `LINE_2_LEFT`; leave `LINE_3_LEFT` empty for `MARK`.

For example, projecting `default` (`exit_status,time,container,chroot,ssh,userhost,cwd,readonly,git,venv,jobs`) with `prompt_k lines threeline` yields `LINE_1_LEFT=time`, `LINE_2_LEFT=exit_status,container,chroot,ssh,userhost,cwd,readonly,git,venv,jobs`, and `LINE_3_LEFT=` while retaining each block's style and reporting the projection in `status`. Re-selecting the original preset restores its authored layout verbatim.

### Universal customization of delimiters and connectors

Every structural boundary and join in `prompt-k` is declarative data that an operator can change per preset, per column, or per block with zero code edits:

- **Block delimiters (`BLOCK_<ID>_OPEN`, `BLOCK_<ID>_CLOSE`):** Change any block freely from parentheses `(~/app)` to square brackets `[~/app]`, double brackets `[[~/app]]`, braces `{~/app}`, angle brackets `<~/app>`, guillemets `«~/app»`, vertical bars `|~/app|`, half-blocks `▌~/app▐`, asymmetric pairs `[~/app)`, or empty `""` (bare text). Set `BLOCK_DEFAULT_OPEN` and `BLOCK_DEFAULT_CLOSE` to restyle all blocks at once, and override individual blocks selectively.
- **Column / group delimiters (`LINE_n_LEFT_OPEN`/`CLOSE`, `LINE_n_RIGHT_OPEN`/`CLOSE`):** Wrap an entire visible column group in `[ ... ]`, `( ... )`, `╭ ... ╮`, `<< ... >>`, or omit them (`""`). Suppressed automatically when the column has zero visible blocks.
- **Block connectors (`LINE_n_LEFT_JOIN`, `LINE_n_RIGHT_JOIN`, `BLOCK_<ID>_AFTER`):** Replace any inter-block connector freely—for example switching `──` to `-`, `--`, `->`, `─╼➤`, `" │ "`, `" · "`, `" › "`, a single space, or empty `""` (flush adjacent surfaces). `BLOCK_<ID>_AFTER` customizes one specific boundary (such as `BLOCK_USER_AFTER=@` between `user` and `host`, or `BLOCK_CWD_AFTER=─╼➤`) and emits strictly when its authored successor remains immediately adjacent and visible, so hiding `host` never strands a bare `@`.
- **Line connectors (`LINE_n_PREFIX`, `LINE_n_SUFFIX`):** Replace row anchors freely (`"┌── "`, `"├── "`, `"└── "`, `"╭── "`, `"╰─╼ "`, `"└──╼➤ "`, `+--`, `|--`, `──┐`, `--+`, or `""`).
- **Column fill (`LINE_n_FILL`, `LINE_n_FILL_PAD`):** Replace the horizontal bridge between opposing columns with any single-cell Safe-Chrome character (`" "`, `─`, `━`, `═`, `┄`, `┈`, `-`, `.`, `·`, `=`, `_`).
- **Native block markers (`BLOCK_<ID>_MARKER`):** Replace or clear any block's leading native label/glyph (`"CPU "`, `"MEM "`, `"BAT "`, `"git:"`, `"» "`, `"▸ "`, `"• "`, or `""`).
- **Prompt mark (`MARK`, `MARK_ROOT`):** Replace `$` freely with `>`, `❯`, `➤`, `➜`, `─╼➤`, `=>`, `->`, or any nonempty Safe-Chrome string (`1..8` cells).

**Example 1 — Complete from-scratch preset with mixed delimiters and custom connector (`custom_arrows.conf`):**

Produces `[[dev]]─╼➤[~/app] ·························· (22:14)` on row 1 and `"└─╼➤ "` on row 2. Changing `(22:14)` to `[22:14]` or `─╼➤` to `-` requires editing only two keys:

```text
LINES=twoline
SYMBOL_MODE=unicode
LINE_1_LEFT=user,cwd
LINE_1_RIGHT=time
LINE_1_LEFT_JOIN=─╼➤
LINE_1_FILL=·
LINE_1_FILL_PAD=1
BLOCK_USER_OPEN=[[
BLOCK_USER_CLOSE=]]
BLOCK_USER_FG=#F8FAFC
BLOCK_USER_BG=#334155
BLOCK_USER_PAD=0
BLOCK_CWD_OPEN=[
BLOCK_CWD_CLOSE=]
BLOCK_CWD_FG=#F0F9FF
BLOCK_CWD_BG=#075985
BLOCK_CWD_DELIM_FG=#38BDF8
BLOCK_TIME_OPEN=(
BLOCK_TIME_CLOSE=)
TIME_FORMAT=hm
LINE_2_PREFIX=└─╼
LINE_2_LEFT=
MARK=➤
MARK_FG=SUCCESS
```

**Example 2 — Customize a native preset, preview, save, edit, and update safely:**

```bash
prompt_k presets
prompt_k preset system
prompt_k disable battery
prompt_k save work
# Edit "${XDG_CONFIG_HOME:-$HOME/.config}/prompt-k/presets/work.conf"
# e.g. set BLOCK_CWD_OPEN=[, BLOCK_CWD_CLOSE=], LINE_2_LEFT_JOIN=─╼➤
prompt_k preview work
prompt_k preset work
# Later session adjustment saved explicitly over the user-owned file:
prompt_k disable jobs
prompt_k save --force work
```

### Native OS symbol art, width policy, and color craft

**Elimination of external icon packs.** `prompt-k` ships and accepts **zero** external icon packs, zero Nerd Font mappings, zero Private Use Area (`U+E000`–`U+F8FF`, `U+F0000`+) codepoints, zero emoji glyphs, and zero font installation hooks. Every visual accent, arrow, divider, corner, border, and block marker is constructed strictly from native operating-system characters already present in standard Linux monospace fonts and pure ASCII.

**Deterministic single-cell width allowlist (verified under `C.UTF-8` via `wc -L`):**

| Group | Approved codepoints / ranges | Width contract | Primary prompt role |
| --- | --- | --- | --- |
| Printable ASCII | `U+0020`–`U+007E` | `1` cell everywhere (`C`, `POSIX`, `UTF-8`, TTY, `dumb`) | Universal baseline chrome, delimiters, arrows (`->`, `=>`), text labels (`CPU`, `MEM`, `BAT`, `git`, `ro`, `err`) |
| Box Drawing | `U+2500`–`U+257F` (`─━═│┃║┌┐└┘├┤┬┴┼╭╮╰╯╼╾┄┈`) | `1` cell on standard Linux `UTF-8` locales | Tree/frame line connectors (`┌──`, `├──`, `└──`, `╭──`, `╰──`), horizontal fills (`─`, `┄`, `═`), thin dividers (`│`) |
| Block Elements | `U+2580`–`U+259F` (`█▌▐▏▕▎▊░▒▓`) | `1` cell on standard Linux `UTF-8` locales | Flush colored-surface transitions, accent edge bars, shaded caps (`▌`, `▐`, `▏`, `▕`, `▓`, `▒`, `░`) |
| Curated Geometric Shapes (non-emoji) | `▸` (`U+25B8`), `◂` (`U+25C2`), `▹` (`U+25B9`), `◃` (`U+25C3`), `►` (`U+25BA`), `◄` (`U+25C4`), `◆` (`U+25C6`), `◇` (`U+25C7`), `●` (`U+25CF`), `○` (`U+25CB`), `◢`–`◥` (`U+25E2`–`U+25E5`) | `1` cell (explicitly excludes `U+25AA`, `U+25AB`, `U+25B6`, `U+25C0`, which carry Unicode `Emoji=Yes` risk) | Directional pointers, compact status markers, angled color transitions |
| Curated Arrows & Typographic Markers | `→` (`U+2192`), `←` (`U+2190`), `↑` (`U+2191`), `↓` (`U+2193`), `↔` (`U+2194`), `⇒` (`U+21D2`), `⇐` (`U+21D0`), `↳` (`U+21B3`), `↪` (`U+21AA`), `›` (`U+203A`), `‹` (`U+2039`), `»` (`U+00BB`), `«` (`U+00AB`), `·` (`U+00B7`), `•` (`U+2022`), `❯` (`U+276F`), `❮` (`U+276E`), `➤` (`U+27A4`), `➜` (`U+279C`), `✓` (`U+2713`), `✗` (`U+2717`), `×` (`U+00D7`), `±` (`U+00B1`) | `1` cell (zero variation selectors, zero emoji presentation) | Prompt marks (`❯`, `➤`, `➜`), block connectors (`─╼➤`, `→`, `›`), git/status markers (`»`, `✓`, `✗`, `•`) |

**Strict width and locale rules:**

1. Any chrome key containing codepoints outside this closed table (including PUA, emoji, combining marks `Mn`/`Mc`/`Me`, C0/C1 controls, format controls `Cf`, or East Asian Wide/Fullwidth `W`/`F`) is **rejected at config validation time**.
1. On terminals configured with East Asian Ambiguous-Width = Double (some CJK terminal profiles), box-drawing and geometric glyphs (`eaw=A`) can render two cells wide; operators on those terminals select `SYMBOL_MODE=ascii`, which guarantees strict `1`-cell ASCII everywhere.
1. For dynamic sensor strings (`cwd`, `git` branch, `venv`), if every character belongs to the verified `1`-cell set, exact column-fill math applies; if any unapproved or multi-cell character (such as CJK filenames or combining accents) appears on an upper row, exact fill is disabled for that row and left/right groups fall back cleanly to a single separating space so Readline never drifts.

**Automatic deterministic Unicode-to-ASCII downgrade table** (active when `SYMBOL_MODE=ascii`, non-UTF-8 locale such as `LC_ALL=C`/`LANG=POSIX`, or `TERM=dumb`):

| Native Unicode artwork | Deterministic ASCII equivalent | Role |
| --- | --- | --- |
| `┌──`, `╭──` | `+--` | Top line connector |
| `├──`, `│` | `\|--`, `\|` | Middle line connector / vertical divider |
| `└──`, `╰──` | `+--` | Bottom line connector |
| `──┤`, `──┐`, `──┘` | `--+` | Right line suffix |
| `─`, `━`, `═`, `┄`, `┈`, `╼`, `╾` | `-` | Horizontal bar / fill / connector stem |
| `─╼➤`, `──>`, `→`, `⇒` | `->` | Directional block connector |
| `❯`, `➤`, `➜`, `▸`, `►`, `›`, `»` | `>` | Prompt mark / right pointer / git marker |
| `❮`, `◂`, `◄`, `‹`, `«` | `<` | Left pointer |
| `▌`, `▐`, `▏`, `▕`, `▎`, `▊`, `█`, `░`, `▒`, `▓` | `\|` (or space in flush fill) | Surface edge / cap |
| `✓`, `✗`, `×` | `ok`, `err`, `x` | Status indicator |
| `·`, `•`, `◆`, `◇`, `●`, `○` | `.` or `*` | Compact separator / dot marker |

**Graphic design, proportion, and color craft:**

- **Visual hierarchy and proportion:** Keep structural chrome (`PREFIX`, `SUFFIX`, `FILL`, joins) low-contrast (`MUTED`), reserve one clear focal color for `cwd`, pair alert states (`ERROR`, `WARN`) with explicit text (`err:N`, `ro`, `#`), and leave command input on the terminal's native foreground/background. Use `PAD=1` for blocks with explicit backgrounds and `PAD=0` for bare or bracketed text so proportions remain clean at `80` columns.
- **Adjacent colored surfaces without PUA fonts (`JOIN_STYLE=surface`):** Compute transitions strictly **after** empty-block filtering and overflow shedding. For adjacent visible blocks `A` and `B`:
    1. When resolved `BG(A) != BG(B)`: paint the configured boundary glyph (`LINE_n_LEFT_JOIN`, such as flush `""`, `▌`, `▐`, `▸`, or `►` on the left; `""`, `▐`, `▌`, `◂`, or `◄` on the right) with `fg = BG(A), bg = BG(B)` on the left column and `fg = BG(B), bg = BG(A)` on the right column. Outer caps (`LINE_n_LEFT_CAP` / `LINE_n_RIGHT_CAP`, for example `▌`/`▐` or `▸`/`◂`) render on terminal `default` background and vanish when the column is empty.
    1. When resolved `BG(A) == BG(B)`: emit `LINE_n_<SIDE>_THIN_JOIN` (default `│` / `|`, or configurable `›` / `‹` / `·`) in `LINE_n_<SIDE>_JOIN_FG` on the shared background so identically colored neighbors stay visibly separated.
    1. **Typography precision note:** Flush color abutment (`JOIN=""`) and Unicode Block Elements (`▌`, `▐`, `▏`, `▕`) tile edge-to-edge without gaps across all standard Linux monospace fonts; geometric triangles (`▸`, `◂`) remain available as an explicit choice with the documented caveat that some fonts introduce hairline side bearings. In `ASCII` or 8/16-color foreground-only mode, `surface` transitions downgrade automatically to plain `>` / `<` or `|` separators.
- **Color model and light/dark terminal readability:** Accept semantic slots (`PRIMARY`..`WARN`), `default`, terminal-theme-following ANSI indices (`ansi:0`..`ansi:255`), and `#RRGGBB` truecolor.
    - Presets intended to adapt automatically to **both light and dark terminal themes** SHOULD use semantic slots or ANSI `ansi:0`..`ansi:15` with `BG=default`.
    - Presets using explicit `#RRGGBB` backgrounds (`blocks`) are self-contained across any terminal background because both `FG` and `BG` are controlled per block.
    - All illustrative pairs below exceed the [WCAG 4.5:1 contrast target](https://github.com/w3c/wcag/blob/main/guidelines/sc/20/contrast-minimum.html) (computed via sRGB relative luminance):

| Context | Role | Foreground | Background | Calculated contrast |
| --- | --- | --- | --- | --- |
| `blocks` (surface-independent) | Identity (`user`/`userhost`) | `#F8FAFC` | `#334155` | `9.90:1` |
| `blocks` (surface-independent) | Working directory (`cwd`) | `#F0F9FF` | `#075985` | `7.09:1` |
| `blocks` (surface-independent) | Git branch (`git`) | `#1A2E05` | `#BEF264` | `11.19:1` |
| `blocks` (surface-independent) | Time (`time`) | `#0F172A` | `#CBD5E1` | `12.02:1` |
| `blocks` (surface-independent) | Error (`exit_status`) | `#FEF2F2` | `#991B1B` | `7.60:1` |
| `system` on dark `#101419` | `time`, `cpu`/`memory`, `battery`, `user`, `host`, `cwd`, `git`, `mark`, `exit_status` | `#22D3EE`, `#5EEAD4`, `#A3E635`, `#F472B6`, `#FDE047`, `#FB923C`, `#E879F9`, `#4ADE80`, `#FDA4AF` | `#101419` | `6.98:1` – `14.02:1` |
| Light-terminal palette on `#FFFFFF` | `time`, `cpu`/`memory`, `battery`, `user`, `host`, `cwd`, `git`, `mark`, `exit_status` | `#0E7490`, `#0F766E`, `#3F6212`, `#BE185D`, `#A16207`, `#C2410C`, `#86198F`, `#15803D`, `#B91C1C` | `#FFFFFF` | `4.92:1` – `8.24:1` |

- **Color kill-switches and depth downgrade:** Respect `COLOR=false`, `THEME=none`, `THEME=0`, nonempty `NO_COLOR`, absent `TERM`, `TERM=dumb`, and disabled host palettes unconditionally before any block color override. Downgrade `#RRGGBB` cleanly to nearest 256-color index at `256` depth, to semantic foregrounds on `default` background at `8`/`16` depth (dropping filled backgrounds when contrast cannot be guaranteed), and to plain text when color is inactive. Wrap all nonprinting SGR sequences in `\[` and `\]` strictly in `ps1` mode, omit wrappers in `preview`, and emit SGR reset (`0m`) before every newline and before command input.

### Native presets and terminal cell fitting

All eight native presets ship as declarative files under `<bundle-root>/presets/<name>.conf`. Renaming the legacy `twoline` preset to `stacked` resolves its name collision with `LINES=twoline`, and shipping `framed` provides an immediate native replacement for retired `SHAPE=boxed`.

| Native preset | `LINES` | `SYMBOL_MODE` | Upper rows | Final row and mark |
| --- | --- | --- | --- | --- |
| `default` | `singleline` | `ascii` | None | `exit_status`, `container`, `chroot`, `ssh`, `userhost`, `cwd`, `readonly`, `git`, `venv`, `jobs` + `$` |
| `minimal` | `singleline` | `ascii` | None | `exit_status`, `cwd`, `git` + `$` |
| `compact` | `singleline` | `ascii` | None | `exit_status`, `ssh`, `cwd` (`basename`), `readonly`, `git` + `$` |
| `stacked` (was `twoline`) | `twoline` | `ascii` | Row 1 left (`+--` prefix): default context blocks | `+--$` |
| `framed` (replaces `boxed`) | `twoline` | `ascii` | Row 1 left (`+--` prefix, `--` join, `--+` suffix): bracketed context blocks | `+--$` |
| `ops` | `twoline` | `ascii` | Row 1 left (`+-` prefix, `-` join): `time`, `container`, `chroot`, `ssh`, `userhost`, `cwd`, `readonly`, `git`, `venv`, `jobs`, `exit_status` | `+->` |
| `blocks` | `twoline` | `auto` | Row 1 left (`user`, `cwd`, `git`) + right (`exit_status`, `time`) with contrasting colored surfaces (`JOIN_STYLE=surface`) | `➤` (ASCII `>`) |
| `system` | `threeline` | `auto` | Row 1 left grouped `[ time │ cpu │ memory │ battery ]`; Row 2 left (`user@host`, `cwd`, `git`) + `─` fill + right (`exit_status`) | `└── ❯` (ASCII `+-- >`) |

**Illustrative renders (Unicode mode and automatic ASCII downgrade):**

```text
blocks (Unicode / surface mode, 80 cols):
 dev ▸ ~/projects/webapp ▸ » main ▸                         ◂ ✗ 1 ◂ 22:14
➤ 

blocks (automatic ASCII fallback, 80 cols):
 dev > ~/projects/webapp > git:main >                     < err:1 < 22:14
> 

framed (ASCII native replacement for former SHAPE=boxed):
+--[dev@box]--[~/projects/webapp]--[git:main]--+
+--$ 

system (Unicode, 80 cols — expresses reference 2 row-1 group delimiters):
┌── [ 22:14 │ CPU 12% │ MEM 34% │ BAT 87% ]
├── dev@box  ~/projects/webapp  » main ──────────────────────────── [✗ 1]
└── ❯ 

system (automatic ASCII fallback, 80 cols):
+-- [ 22:14 | CPU 12% | MEM 34% | BAT 87% ]
|-- dev@box  ~/projects/webapp  git:main ------------------------ [err:1]
+-- > 
```

**Declarative native preset excerpt (`presets/system.conf`):**

```text
LINES=threeline
SYMBOL_MODE=auto
TIME_FORMAT=hm
LINE_1_PREFIX=┌── 
LINE_1_LEFT=time,cpu,memory,battery
LINE_1_LEFT_OPEN=[ 
LINE_1_LEFT_CLOSE= ]
LINE_1_LEFT_JOIN= │ 
LINE_2_PREFIX=├── 
LINE_2_LEFT=user,host,cwd,git
LINE_2_RIGHT=exit_status
LINE_2_FILL=─
LINE_2_FILL_PAD=1
LINE_2_LEFT_JOIN=  
BLOCK_USER_AFTER=@
BLOCK_USER_FG=PRIMARY
BLOCK_HOST_FG=SECONDARY
BLOCK_CWD_FG=ACCENT
BLOCK_GIT_MARKER=» 
BLOCK_EXIT_STATUS_OPEN=[
BLOCK_EXIT_STATUS_CLOSE=]
LINE_3_PREFIX=└── 
LINE_3_LEFT=
MARK=❯
MARK_FG=SUCCESS
```

**Declarative native preset excerpt (`presets/framed.conf`):**

```text
LINES=twoline
SYMBOL_MODE=ascii
LINE_1_PREFIX=+--
LINE_1_LEFT=exit_status,container,chroot,ssh,userhost,cwd,readonly,git,venv,jobs
LINE_1_LEFT_JOIN=--
LINE_1_SUFFIX=--+
BLOCK_DEFAULT_OPEN=[
BLOCK_DEFAULT_CLOSE=]
LINE_2_PREFIX=+--
LINE_2_LEFT=
MARK=$
```

**Terminal cell fitting and overflow shedding:**

1. Filter disabled, empty, and inapplicable blocks first; prepare unescaped plain content per visible block (`OPEN + PAD + MARKER + VALUE + PAD + CLOSE`).
1. Measure printable cell widths strictly via the verified 1-cell allowlist. For each upper row with valid positive `COLUMNS = W`, let `L` be the cell count of `PREFIX + LEFT_GROUP` and `R` be `RIGHT_GROUP + SUFFIX`. When both sides are visible, require `gap = W - L - R >= 1`. Example: for `W=80`, `L=38`, `R=7`, `gap = 35`; with `LINE_2_FILL=─` and `LINE_2_FILL_PAD=1`, emit `1` space + `33` `─` + `1` space so the right column begins at column `74` and ends cleanly at column `80` with zero trailing space.
1. Left-only upper rows emit no fill; right-only upper rows emit `W - R - len(PREFIX)` leading spaces after `PREFIX`. When both columns are empty, keep the declared newline and structural height (behavior of bare prefix tracked in `Q04`), suppress dangling caps, fill, and suffix, and never collapse `threeline`/`twoline` into `singleline`.
1. On overflow (`L + R + 1 > W` on an upper row, or final row exceeding `W` minus mark, trailing space, and minimum input reserve of `12` cells): (a) drop interior `PAD` and optional `MARKER` strings, (b) compact `cwd` toward `basename`, (c) shed Tier `3` blocks right-to-left (right column first, then left column), (d) shed Tier `2` blocks right-to-left. Recompute visible neighbors, joins, and cell counts after every step. Retain `exit_status`, root indicator, and `MARK` as long as they fit; at extreme widths (`W < 20`), emit a minimal safe mark (`$` or `#`) and space. Never split an ANSI escape or UTF-8 sequence.
1. Below `NARROW_THRESHOLD` when `ADAPTIVE_WIDTH=true`, proactively compact `cwd` to `basename` and skip Tier `3` sensor collection entirely; still enforce the no-overlap guard when `ADAPTIVE_WIDTH=false`. Unset or invalid `COLUMNS` disables right-edge fill and joins visible left and right groups with one single space. Never use ANSI cursor save/restore or absolute cursor positioning (`CSI s`/`u`/`G`).

### Linux system telemetry

Collect enabled, placed telemetry blocks once per prompt render using strictly pure-Bash file reads (`read`, `mapfile`) against fixed read-only Linux kernel interfaces—**zero command substitution (`$(...)`) and zero external forks**. Readings are point-in-time prompt snapshots; idle prompts perform zero polling.

| ID | Kernel interface and calculation | Boundary and caching behavior |
| --- | --- | --- |
| `time` | Pure Bash builtin `printf -v now '%(%H:%M:%S)T' -1` (or `%(%H:%M)T` when `TIME_FORMAT=hm`) | Reuses `pk_context.sh:429-432`. Zero forks. |
| `cpu` | First line (`cpu ...`) of `/proc/stat` via `read -r`: `busy = d(user + nice + system + irq + softirq)`, `total = busy + d(idle + iowait + steal)`; report rounded `100 * busy / total` across the interval since the previous prompt render | Do not double-count `guest`/`guest_nice`. First render establishes baseline and emits nothing (never `sleep`). Skip zero `total` or decreasing counter (`iowait` can decrease); reset baseline on read error, `disable`, or teardown. (`Q08` tracks `/proc/loadavg` as a stateless alternative.) |
| `memory` | Single pass `while IFS= read -r` over `/proc/meminfo` extracting `MemTotal` and `MemAvailable` in matching `kB` units; report rounded `100 * (total - available) / total` | Skip missing, non-numeric, mismatched-unit, or `total <= 0` values; clamp ratio to `0..100`; display genuine `0%`. |
| `battery` | Iterate `/sys/class/power_supply/*` with pure-Bash globbing and `read -r`: require `type == Battery`, exclude `scope == Device` (peripherals) and `present == 0`; read integer `capacity` (`0..100`) | Missing `present` means present. Format multiple system batteries in deterministic lexical device order separated by `/` (never average unequal packs). Cache valid reading in memory for a bounded `10`-second TTL via Bash `EPOCHSECONDS` (zero background timers) to shield against slow ACPI/EC sysfs latency; invalidate on `reload`/`disable`/`teardown`. |

**Verification test vectors:** `12` busy ticks + `88` idle ticks -> `12%`; `MemTotal=1000`, `MemAvailable=660` -> `34%`; system `BAT0=87` + peripheral `hidpp_battery_0` (`scope=Device`, `capacity=20`) -> `87%`; `BAT0=87` + `BAT1=45` -> `87%/45%`; desktop with zero system batteries -> block omitted cleanly with zero stray separator. References: Linux `proc_stat(5)`, `proc_meminfo(5)`, [sysfs power supply ABI](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-class-power), and [power_supply_core.c scope handling](https://github.com/torvalds/linux/blob/master/drivers/power/supply/power_supply_core.c).

## Alternatives considered and tradeoffs

### Reference research and component crosswalk

Eight upstream prompt and typography projects were inspected against primary sources on `2027-01-01` to ground component boundaries and avoid unnecessary complexity:

| Reference project | Inspected primary mechanism | Architectural decision for `prompt-k` |
| --- | --- | --- |
| [Tide](https://github.com/IlanCosman/tide/blob/main/functions/_tide_print_item.fish) & [height config](https://github.com/IlanCosman/tide/blob/main/functions/tide/configure/choices/lean/lean_prompt_height.fish) | `tide_left_prompt_items` / `tide_right_prompt_items`, `prompt_connection`, `left_prompt_frame`, and distinct `separator_same_color` vs. `separator_diff_color`. | Adopt row-height decoupling, ordered left/right lists, repeating column fill, and distinct same-background vs. differing-background neighbor joins. |
| [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts/blob/main/readme.md) & [license audit](https://github.com/ryanoasis/nerd-fonts/blob/main/license-audit.md) | Private Use Area glyph patching with varying glyph widths (`Mono` vs. proportional) and heterogeneous upstream font licenses. | **Evaluated and explicitly excluded.** Eliminates PUA width ambiguity, missing-glyph tofu boxes, external font dependencies, and third-party glyph license maintenance by restricting `prompt-k` strictly to OS-native Unicode and ASCII. |
| [Pure](https://github.com/sindresorhus/pure/blob/main/readme.md) | Selective SSH/root identity, clear minimal prompt mark, and color-independent readability. | Keep conditional SSH/root identity, clean input row, and text-paired error feedback. |
| [Hydro](https://github.com/jorgebucaran/hydro/blob/main/README.md) | Decouples symbols from color slots and compresses Git dirty/tracking markers into terse indicators. | Retain independent `OPT_GIT_*` modifiers and measure synchronous Bash latency before ever considering async workers. |
| [Starship](https://github.com/starship/starship/blob/main/docs/config/README.md#fill) & [right prompt](https://github.com/starship/starship/blob/main/docs/advanced-config/README.md#enable-right-prompt) | Declarative `$fill`, per-module `style`/`symbol`, named palettes, and separate upper-row fill vs. input-line right prompt. | Adopt upper-row repeating fill and declarative per-block styling; avoid fragile Bash Readline input-line right-prompt hacks. |
| [Spaceship](https://github.com/spaceship-prompt/spaceship-prompt/blob/master/docs/config/prompt.md#prompt-order) | Ordered section list with per-section `prefix`, `suffix`, and `color` decoupled from section logic. | Adopt ordered block ID lists (`LINE_n_LEFT`/`RIGHT`) with per-block `OPEN`/`CLOSE`/`MARKER`/`FG`/`BG`. |
| [Synth Shell](https://github.com/andresgongora/synth-shell/blob/master/.gitmodules) | Maintains the prompt as an independent modular repository consumable by a parent shell suite. | Preserve optional bundle interface and independent standalone/integrated release testing. |
| [Synth Shell Prompt](https://github.com/andresgongora/synth-shell-prompt/blob/master/synth-shell-prompt/synth-shell-prompt.sh) | `printSegment` pairs current and next segment backgrounds to color transition boundaries cleanly. | Apply neighbor-bg transition logic post-filtering in one encoder (`pk_render.sh`), using strictly OS-native block/pointer characters instead of PUA glyphs. |

**Component-to-precedent crosswalk:**

| `prompt-k` component | Upstream precedent |
| --- | --- |
| `LINES` (`singleline`/`twoline`/`threeline`) | Tide `lean_prompt_height` |
| `LINE_n_LEFT` / `LINE_n_RIGHT` | Tide `tide_{left,right}_prompt_items`; Spaceship `SPACESHIP_PROMPT_ORDER` |
| `LINE_n_PREFIX` / `LINE_n_SUFFIX` | Tide `left_prompt_frame` |
| `LINE_n_FILL` | Starship `$fill`; Tide `prompt_connection` |
| `LINE_n_<SIDE>_OPEN` / `CLOSE` | Commissioned reference 2 group brackets (`[ ... ]`) |
| `BLOCK_<ID>_OPEN` / `CLOSE` / `MARKER` | Spaceship per-section `PREFIX`/`SUFFIX`/`SYMBOL`; Starship module `format`/`symbol` |
| `LINE_n_<SIDE>_JOIN` / `THIN_JOIN` (`surface`) | Tide `separator_{same,diff}_color`; Synth Shell Prompt `printSegment` |
| `BLOCK_<ID>_FG` / `BG` / `DELIM_FG` | Starship per-module `style`; Synth Shell per-segment fg/bg config |

### Architecture and test-harness selection

Ratings use an ordinal `1` (poor) to `5` (best fit) engineering judgment before implementation. Required hard gates are portable declarative presets, Readline-safe editing, zero external icon/font dependencies, and independent `bashrc.d` operation.

**Engine architecture comparison:**

| Option | Fit | Maturity | Host safety | Efficiency | Maintenance | Native availability | Tradeoff |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Bare `PS1` + Bash builtins | 2 | 5 | 4 | 5 | 2 | 5 | Zero preset registry, validation, or width-aware columns. |
| Existing `prompt-k` unchanged | 2 | 3 | 4 | 4 | 3 | 5 | Lowest migration cost; cannot express 3 rows, right columns, backgrounds, or custom delimiters/connectors. |
| External Starship adapter (ISC) | 3 | 4 | 3 | 3 | 2 | 2 | Mature formatter, but introduces a compiled external binary, foreign TOML schema, and bridge lifecycle complexity. |
| **Extended single Bash engine (Selected)** | **5** | **3** | **4** | **4** | **4** | **5** | Reuses trust checks, parser, hooks, and pure-Bash sensors with zero external binaries; requires disciplined width and PTY tests. |

**Test harness selection (resolving missing `tests/` tree):**

| Option | Fit | Maturity | Host safety | Efficiency | Maintenance | Native availability | Tradeoff |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **Native Bash test runner + `script(1)` PTY (Selected)** | **5** | **4** | **5** | **5** | **4** | **5** | Zero third-party dependencies (`util-linux` `script(1)` is standard on Linux); runs directly in isolated subshells and real PTYs; needs small assertion helpers. |
| `bats-core` + `expect` | 4 | 5 | 4 | 4 | 4 | 2 | Rich TAP reporting and interactive expect scripting, but adds two third-party dependencies requiring explicit owner approval before adoption. |

Select the **native Bash runner (`tests/run_tests.sh`) + `script(1)` PTY fixtures** for Phase 0 so baseline and regression verification require zero external package installs. Revisit `bats-core` or `expect` only if interactive PTY edge cases exceed `script(1)` determinism and the owner explicitly approves adoption.

## Cross-cutting impacts, migration, and risks

### Cross-cutting impact assessment

| Dimension | Assessment | Summary and controlling mechanism |
| --- | --- | --- |
| **Security** | Assessed impact (mitigated) | Non-executing literal `KEY=value` parser, closed key/ID/charset allowlists, strict byte/cell length caps, non-symlink owner/`mode & 022 == 0` trust checks, C0/C1 stripping, and two-pass `promptvars` escaping prevent command injection and terminal escape spoofing. Zero network access or privilege escalation. |
| **Privacy** | Assessed impact (mitigated) | `prompt_k save` serializes only declarative visual/layout keys—never `PWD`, `USER`, `HOST`, `PS1`, environment variables, or sensor values. `OPT_USERHOST_SSH_ONLY` suppresses local identity on screen. |
| **Reliability** | Assessed impact (mitigated) | Atomic candidate validation before commit, atomic temp-file round-trip on `save`, guaranteed `MARK` retention at extreme widths, and clean fallback to `bashrc.d` default or prior `PS1` on failure. |
| **Performance** | Assessed impact (budgeted) | Pure-Bash `read`/`mapfile` telemetry, sensor deduplication, battery `10` s `EPOCHSECONDS` cache, and zero steady-state forks outside Git bound redraw latency; real-hardware p95 timings are verified at `M0`, `M3b`, and `M5`. |
| **Backward compatibility** | Assessed breaking change | Direct breaking cutover (`SHAPE` -> `LINES`, `PRESET=twoline` -> `stacked`, `FEAT_*` -> `BLOCK_*_ENABLED` / `OPT_*`, zero aliases) with explicit migration diagnostics and clean pair rollback. |
| **Observability** | Assessed improvement | `prompt_k status` and `prompt_k doctor` expose preset source, configured vs. effective height, `SYMBOL_MODE`, active fallback reasons, per-block states, trust modes, and single-render elapsed time. Zero background logs or telemetry export. |
| **Operational effort** | Assessed moderate | One-time operator config migration and bundle copy; zero third-party font or icon-pack installation or license upkeep. |
| **Cost** | `not-assessed` | Monetary cost and fleet-wide support effort are not applicable to a single-user MIT local Bash bundle; engineering effort is tracked qualitatively (`S`/`M`/`L`) in the phase table. |

### Performance budget

Baseline measurements on `prompt-k@35fec62` timed `_prompt_k_precmd` (before terminal painting) across three fresh Bash `5.2.37` sessions (`96` cols, `TERM=xterm-256color`, `C.UTF-8`, short path outside Git, synthetic container; `20` warmups discarded, `200` measured iterations via `EPOCHREALTIME`):

| Baseline preset (`35fec62`) | Median range | p95 range |
| --- | --- | --- |
| `minimal` | `4.246`–`4.269 ms` | `4.609`–`4.733 ms` |
| `default` | `7.011`–`7.092 ms` | `7.445`–`7.572 ms` |
| `ops` | `8.116`–`8.209 ms` | `8.619`–`8.719 ms` |

**Decision limits:** Reproduce paired baseline and candidate timings on the same host at `M0` and `M5`. Unchanged presets (`minimal`, `default`, `ops`) MUST keep median-of-3 p95 within `+20%` of paired baseline. `system` (with `time`, `cpu`, `memory`, `battery` warm) targets p95 `<= 15 ms` outside Git. Independently assert: `0` steady-state subprocesses outside Git, `0` file reads for disabled/unplaced sensors, `0` config disk reads on normal redraw, and at most `1` bounded `git --no-optional-locks` call inside repos (preserving `pk_context.sh:230-246`'s 2-call detached-head edge case only when both Git detail options are off, or improving it after measurement).

### Risk register

| Concern and likelihood | Impact | Control, trigger, and recovery | Proposed reviewer |
| --- | --- | --- | --- |
| Shell expansion or escape injection via dynamic text or preset keys · possible | Command execution or terminal corruption | Enforce closed key/charset/length allowlists at parse time; strip C0/C1 and two-pass escape `promptvars` in `pk_segments.sh`; keep prior valid state on failure. | Parser and security reviewer |
| Terminal font metrics, ambiguous EAW, or resize drift · likely | Line wrap or Readline cursor misalignment | Restrict chrome to verified 1-cell native allowlist; fall back sequentially on unapproved dynamic Unicode; offer `SYMBOL_MODE=ascii`; block release on any PTY wrap/cursor defect. | Terminal operator |
| Peer `PROMPT_COMMAND` hook ordering or host theme mutation · observed / possible | Missing `[err:N]`, duplicate hooks, or host palette side effects | Resolve scalar/array status capture at `M0` in real PTY loops; read host palette passively without calling `theme_apply` during preview/redraw. | `prompt-k` and `bashrc.d` maintainers |
| Slow ACPI/EC battery sysfs reads · possible | Noticeable prompt stall on laptops | Pure-Bash `read`, `10` s `EPOCHSECONDS` cache TTL, and latency diff with `battery` on vs. off; operator can run `prompt_k disable battery` immediately. | Provider maintainer |
| Sensitive host/user context saved or leaked · possible | Unintended disclosure in shared preset files | Serialize strictly layout/style keys in `save`; preserve `OPT_USERHOST_SSH_ONLY`; diagnostics never dump raw values. | Operator |
| Interrupted `save` or symlink clobber · possible | Corrupted or overwritten preset file | Atomic `0600` temp file in destination `0700` dir, round-trip validation before publish, `--force` required strictly for regular user-owned files, built-in names reserved. | Storage maintainer |
| Schema drift between built-ins and parser · low (mitigated) | Inconsistent behavior between native and user presets | All native presets live in `presets/*.conf` parsed by the identical reader; test suite loads all eight built-ins identically to custom files. | Project maintainer |

### Direct migration guide

This is a breaking release with **zero** legacy aliases, dual parsers, or automatic config rewrites. Retain the previous `prompt-k` bundle and `prompt.conf` pair until the new bundle passes verification in a separate test copy; never edit a live `$HOME/.bashrc` during migration trials. Automatic narrow-width collapse from multi-row to single-row is retired; declared `LINES` height is preserved across widths.

| Existing v1 input | New v2 input or action | Verification |
| --- | --- | --- |
| `SHAPE=inherit` | Remove the key. | Selected preset owns `LINES`. |
| `SHAPE=singleline` or `SHAPE=twoline` | Set `LINES=singleline` or `LINES=twoline` (or `LINES=threeline`). | Verify row count and projection in `prompt_k status` and `preview`. |
| `SHAPE=boxed` | Set `PRESET=framed` (or customize a copy of `framed`). | Confirm `2` rows, `+--` prefix, `--` join, `--+` suffix, and `+--$`. |
| `PRESET=twoline` | Set `PRESET=stacked`. | Eliminates ambiguity with `LINES=twoline`; confirms 2-row ASCII layout. |
| `SYMBOLS=ascii\|brackets\|plain` | Remove key; customize delimiters/joins in a preset file or choose `SYMBOL_MODE=ascii\|unicode\|auto`. | Confirm visual chrome renders as intended in `preview`. |
| `FEAT_<BLOCK_ID>=true\|false` | Use `BLOCK_<BLOCK_ID>_ENABLED=true\|false`. | Confirm toggle state in `prompt_k status`. |
| `FEAT_USERHOST_SSH_ONLY`, `FEAT_GIT_DIRTY`, `FEAT_GIT_AHEAD_BEHIND`, `FEAT_ROOT_MARK` | Use `OPT_USERHOST_SSH_ONLY`, `OPT_GIT_DIRTY`, `OPT_GIT_AHEAD_BEHIND`, `OPT_ROOT_MARK`. | Confirm modifier behavior in `status` and `preview`. |
| `prompt_k shape <val>` | Use `prompt_k lines <singleline\|twoline\|threeline>` or `prompt_k preset framed`. | Old `shape` subcommand returns status `2` with migration hint. |
| Full copy of old `prompt.conf.example` | Keep only intentional overrides in `prompt.conf`. | Switch between two presets and confirm their distinct defaults remain intact. |

**Failure and rollback boundary:** Any deprecated key (`SHAPE`, `SYMBOLS`, `FEAT_*`) or invalid value stops file load atomically with a targeted migration diagnostic naming the deprecated key and replacement. On first activation failure, standalone keeps prior `PS1` and `bashrc.d` falls back cleanly to its built-in default. Live `reload` failure keeps the prior compiled plan active. Roll back cleanly by restoring the preserved v1 bundle directory and v1 `prompt.conf` together; v2 custom presets in `$XDG_CONFIG_HOME/prompt-k/presets/` remain untouched user data.

### Phased delivery, deliverables, and milestones

Each phase starts strictly after its prerequisite gate closes. All phases enforce static checks (`bash -n`, `shellcheck`, `gitleaks`) and the committed `tests/run_tests.sh` suite. Effort estimates are relative (`S`: small, `M`: medium, `L`: large).

| Phase (Prereq · Effort) | Concrete deliverables | Definition of done and verification gate | Reversal boundary |
| --- | --- | --- | --- |
| **Phase 0** (Approved RFC · `S`) | `tests/run_tests.sh`, `tests/test_lifecycle.sh`, `tests/test_pty_hooks.sh`, baseline timing capture script | **M0:** Reproducible offline test harness committed; `R01`–`R03` & `R22` pass on baseline; scalar/dense/sparse `PROMPT_COMMAND` status-capture design proved in real `script(1)` PTYs; baseline p95 timings recorded. | Retain test suite; zero production runtime files changed. |
| **Phase 1** (`M0` · `M`) | Updated `prompt_k.sh` parser & schema validator, `lib/bash/pk_segments.sh` 16-ID registry, `lib/bash/pk_layout.sh` compiler, `tests/test_parser_layout.sh` | **M1:** `R04`, `R07`, `R12` (parsing), `R14` (isolation), `R15` (parser) pass; `userhost` mutual exclusion, length/charset caps, and closed `prompt.conf` vs. preset schemas verified. | Keep v1 compiler as release candidate. |
| **Phase 2** (`M1` · `L`) | Updated `lib/bash/pk_render.sh` (color slots/ANSI/hex, `surface` transitions, delimiter/connector styling, `\[...\]` safety) & `lib/bash/pk_composed.sh` (multi-row, 2-column cell fitter, shedding), `tests/test_render_fit.sh` | **M2:** `R05`, `R06`, `R08`, `R09`, `R15` (encoder), `R16` pass deterministic cell fixtures and interactive PTY wrap/resize trials; swapping `(cwd)` -> `[cwd]` and `──` -> `-` -> `─╼➤` verified. | Return to `M1` checkpoint; defer cutover. |
| **Phase 3a** (`M2` · `S`) | Native OS 1-cell Unicode allowlist table & deterministic ASCII downgrade mapper in `lib/bash/pk_render.sh`, `tests/test_native_symbols.sh` | **M3a:** `R10` passes across `UTF-8`, `LC_ALL=C`, `TERM=dumb`, and `SYMBOL_MODE=ascii`; zero PUA/emoji/external-icon codepaths; non-allowlisted chrome rejected fail-closed. | Revert symbol allowlist commit cleanly. |
| **Phase 3b** (`M3a` · `M`) | Pure-Bash `cpu`, `memory`, `battery` (with `10` s `EPOCHSECONDS` TTL) in `lib/bash/pk_context.sh`, synthetic sysfs/procfs fixtures `tests/test_telemetry.sh` | **M3b:** `R17`–`R20` pass with verified zero subprocesses outside Git, synthetic boundary vectors, and paired p95 timings within budget. | Isolate or disable failing provider and re-run `M3b`. |
| **Phase 4** (`M3b` · `M`) | Declarative `presets/{default,minimal,compact,stacked,framed,ops,blocks,system}.conf`, updated `lib/bash/prompt_k_cli.sh` (`presets`, `lines`, `save [--force]`, enhanced `status`/`doctor`), `tests/test_presets_save.sh` | **M4:** `R11`–`R15` pass both standalone and integrated modes, atomic `save` / `save --force`, reserved-name protection, symlink refusal, race tests, and isolated `preview`. | Discard test fixtures; user preset dir untouched. |
| **Phase 5** (`M4` · `S`) | Updated `prompt.conf.example`, `README.md`, migration diagnostics, full regression & operator PTY checklist `tests/test_migration_e2e.sh` | **M5:** `R01`–`R22` pass end-to-end (`bash -n`, `shellcheck`, `gitleaks`, `doc-creator --check-markdown`, `tests/run_tests.sh`), including rollback drill and operator terminal validation across dark/light themes, `UTF-8`, `ASCII`, and `NO_COLOR`. | Restore preserved v1 bundle + `prompt.conf` pair; host default stays intact. |

**Retirement:** Switch `bashrc.d` to `PROMPT_STYLE=default` or `distro`, or remove the standalone `init.sh` opt-in from `$HOME/.bashrc`, open a fresh shell, verify zero `prompt-k` hooks remain, and remove the bundle directory. User files in `$XDG_CONFIG_HOME/prompt-k/presets/` remain user-owned data removed only on explicit operator action.

## Open questions, review feedback, and disposition

| ID | Question or design decision | State | Resolution or owner input required |
| --- | --- | --- | --- |
| `D01` | Eliminate external icon packs / Nerd Fonts and use strictly OS-native characters, box drawing, arrows, and ASCII art? | `resolved` | Explicitly instructed by requester in revision mission: zero external icon integration; native OS glyphs and ASCII art only. |
| `D02` | Must all block delimiters, group delimiters, connectors, line connectors, fill, and mark be freely replaceable? | `resolved` | Explicitly instructed by requester: every delimiter (`(block)` -> `[block]`) and connector (`──` -> `-` -> `─╼➤`) is mutable declarative data. |
| `D03` | Replace `shape` with `lines` (`singleline`, `twoline`, `threeline`) and decouple framing? | `resolved` | Explicitly commissioned in item 2; `framed` ships as native 2-row preset replacing `boxed`. |
| `D04` | Keep `prompt-k` and `bashrc.d` bidirectionally independent and optional? | `resolved` | Explicitly commissioned; zero `bashrc.d` source modifications required. |
| `Q01` | Confirm restricting right columns strictly to upper rows (no right-aligned block on the final input row, including `singleline`)? | `open` | Proposed: yes (protects Readline cursor sync without fragile escape hacks). Owner confirmation required. |
| `Q02` | Should session CLI include `prompt_k set <KEY> <value>` (reusing the strict validator) in addition to editing saved `.conf` files? | `open` | Proposed: omit in v2.0 to keep minimal scope (item 11), or include if live delimiter/connector tweaking from the CLI is desired before `save`. |
| `Q03` | Confirm `prompt_k save --force <name>` for atomic updates of user-owned presets (vs. interactive overwrite prompt)? | `open` | Proposed: non-interactive `--force` flag (scriptable, explicit, zero stdin blocking) while keeping built-in names reserved. |
| `Q04` | When an upper row has zero visible blocks (for example all row-1 sensors disabled or absent), keep the bare line prefix (`┌──`) or collapse that row's chrome while preserving or omitting the blank row? | `open` | Proposed: omit dangling row chrome (`┌──`) when an upper row has zero visible blocks so no stray empty frame bar appears; confirm whether to suppress the blank line itself or keep fixed height. |
| `Q05` | Should `exit_status` optionally display a success glyph (`✓` / `ok` as in reference 2) and should `MARK` optionally switch to `ERROR` color on nonzero `$?`? | `open` | Proposed: default off (`exit_status` appears only on nonzero `$?`, matching baseline); optional boolean controls (`OPT_EXIT_SHOW_OK`, `OPT_MARK_ERROR_COLOR`) can be added if confirmed. |
| `Q06` | Should `cwd` support splitting path segments with thin dividers (`~ › src › app` as in reference 1), or stay single-string `PATH_STYLE`? | `open` | Proposed: keep single-string `PATH_STYLE` (`full`, `short`, `basename`) in v2.0 for minimal scope; confirm if segment-split formatting is required. |
| `Q07` | Confirm renaming legacy preset `twoline` to `stacked` (avoiding collision with `LINES=twoline`) and adding native `framed`? | `open` | Proposed: `stacked` + `framed`. Owner may specify a preferred name before Phase 4. |
| `Q08` | Keep `cpu` as inter-prompt `/proc/stat` busy `%` (blank on very first shell prompt) or offer/substitute stateless 1-minute `/proc/loadavg`? | `open` | Proposed: keep `/proc/stat` busy `%` (matches `%` reading in reference 2); confirm if `/proc/loadavg` is preferred. |
| `Q09` | Resolve scalar `PROMPT_COMMAND` status capture vs. peer context refresh order at M0? | `open` | Blocking technical gate at M0: prove two-hook capture+render vs. single-hook ordering in real PTY tests with `direnv`/`zoxide`-like peers before locking `prompt_k.sh`. |

**Disposition:** `draft` — no formal approval has been recorded. Implementation, release, and host installation remain unauthorized until the repository owner resolves blocking open questions (`Q01`–`Q09`) and records an explicit disposition (`accepted`, `rejected`, or `deferred`) with date, scope, and downstream handoff target.

## Baseline evidence appendix

### Inspected codebase baseline

Verified against `prompt-k@35fec62` (architecture draft commit `1739008`) and `bashrc.d@5e488bb`. Paths are relative to their owning repository.

| Verified source evidence | Architectural implication |
| --- | --- |
| `prompt-k/README.md:15-19,31-38,173-215` and `prompt-k/prompt.conf.example:1-83` | Establish Bash `5.2+`, strict printable ASCII, `5` presets, `12`-subcommand session CLI, and strict `25`-key non-executing `KEY=value` contract. |
| `prompt-k/init.sh:25-91` and `prompt-k/prompt_k.sh:177-194,376-435,455-560,628-724` | Both standalone and integrated entry paths share trust checks, config loading, and hooks; baseline publishes `PROMPT_K_CONFIG` before recompilation and appends `_prompt_k_precmd` last. |
| `bashrc.d/loader.sh:61-124`, `bashrc.d/lib/safe_source.sh:69-106`, `bashrc.d/modules/prompt.sh:43-140,156-168` | Host validates `custom.d/prompt/prompt_k/prompt_k.sh`, supports fallback `stat` checks for nested bundle files (`presets/*.conf`), and restores built-in `default` or `distro` cleanly on failure or teardown with zero `bashrc.d` edits. |
| `prompt-k/lib/bash/pk_composed.sh:24-101,210-291,455-517` and `pk_layout.sh:24-33,102-130,249-284` | Built-in presets live in code; `boxed` emits identical single newline to `twoline`; narrow mode forces `singleline`; segment order and separators are hardcoded. |
| `prompt-k/lib/bash/pk_segments.sh:24-37,50-79,152-183,252-266` and `pk_context.sh:230-246,308-316,383-432` | Context already collects separate `user`, `host`, and builtin `time`, while `pk_segments.sh` bundles `userhost` and hardcodes brackets and prompt mark. |
| `prompt-k/lib/bash/pk_render.sh:195-231,250-319,325-412` and `prompt_k_cli.sh:24-42,548-595,644-667` | Single-slot foreground rendering with no background/transition encoder; `pk_render_resolve_palette` invokes host `theme_apply` for explicit host themes; CLI toggles mix blocks and modifiers. |

### Reproduced baseline behavior

Observed in private byte-verified copies under Bash `5.2.37` with disposable `$HOME`, `--noprofile --norc`, pseudo-terminal loops, synthetic container context, and bounded Git discovery (results apply strictly to the tested fixtures):

| Baseline probe | Observed result |
| --- | --- |
| Standalone, host `default` without bundle, host missing bundle, and host with bundle across scalar and indexed `PROMPT_COMMAND` | All `8` matrix cases passed; repeated activation attached one hook; host run without `theme` module used standalone palette and restored `distro`. |
| Toggle Git, preview another preset, disable/re-enable engine, switch styles | Git left/rejoined active sensor set; `preview` left `PS1` untouched; disable/teardown restored prior `PS1` and peer hooks. |
| Native presets at `96` cols; `boxed` at `59` vs. `60` cols | `default`/`minimal`/`compact` rendered 1 row; `twoline`/`ops` rendered 2 rows; `boxed` collapsed from 2 rows at `60` cols to 1 row at `59` cols. |
| Unknown key on reload/bundle, `NO_COLOR=1`, non-interactive sourcing | Reload returned `1` preserving active state; host fell back to `default`; `NO_COLOR` suppressed ANSI; non-interactive exited `0` silently. |
| `false` in real PTY loop with prior scalar vs. array `PROMPT_COMMAND` peer | Scalar peer hook masked `[err:1]` despite next command observing `$? = 1`; indexed array peer preserved `[err:1]`. Basis for M0 hook-order gate (`R03`, `Q09`). |
| Bash `${#str}` vs. GNU `wc -L` under `C.UTF-8` | `a` (`1`/`1`), `界` (`1`/`2`), `e` + combining acute (`2`/`1`); all curated native OS box-drawing/block/arrow allowlist glyphs verified `wc -L = 1` under `C.UTF-8`. |
