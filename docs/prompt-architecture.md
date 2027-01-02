---
title: "Technical RFC for prompt-k presets and terminal layout"
description: >-
  This proposal defines how an interactive Bash prompt can compose reusable layouts from independently styled information blocks. It covers standalone use, optional shell integration, input safety, terminal width, color transitions, icon selection and system readings. It compares existing prompt designs, identifies constraints observed in the current implementation and specifies how to migrate older settings. Requirements, examples and acceptance checks connect each design decision to a staged development plan and a recovery path.
topics:
  - "bash"
  - "prompt-layout"
  - "terminal-rendering"
  - "presets"
  - "readline"
  - "shell-integration"
  - "system-metrics"
use_when:
  - "Reviewing the architecture of configurable terminal prompt layouts."
  - "Planning implementation, migration and acceptance tests for interactive Bash prompts."
  - "Checking the boundary between a prompt engine and an optional shell host."
not_for:
  - "Looking up commands available in the current release."
  - "Installing shell startup files, fonts or third-party prompt engines."
---

# Technical RFC for prompt-k presets and terminal layout

**Specification ID:** `TECHNICAL-RFC@core`.

## Review and recommendation

**PK-RFC-001** · `draft` · 2027-01-01 · Internal. Codex prepared this analysis for the repository owner, operators and maintainers of `prompt-k` and `bashrc.d`. Review this file by requirement ID in the project discussion or commissioning conversation. Review stays open until the repository owner explicitly decides the proposal and addresses blocking objections. No implementation or deployment has been approved.

**Recommendation.** Keep one Bash engine. A preset describes the rows, the ordered blocks on each side and their appearance. A block supplies information. The renderer draws the boundaries between the blocks that actually appear. The final symbol marks where Readline takes over. This allows a change of colors, a missing battery or a hidden Git block without a second layout engine.

The requester selected these constraints during review. Only upper rows may have a right column. The native three-row preset shows system information, context and then input, with other arrangements available to custom presets. CPU, memory and battery belong in the first delivery when available. Presets are editable data with an explicit save-as operation. The release switches directly to `lines` with a migration guide.

- [Evidence and goals](#evidence-and-goals)
- [Requirements and acceptance](#requirements-and-acceptance)
- [Operating model](#operating-model)
- [Preset contract](#preset-contract)
- [Rendering and visual design](#rendering-and-visual-design)
- [System readings](#system-readings)
- [Research and tradeoffs](#research-and-tradeoffs)
- [Impacts and safeguards](#impacts-and-safeguards)
- [Migration and delivery](#migration-and-delivery)
- [Review record](#review-record)

## Evidence and goals

### What exists

The baseline is `prompt-k` at `35fec62` and `bashrc.d` at `5e488bb`. Paths in this table are relative to the named repository. The remaining design sections describe a proposal. The new settings and commands do not work in these revisions.

| Evidence | Implication |
| --- | --- |
| `prompt-k/README.md:15–19,31–59,173–214` and `prompt.conf.example:1–83` describe Bash 5.2+, five built-ins, ASCII, a session CLI and a strict configuration file. | This changes the public contract. Preserve the working entry points, existing names of presets and color controls. |
| `prompt-k/init.sh:25–91` and `prompt_k.sh:177–193,376–434,520–560,628–724` handle trust, mode selection, the previous prompt and hooks. | Both activation paths can feed the same configuration and rendering pipeline. Only standalone currently reads the user-level `prompt.conf`. |
| `bashrc.d/loader.sh:86–124` and `modules/prompt.sh:43–140,156–168` check a named style, call its render hook and tear it down on a switch. | The host already accepts the bundle and can supply its own prompt on failure. No host source change is required for discovery. |
| `prompt-k/lib/bash/pk_composed.sh:24–101,210–291,455–517` and `pk_layout.sh:102–130,249–284` fix the order, wrapping and separators in code. | `boxed` emits the same one newline as `twoline`. The visible difference belongs to decoration. Narrow mode currently forces a single row. |
| `prompt-k/lib/bash/pk_segments.sh:24–37,50–79,152–183,252–266` and `pk_context.sh:308–316,383–432` already separate identity data but present one `userhost` block. | Expose `user` and `host` from the same reading. Move brackets and the final mark out of information formatting. |
| `prompt-k/lib/bash/pk_render.sh:195–231,250–319,325–412` encodes a semantic color per token. `prompt_k_cli.sh:24–42,548–595,644–667` maps toggles and checks preset names. | Resolve foreground and background separately. Derive CLI validation and help from the same registries used by the compiler. |

### Reproduced behavior

The checks used Bash 5.2.37, private copies verified byte for byte, a disposable home, no startup profiles, a pseudo-terminal and the host's `theme,prompt` modules for the main integration matrix. A separate run omitted `theme`. The work directory was outside Git. The shell had a synthetic container value and a bounded Git discovery path. The results apply to those fixtures. Other terminals, job-control setups and host modules require separate validation.

| Probe | Observed on the baseline |
| --- | --- |
| Standalone, host default without a bundle, host selecting a missing bundle, host with the bundle. Repeat each with scalar and indexed `PROMPT_COMMAND`. | All eight cases passed. Standalone honored the user preset. Integrated mode honored the bundle preset. Repeated activation kept one hook. Default and distro recovery worked. The separate host run without `theme` used the built-in palette and restored the distro prompt. |
| Disable and re-enable Git, preview another preset, disable and re-enable the engine, change styles. | Git left and rejoined the requested sensor set. Preview preserved `PS1`. Deactivation restored the previous prompt and peer hooks in the tested cases. |
| Five native presets at 96 columns, then `boxed` at 59 and 60 columns. | `default`, `minimal` and `compact` used one row. `twoline` and `ops` used two. `boxed` changed from one row at 59 to two at 60. |
| Unknown `LINES` key in a reload or in a host bundle, `NO_COLOR` and noninteractive loading. | Reload returned 1 and preserved the active state. The host recovered to its default. Color suppression and quiet noninteractive loading passed. |
| Run `false` in a real prompt loop with a prior `:` command. | With a scalar hook the error badge disappeared despite the next command seeing status 1. With an indexed peer or no peer, `[err:1]` appeared. Directly testing the hook alone missed the difference. |
| Compare Bash character counts with GNU `wc -L` under `C.UTF-8`. | ASCII `a` measured 1/1, `界` measured 1/2 and `e` plus a combining acute accent measured 2/1. Character counts cannot guarantee a screen column. |

### Scope and goals

Success means an operator can save a working preset, change one block, preview it, use it in either mode and recover the original prompt without modifying shell startup files. A missing provider leaves no separator. Input remains editable at the correct cursor position. Idle rendering performs no polling, background updates, network requests or automatic writes.

Keep Linux and interactive GNU Bash 5.2+ as the target. Exclude executable extensions, a general template language, timers, animations, an interactive editor, font installation, right-side editing hooks and new sensors beyond the three requested. The screenshots guide grouping, proportions, icon use and color. Their window chrome, glow, clock update behavior and command-duration display are outside scope.

## Requirements and acceptance

All requirements below are mandatory for the proposed release. **P0** protects the usable shell and data. **P1** delivers the requested presentation and control. Each requirement ID doubles as a test case ID. The artifact column names the responsible unit under `prompt-k` unless explicitly marked as a host test. Library basenames refer to `lib/bash/`. **All proposed checks are unrun** until implemented. Baseline observations above establish regression cases only.

| ID | Priority | Required outcome and reason | Owner and artifact | Acceptance test | Gate |
| --- | --- | --- | --- | --- | --- |
| R01 | P0 | Run independently of the host for bare Bash users. | Entry · `init.sh` | With no host symbols or files, activate twice, see one hook, then restore the original prompt. | M0, M5 |
| R02 | P0 | Keep the host usable without the optional engine. | Host contract · `modules/prompt.sh` | Select default, missing, invalid and valid bundles. Switch back to distro. Check warnings, output and peer hooks. | M0, M5 |
| R03 | P0 | Preserve command status and caller state across the lifecycle. | Lifecycle · `prompt_k.sh` | Run `false`, a success and a nonzero exit in scalar and array prompt loops. Check the badge, next status, peer order and teardown. | M0, M5 |
| R04 | P1 | Select exactly one, two or three logical rows independently of decoration. | Compiler · `pk_layout.sh` | Each valid selection yields zero, one or two intentional newlines at sufficient width. Reject all other values. | M1 |
| R05 | P1 | Allow ordered left and right lists on each upper row for edge alignment. | Compiler · `pk_layout.sh` | Permute two blocks on each side of both upper rows. Verify order and the last visible cell at 80 and 120 columns. | M2 |
| R06 | P0 | Keep a single, editable final row. | Encoder · `pk_render.sh` | Reject final right lists. Type, wrap, recall, insert, resize and erase long commands with exactly one trailing mark. | M2, M5 |
| R07 | P1 | Address each information block by a stable ID for placement and toggling. | Registry · `pk_segments.sh` | Move each ID across legal positions. Reject invalid and repeated IDs. Toggle one without moving its neighbors. | M1 |
| R08 | P1 | Style one block without changing any other block. | Styles · `pk_render.sh` | Change only `cwd` foreground, background, padding, icon and paired delimiters. Only its own span and touching transitions may change. | M2 |
| R09 | P1 | Connect only visible neighbors to avoid stray decoration. | Composer · `pk_composed.sh` | Hide the middle, first, last and all blocks. Check joins, caps, line prefixes, column fill and resets. | M2 |
| R10 | P1 | Allow interchangeable icon sets with a readable fallback. | Glyph mapping · `pk_render.sh` | Exchange two maps, omit one symbol and repeat in a non-UTF locale. Preserve labels and values. | M3 |
| R11 | P1 | Supply usable presets at all heights. | Presets · `pk_composed.sh` | Check the five current names plus `blocks` and `system`, including the three-row convention and a custom rearrangement. | M4 |
| R12 | P1 | Let operators author a preset from scratch using data only. | Reader · `prompt_k.sh` | Load the minimal example in both modes. Move a block by editing two lists and reload. | M1, M4 |
| R13 | P0 | Persist a reusable copy only on explicit request. | Storage · `prompt_k.sh` | Round-trip a modified native preset. Fail on collision, symlink, interruption or concurrent creation without changing an existing file. | M4 |
| R14 | P0 | Keep preview and failed loads isolated from the active prompt. | Session · `prompt_k_cli.sh` | Compare state, hooks, host palette, CPU baseline and files before and after preview or malformed input. | M1, M4 |
| R15 | P0 | Treat visual settings and changing text as inert data. | Parser and encoder · `prompt_k.sh`, `pk_render.sh` | Test control bytes, prompt escapes, quotes, literal dollar signs and shell-like path text with `promptvars` on and off. No expansion or cursor control may escape. | M2, M4 |
| R16 | P0 | Keep output readable when space or color is limited. | Width and fallback · `pk_layout.sh`, `pk_render.sh` | Test widths 20, 40, 59, 60, 80, 120, unset and invalid. Repeat with color disabled, wide text and combining marks. | M2, M5 |
| R17 | P1 | Show sampled CPU activity when measurable. | Provider · `pk_context.sh` | Verify first sample, known deltas, zero interval, counter decrease and re-enable. | M3 |
| R18 | P1 | Show estimated memory use when available. | Provider · `pk_context.sh` | Verify known units, zero usage, missing keys and invalid totals. | M3 |
| R19 | P1 | Show battery charge when reported. | Provider · `pk_context.sh` | Test no battery, unplug, 0%, 100%, multiple batteries and a peripheral. | M3 |
| R20 | P0 | Bound per-prompt work to protect interaction speed. | Execution · `pk_composed.sh` | Count reads and subprocesses, then compare warm latency against the performance budget. | M3, M5 |
| R21 | P0 | Make the breaking change diagnosable and reversible. | CLI, `README.md` and `prompt.conf.example` | Run the migration cases below, exercise an old file, then restore the matching old bundle and settings. | M5 |

## Operating model

### Independence and ownership

`bashrc.d` chooses a **style**. Only the selected `prompt_k` style interprets a **preset**. The host never needs to understand rows, icon sets, sensors or user presets. Operators choose one activation path per shell.

```text
Bare interactive Bash                   bashrc.d
        |                                  |
     init.sh                        modules/prompt.sh
        |                           /                \
        |                    default / distro    trusted bundle
        |                         |                   |
  prompt_k_enable             host PS1        prompt_style_render
        |                                             |
        +-----------------> prompt_k.sh <-------------+
                                 |
               settings -> validated plan
                                 |
       requested data -> visible blocks -> measured rows
                                 |
                      encoding -> PS1 -> Readline
```

| Mode | Contract on entry | Failure and release |
| --- | --- | --- |
| Standalone | Source `init.sh` explicitly in interactive Bash. It checks the local tree and invokes `prompt_k_enable`. No host imports, globals or sibling searches required. | Failed activation leaves the prior shell usable. `prompt_k off` restores the saved prompt. |
| Host alone | Keep `PROMPT_STYLE=default` or `distro`. The engine may be absent. | An explicitly selected missing, unsafe or ambiguous style warns and falls back to the built-in default. |
| Integrated | Keep `custom.d/prompt/prompt_k/prompt_k.sh`, `PROMPT_STYLE=prompt_k` and the host's `safe_source_check`. Source passively. `prompt_style_render` starts the engine. | On switch, `prompt_style_teardown` releases the hook and CLI. The host chooses the next style. A failed render returns failure to the host. |
| Noninteractive | Both startup paths return quietly. | No new prompt, hook, file or background activity. |

Select the mode at the entry point. The mere presence of a function such as `theme_get` cannot establish host ownership. A second activation of the same owner is idempotent. If both paths are configured, require a clean release before a different owner takes over. Do not stack hooks or overwrite an unrelated style adapter.

### Data and control flow

The following responsibilities fit the existing files. They are logical boundaries within one process. There is no service, plugin loader or per-block shell script.

| Owner | Receives | Produces and owns | Failure boundary |
| --- | --- | --- | --- |
| `prompt_k.sh` | Entry mode, trusted paths, literal files and session changes | Candidate settings, committed revision, prior `PS1`, hook ownership and explicit save | Reject before activating. Keep the previous valid revision on reload failure. |
| `lib/bash/prompt_k_cli.sh` | Arguments and current session | Validated requests, existing help, status, doctor and preview | Return 2 for usage, 1 for operational failure, 0 for success. Diagnostics go to standard error. Never exit the caller. |
| `lib/bash/pk_composed.sh` | Candidate settings and preset definitions | One resolved preset, execution plan reference and one frame per prompt | Publish complete frames only. Preview uses disposable state. |
| `lib/bash/pk_layout.sh` | Registered IDs, row lists, enabled flags and available width | Ordered positions, unique required readings, width allocation and overflow decisions | Reject invalid topology. Reduce visible detail only for the current frame. |
| `lib/bash/pk_context.sh` | Requested readings and captured command status | Typed values or absence, plus one previous CPU sample per active shell | A failed optional reading removes its own value. No terminal formatting here. |
| `lib/bash/pk_segments.sh` | Registry, sanitized values and detail switches | Visible plain text, semantic role and icon key per ID | Empty or inapplicable data emits no block. |
| `lib/bash/pk_render.sh` | Measured visible neighbors, style and terminal capabilities | Decorated spans, fill, validated SGR and final `PS1` or preview bytes | Drop unsafe or unsupported presentation. Preserve readable input. |

1. **Activate or reload.** Verify origin and parse all inputs. Resolve the selected preset and validate the entire candidate. Compile placement and the union of enabled dependencies. Build a trial frame and commit settings, plan and ownership together. Today `prompt_k.sh:422–432,670–690` publishes settings before recompiling. Extend atomicity through the first render.
1. **Before a command line.** Capture the previous exit status before other work. Read each requested provider once. Format, filter, measure, fit, recompute adjacency, encode, then assign `PS1` once. Return the incoming status. Keep raw text separate from internal instructions even when it contains colons or equals signs.
1. **Change or resize.** A settings change rebuilds the plan. A width change recomputes fit even if it stays above the old threshold. A change to color capability re-resolves styling. No preset parsing on a normal redraw. Preview shares the pipeline but never publishes its trial plan or sensor state.
1. **Release.** Disable removes only the engine hook. Teardown also releases session ownership, cached readings and the CLI. Preserve other functions, traps, shell options, file descriptors, working directory, umask and arguments. Never install a global `DEBUG` or resize trap.

**Status contract.** In `prompt_k.sh:454–478,520–531` the hook currently runs last and captures whatever status it receives. For a scalar command, place the status-preserving hook before the intact peer string. Preserve the peer string verbatim on release. For arrays, preserve peer order and support sparse arrays. Recheck in the actual Bash prompt loop, including a peer that changes context. Running first can observe context before a peer refreshes it. If that affects correctness, resolve capture and late rendering separately at M0. Never parse arbitrary shell syntax or discard another owner's hook.

## Preset contract

### Vocabulary and identity

| Component | Responsibility | Cardinality and rule |
| --- | --- | --- |
| Preset | Named snapshot of layout, visual defaults and display options | One active selection. A saved copy is independent of later edits to its source. |
| Line | Ordered row with a prefix, optional upper suffix and column fill | `singleline`, `twoline` or `threeline`. The last row is always editable. |
| Column | Ordered list anchored to a screen edge | Left on every row, optional right on upper rows. List order is visual left to right on both sides. Empty lists are legal. |
| Block | Display one registered kind of information | Zero or one placement per ID across the preset. Move the ID instead of copying its definition. |
| Delimiters | Enclose the content of one block | Independent opening and closing text such as `[[` and `]]`. They follow the block. |
| Block connector | Separate two currently visible neighbors | A column default with an optional outgoing override on the left neighbor. An override applies only if its original successor remains adjacent. No trailing connector. |
| Line connector | Relate adjacent rows visually | A row prefix such as `┌──`, `├──`, `│` or `└──`. No cursor motion. |
| Column connector | Use the remaining width between the two sides | Spaces or a repeating character on the same upper row. Independent of block connectors. |
| Prompt mark | Identify the start of command input | Exactly once after the final left list, followed by one ordinary space. It has its own style and root policy. |

Use one closed registry. The ID selects a known formatter and its required data. The occurrence in a list gives its position. This leaves a single meaning for `disable time`. A custom name identifies a preset, never a function to execute. Additional instances of one ID are outside the minimum design.

| IDs | Visibility or data rule |
| --- | --- |
| `user`, `host`, `userhost` | Project one identity reading. `userhost` joins the available parts with `@` only when both exist. Place `user` and `host` separately for two colors. Preserve the SSH/root visibility restriction for all identity variants when selected. |
| `cwd`, `readonly` | Respect path style and maximum length. Show the read-only indicator only when applicable. |
| `git` | Branch or detached reference when present. Dirty and upstream details modify this block. |
| `exit_status`, `jobs` | Show nonzero exit status and a positive job count. Keep a textual error code. |
| `venv`, `ssh`, `chroot`, `container` | Show only the detected environment. |
| `time`, `cpu`, `memory`, `battery` | Prompt-time clock and available system readings. |

Keep `userhost_ssh_only`, `git_dirty`, `git_ahead_behind`, `root_mark`, `color` and `adaptive_width` as controls. They cannot occupy a block position. The internal `prompt_mark` represents the required final symbol. Shared dependencies survive while any enabled consumer needs them. Hiding `ssh` may still leave an SSH check for identity filtering.

### Storage and lifecycle

Keep native definitions in `pk_composed.sh`. Use the existing literal `KEY=value` grammar. Keep the installation's `prompt.conf` and the standalone override at `$XDG_CONFIG_HOME/prompt-k/prompt.conf`. An unset, empty or relative XDG base resolves to `$HOME/.config` with a valid absolute home. Both modes may explicitly select a user preset in `$XDG_CONFIG_HOME/prompt-k/presets/<name>.conf`. Integrated mode still skips the standalone override. This shared data directory avoids writing into the bundle or depending on a host installation.

1. Resolve the name from defaults, bundle selection, standalone selection when applicable and explicit session selection, in that order. Choose exactly one built-in or one named file. A missing explicit choice is an error.
1. Resolve values from engine defaults, the selected preset, explicit bundle settings, standalone settings when applicable and session edits, lowest priority first. Keep `prompt.conf` sparse. Copying all the old feature defaults into it would mask deliberate preset choices.
1. Selecting a different preset clears prior per-preset session edits. `reload` clears session changes only upon success. Global on/off state and terminal restrictions remain outside saved display data. `preview name` evaluates that candidate against the same applicable settings without committing it.
1. `prompt_k save <name>` creates one independent copy of the effective configured preset before width reductions, environmental suppression or live readings. Preserve hidden placements, theme references, map selection and explicit edits. A copy freezes positions and visual choices. Referenced palettes and maps still resolve by name. Never serialize `PS1`, collected values, the working directory, environment, machine identity, hook text or host palette contents. A saved name selects nothing automatically.

Use the existing lowercase name convention `^[a-z0-9][a-z0-9_]*$`, maximum 64 characters. Reserve built-in names. Accept no path components, imports, includes or parent references. Check ownership, containment, real directories and regular files. Create private directories at `0700` and files at `0600`. Write only on save, to a unique private file in the destination directory. Validate a round trip, then publish atomically with no replacement, even if two shells race. Clean up only the writer's own temporary file. Existing names fail without modification. Edit a saved file directly or save under a new name.

### Settings and examples

These are proposed data contracts. Read UTF-8 with LF, split on the first `=`, preserve literal values and accept whole-line `#` comments. Reject invalid bytes, BOM, NUL, CR, controls, duplicate or unknown keys and malformed values before mutation. Use a closed schema for each kind of file. Only preset files declare `LINE_` and `BLOCK_` families. `prompt.conf` retains selectors, shared controls and the height override. Validate user text as data at load and after composition. Never `source` or `eval` configuration, map entries or sensor values. `LINES` is a map key only. Bash manages the separate shell variables `LINES` and `COLUMNS`.

| Key family | Values and defaults |
| --- | --- |
| `PRESET` | Selector in `prompt.conf` only, default `default`. A preset file contains no recursive selector or activation switch. |
| `LINES` | Required in a custom file. Omit in `prompt.conf` to keep the preset height. Exactly the three named heights above. |
| `LINE_n_LEFT`, `LINE_n_RIGHT` | Comma-separated IDs without spaces. Empty by default in a new file. Row numbers run from 1 to the selected height. Reject any final right key, unknown row, empty list member or duplicate placement. |
| `LINE_n_PREFIX`, `LINE_n_SUFFIX`, `LINE_n_FILL` | Empty prefix, empty upper suffix and space fill by default. The suffix and fill belong only to upper rows. A fill is one supported cell. |
| `LINE_n_LEFT_JOIN`, `LINE_n_RIGHT_JOIN` | One space by default. Allow literal text such as `->`, an empty join or the reserved `powerline` transition. The right variant requires an upper row. |
| `LINE_n_FG`, `LINE_n_BG` | Foreground and background of row decorations and ordinary connectors. Default to `MUTED` and the terminal background. Adjacent backgrounds control wedge transitions. |
| `BLOCK_ID_OPEN`, `BLOCK_ID_CLOSE`, `BLOCK_ID_PAD`, `BLOCK_ID_AFTER` | Substitute the uppercase ID. Empty delimiters and zero padding by default for new files. Padding is 0 or 1 space per side. An omitted outgoing join uses the column default. An explicit empty join touches the next block. |
| `BLOCK_ID_FG`, `BLOCK_ID_BG`, `BLOCK_ID_ICON` | Default semantic foreground, terminal background and selected map entry. Colors accept a semantic slot (`PRIMARY`, `SECONDARY`, `ACCENT`, `MUTED`, `CONTEXT`, `ERROR`, `SUCCESS`, `WARN`), `default` or `#RRGGBB`. A literal icon overrides the map. Empty suppresses that icon. |
| `MARK`, `MARK_FG`, `MARK_BG` | Nonempty literal mark, default `$` with `PRIMARY` on terminal background. `FEAT_ROOT_MARK=true` retains the distinctive `#` and error role for a privileged session. |
| `ICON_SET` | `ascii` by default, `unicode` or a named user map. A built-in preset may explicitly choose Unicode. |
| `FEAT_ID` | Boolean (`true` or `false`) per placed ID. New files enable listed blocks unless explicitly disabled. Existing feature modifiers, path options, `SYMBOLS`, theme and width controls retain their separate roles. |

In this table `n` is a decimal row number and `ID` is the exact uppercase registry key, including internal underscores. Parse complete known key names. A legacy `SYMBOLS` profile may supply preset punctuation defaults, with explicit fields taking precedence. It never changes block order. Placeholders in key families are documentation only.

A complete small preset from scratch can consist of the following file. Its left group might read `[[dev]]->(~/app)`. A clock sits at the right edge. The mark occupies the next line.

```text
LINES=twoline
LINE_1_LEFT=user,cwd
LINE_1_RIGHT=time
LINE_1_LEFT_JOIN=->
LINE_1_FILL=.
BLOCK_USER_OPEN=[[
BLOCK_USER_CLOSE=]]
BLOCK_CWD_OPEN=(
BLOCK_CWD_CLOSE=)
BLOCK_CWD_FG=#F0F9FF
BLOCK_CWD_BG=#075985
LINE_2_LEFT=
MARK=>
```

The proposed commands below copy the native system preset with the battery hidden.

```text
prompt_k preset system
prompt_k disable battery
prompt_k save work
prompt_k preview work
prompt_k preset work
```

Edit `work.conf` and preview the file again before activating it. To persist selection, set `PRESET=work` in the applicable `prompt.conf`. Setting the name is distinct from saving its definition. No preset mutation, toggle or preview writes a file implicitly.

**Session semantics.** `prompt_k enable <id>` and `prompt_k disable <id>` change visibility in place. Repeating a request has the same effect. For a known ID without a placement, `disable` is already satisfied. An attempt to enable an unplaced ID returns a placement diagnostic and status 2. Preserve dormant placements in native presets for their existing toggles. Enabling a placed block allows it to appear when its data exists. Status distinguishes unplaced, disabled, unavailable, width-hidden and visible. `on` and `off` still govern the entire engine.

**Changing height.** `prompt_k lines <height>` and an explicit height override in `prompt.conf` use one deterministic projection. Keep the original placement when heights match. Otherwise traverse rows from top to bottom, left then right, retaining disabled IDs. For one row put the ordered list before the mark. For two put it at upper left. For three partition it stably into system readings and remaining context on the first two left lists. Reserve the final row for the mark in these generated layouts. Retain block style, clear positional decorations that no longer fit and report the projection. Re-selecting the source restores its authored positions. A custom file's own `LINES` declares its topology directly and never triggers this projection.

## Rendering and visual design

### Native compositions

Every built-in uses the same data model and can be saved. Keep `default` as the initial choice. The first five retain their existing normal-width behavior unless a user changes it. The last two translate the supplied references into terminal constraints. The table shows normally enabled groups. Conditional blocks disappear when empty.

| Name | Height | Upper rows | Final left group and mark |
| --- | --- | --- | --- |
| `default` | 1 | None | Error, context, identity, path, read-only, Git, environment, jobs and `$` |
| `minimal` | 1 | None | Error, path, Git and `$` |
| `compact` | 1 | None | Error, SSH, basename, read-only, Git and `$` |
| `twoline` | 2 | Default information in a framed left list | `+--$` |
| `ops` | 2 | Time, environment, SSH, identity, path, read-only, Git, jobs and error, with bracket separators | `+->` |
| `blocks` | 2 | Left `user,cwd,git` and right `exit_status,time` with mirrored backgrounds | `➤` |
| `system` | 3 | First `time,cpu,memory,battery`. Second `user,host,cwd,git` with `exit_status` on the right. | Only `❯` and a space |

The following examples are illustrative terminal text. The renderer adds one space after the mark for the cursor. Reference 1 (`blocks-02-style.png`) motivates the opposing edges and adjacent colored surfaces. Reference 2 (`three-lines-style.png`) motivates the separate information, context and input rows. The samples substitute portable symbols for font-specific dividers.

```text
 dev > ~/projects/webapp > main                          < err:1 < 22:14
➤

┌── [22:14]  [CPU 12%]  [MEM 34%]  [BAT 87%]
├── dev@box  ~/projects/webapp  main ─────────────────────────── [err:1]
└── ❯
```

To reproduce the grouping, this excerpt gives the structural values of `system`. Explicit slot colors and any disabled placements stay in the native definition.

```text
LINES=threeline
LINE_1_PREFIX=┌──
LINE_1_LEFT=time,cpu,memory,battery
LINE_2_PREFIX=├──
LINE_2_LEFT=user,host,cwd,git
BLOCK_USER_AFTER=@
LINE_2_RIGHT=exit_status
LINE_2_FILL=─
LINE_3_PREFIX=└──
LINE_3_LEFT=
ICON_SET=unicode
MARK=❯
```

The native `system` preset uses `BLOCK_USER_AFTER=@` between separately colored identity fields. The general adjacency rule emits this join only when `host` is still its next neighbor. If either side is absent, revert to normal spacing between remaining fields. The native frame is optional in a saved copy. For `blocks`, set `LINE_1_LEFT_JOIN=powerline`, `LINE_1_RIGHT_JOIN=powerline` and one cell of block padding. Each column chooses the orientation of the transition. To place context on the last row, put `cwd` in `LINE_3_LEFT` and remove it from row two. The mark stays last. Three-row system information is a preset convention.

### Fit in terminal cells

1. Filter disabled, missing and inapplicable values. Prepare unescaped visible content first. A block consists of opening delimiter, left padding, optional icon and spacing, value, right padding and closing delimiter. Count only printable cells, including all separators and caps.
1. For an upper row let `W` be a valid positive terminal width. Let `L` include the prefix and decorated left side, and `R` the decorated right side and suffix. With both sides present, `gap = W - L - R` must be at least one. For `W=80`, `L=32` and `R=12`, insert 36 cells. The right side begins at column 69 and ends at 80. There is no trailing space.
1. Left only uses no fill. Right only uses leading spaces after any prefix. With both lists absent, keep the requested newline and structural prefix but remove dangling caps, fill and suffix. A blank upper row never silently turns into another height. The final row has no fill. Reserve the mark, its following space and room for input.
1. On overflow, drop decorative padding and icons, shorten the path with its basename preserved where possible, then remove optional rightmost information starting on the right. Recompute neighbors and width after each removal. Retain error code and root marker as long as they fit. At extreme widths use a safe short mark. Empty lists must never suppress it. Never truncate an ANSI sequence or leave a partial glyph. Restore the full configuration when space returns.
1. Keep `ADAPTIVE_WIDTH` and `NARROW_THRESHOLD` for early reduction. Below the configured threshold, the adaptive policy can start with the basename and omit secondary readings before collection. Turning that policy off still requires a no-overlap check. Missing or invalid `COLUMNS` disables padding and places the two groups consecutively with one space. It never drives unbounded allocation.

The fast path counts printable ASCII and approved single-cell artwork. Resolve approved single-cell glyphs by the selected font and locale profile. Reject zero-width or multi-cell fills. For unknown width in dynamic text, disable exact fill and use the same sequential fallback. If the row cannot be bounded, reduce optional information and use a safe abbreviated path. A long command may still wrap normally. Never equate Bash string length with display width. GNU `wc -L` is a test oracle for simple cases. It cannot verify a terminal font. Test the last physical column, resize, wide CJK, combining marks and wrapped input in a real terminal. Upper-row alignment is guaranteed only for measured content and verified terminal behavior. Do not move the cursor with save/restore sequences.

### Color and shape

Foreground and background belong to each block. Style its padding and delimiters on the same background. Use one cell of interior padding for filled blocks, zero for compact text. Use restrained neutral separators and one accent for the working directory. Reserve alert colors for a state also named in text. Keep ordinary command input on the terminal's own colors.

| Role in `blocks` | Foreground | Background | Calculated contrast |
| --- | --- | --- | --- |
| Identity | `#F8FAFC` | `#334155` | 9.90∶1 |
| Working directory | `#F0F9FF` | `#075985` | 7.09∶1 |
| Branch | `#1A2E05` | `#BEF264` | 11.19∶1 |
| Time | `#0F172A` | `#CBD5E1` | 12.02∶1 |

For `system` on a dark `#101419` reference surface, use cyan `#22D3EE` for time, mint `#5EEAD4` for readings, green `#A3E635` for battery, pink `#F472B6` for user, yellow `#FDE047` for host, orange `#FB923C` for path, violet `#E879F9` for Git, green `#4ADE80` for the mark and rose `#FDA4AF` for errors. The lowest calculated ratio there is 6.98∶1. These example sRGB pairs use [relative luminance](https://github.com/w3c/wcag/blob/main/guidelines/terms/20/relative-luminance.html) and [contrast ratio](https://github.com/w3c/wcag/blob/main/guidelines/terms/20/contrast-ratio.html). Use the [4.5∶1 text guideline](https://github.com/w3c/wcag/blob/main/guidelines/sc/20/contrast-minimum.html) as a design target. A remapped palette, unknown background or font still needs visual testing.

**Adjacent surfaces.** Compute transitions only after filtering and fitting. For visible blocks A and B in visual order, a right-pointing wedge uses foreground A's background and background B's background. A left-pointing wedge reverses those roles. At equal resolved backgrounds use a thin divider or a space. End the left group with an outward tip on terminal background and start the right group with its mirror. Suppress both tips on empty groups. If either color is unknown or unsupported, use a normal text separator. A missing middle block changes one boundary, never leaves two.

Prefer explicit block colors over preset defaults and semantic theme slots. Respect `COLOR=false`, `THEME=none`, `THEME=0`, nonempty `NO_COLOR`, absent `TERM`, `TERM=dumb` and a disabled host palette before any color override. Use validated truecolor where supported, a reviewed indexed approximation at 256 colors and readable semantic foregrounds on terminal background at 8 or 16 colors. Drop backgrounds when the pair becomes indistinguishable. Only the encoder produces terminal controls. Wrap nonprinting SGR in `\[` and `\]` for `PS1`, omit these wrappers in preview and reset color before each newline and before input.

### Icon sets

Provide complete ASCII names and symbols for the registry, a conservative Unicode set, and an opt-in mapping for a user-provided Nerd Font Mono. Keep ordinary identity and path text free of automatic icon prefixes in the ASCII set. A named map at `$XDG_CONFIG_HOME/prompt-k/icons/<name>.conf` uses the same name, trust and literal grammar as presets. Recognize `ICON_<ID>`, `JOIN_LEFT` and `JOIN_RIGHT` for the respective block and the two opposing column transitions. A custom map can supply another open icon set without changes to layout or data providers.

A map may define `ICON_GIT=⑂` or a verified single-cell glyph. Treat the set as a finite mapping. Never load font binaries, look up glyphs over the network or parse the upstream catalog on redraw. A selected but invalid file fails validation. For a missing entry or untrusted width, fall back per symbol to a readable Unicode alternative where safe, then ASCII. Use `CPU`, `MEM`, `BAT`, `git`, `>`, `<`, `+--` and `-` as examples. Non-UTF locales and dumb terminals force ASCII decoration. Disabled color alone need not remove usable glyphs.

A UTF-8 locale cannot prove that a font contains a glyph. Select private-use symbols only by explicit map choice and preview. If boxes or overlap occur, select `ascii`. Keep upstream font and glyph licenses separate. Require provenance and redistribution review for any mapping shipped with the project. No font distribution or external package adoption is part of this proposal.

## System readings

Use fixed, read-only Linux interfaces and Bash builtins. Collect only enabled, placed readings once per visible prompt. Values represent the kernel view available to the shell, which can differ from container limits. The clock and percentages are snapshots. Waiting at the prompt never starts another sample.

| ID | Source and definition | Missing or boundary behavior |
| --- | --- | --- |
| `time` | Reuse `pk_context.sh:429–432` and its builtin clock. | Keep the current time format. Examples shorten it for readability. |
| `cpu` | From the aggregate `cpu` line of `/proc/stat`, sum deltas of user, nice, system, IRQ and soft IRQ as busy. Total adds idle, I/O wait and steal. Show `100 × busy / total` over the interval between consecutive valid prompt readings. | Do not add guest counters again. First sample establishes the baseline without a number. Skip a zero total, reset on decreasing counters, failed reads, disable or teardown. Never sleep to obtain another sample. |
| `memory` | Read `MemTotal` and `MemAvailable` once from `/proc/meminfo` in matching units. Show `100 × (total − available) / total`. | Skip missing, malformed or inconsistent values, including a nonpositive total. Keep a genuine 0%. |
| `battery` | Under `/sys/class/power_supply` consider entries of type `Battery`, excluding `scope=Device` and `present=0`. Read each eligible `capacity` as an integer from 0 to 100. | A missing `present` means present. Omit invalid or vanished devices. Show multiple valid percentages in stable device-name order within the same block, separated by `/`. Do not average unequal batteries. |

Round computed ratios to the nearest whole percent. Validate numeric fields and bounds before arithmetic. A missing reading removes its own label, delimiters and connectors. Preview may use an isolated copy of the sample state but must never advance the live CPU interval. Reuse Linux `proc_stat(5)` and `proc_meminfo(5)` definitions, the [power supply ABI](https://github.com/torvalds/linux/blob/master/Documentation/ABI/testing/sysfs-class-power) and the kernel's [device scope distinction](https://github.com/torvalds/linux/blob/master/drivers/power/supply/power_supply_core.c). I/O wait can decrease. Treat that interval as unavailable.

**Test vectors.** A delta of 12 busy ticks and 88 idle ticks yields 12%. Memory with 660 available out of 1,000 yields 34%. A system battery at 87 and a peripheral at 20 yield only 87%. Without a battery the native first row closes after memory. A fresh shell may initially show only the clock and memory. These are expected results for future fixtures.

## Research and tradeoffs

### Lessons from the eight references

The comparison uses upstream documentation and source excerpts reviewed on 2027-01-01. Branch links may change. The evidence supports specific design patterns. Performance in Bash and redistribution rights require separate verification.

| Primary source | Observed pattern | Decision for this design |
| --- | --- | --- |
| [Tide item printer](https://github.com/IlanCosman/tide/blob/main/functions/_tide_print_item.fish) and [height selection](https://github.com/IlanCosman/tide/blob/main/functions/tide/configure/choices/lean/lean_prompt_height.fish) | Distinguishes equal backgrounds, opposite sides and prompt height. | Treat joins as relationships between visible surfaces. Keep height independent of the frame. |
| [Nerd Fonts](https://github.com/ryanoasis/nerd-fonts/blob/master/readme.md), [width options](https://github.com/ryanoasis/nerd-fonts/wiki/ScriptOptions) and [license audit](https://github.com/ryanoasis/nerd-fonts/blob/master/license-audit.md) | Glyph sources, widths and licensing differ across sets. | Use semantic keys, test Mono glyphs and retain a complete ASCII route. |
| [Pure](https://github.com/sindresorhus/pure/blob/main/readme.md) | Selective identity, exit feedback on the mark and asynchronous Git checks reduce distraction. | Preserve conditional identity and a clear mark. Always allow a readable error code without color. |
| [Hydro](https://github.com/jorgebucaran/hydro/blob/main/README.md) | Separates symbols from colors and compresses Git state into small indicators. | Keep optional detail switches. Measure synchronous work before considering any worker. |
| [Starship fill](https://github.com/starship/starship/blob/main/docs/config/README.md#fill) and [right prompt](https://github.com/starship/starship/blob/main/docs/advanced-config/README.md#enable-right-prompt) | Upper-row fill and an input-side prompt are different mechanisms. Bash input-side support requires extra integration. | Use cell fill on upper rows only. Leave line editing to Readline. |
| [Spaceship prompt order](https://github.com/spaceship-prompt/spaceship-prompt/blob/master/docs/config/prompt.md#prompt-order) | A list selects and orders known sections including user, host and directory. | Give each column a list of registered IDs. Keep presentation out of the list. |
| [Synth Shell component list](https://github.com/andresgongora/synth-shell/blob/master/.gitmodules) | The prompt is a separately maintained component of a larger shell suite. | Preserve the existing optional bundle interface and independent release tests. |
| [Synth Shell Prompt segment formatting](https://github.com/andresgongora/synth-shell-prompt/blob/master/synth-shell-prompt/synth-shell-prompt.sh) | `printSegment` uses the current and next backgrounds when coloring a separator. | Apply the same adjacency principle after filtering. Keep all terminal encoding in one owner. |

### Selection

The required capabilities are portable presets, a safe editing line and independent host operation. Treat these as hard gates. Among feasible options favor simpler maintenance, lower steady-state work and fewer dependencies. The ordinal ratings below are engineering judgments from the inspected contracts and baseline before implementation. There is no weighted total or cross-project benchmark.

| Option | Fit | Maturity | Host safety | Efficiency | Maintenance | Native availability | Tradeoff |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Bare `PS1` and Bash builtins | 2 | 5 | 4 | 5 | 2 | 5 | Native primitives lack a preset registry and layout validation. |
| Existing `prompt-k` unchanged | 2 | 3 | 4 | 4 | 3 | 5 | Lowest migration cost. Cannot express custom columns, backgrounds or three rows. |
| External Starship adapter, [ISC](https://github.com/starship/starship/blob/main/install/macos_packages/pkg_resources/English.lproj/license.html) | 3 | 4 | 3 | 3 | 2 | 2 | Gains a mature formatter but adds an executable, a different configuration model and a bridge to the existing lifecycle. |
| Extend the existing Bash plan | 5 | 3 | 4 | 4 | 4 | 5 | Reuses activation, parsing and providers. Requires explicit width and transition tests. |

Scale runs from 1 (poor) to 5 (best fit). Native and first-party options require no new external license. A renderer per preset would make each demo easy but duplicate filtering, escaping, measurement and teardown tests. Choose one plan and encoder. If full arbitrary-Unicode alignment or right-side editing becomes mandatory, reassess the dependency and maintenance tradeoff using measured cases. Neither extension is a premise of this release.

## Impacts and safeguards

### Performance budget

Warm measurements cover `_prompt_k_precmd` including prompt construction, before terminal output. Each of three fresh interactive sessions used 96 columns, `TERM=xterm-256color`, `C.UTF-8`, a short path outside Git and the same simulated container. For each preset in table order, discard 20 warmups, time 200 calls with `EPOCHREALTIME` and take sorted observations 100 and 190. Ranges below span the three runs. The wall clock and scheduler introduce noise. These numbers exclude startup, terminal painting, Git work and the proposed system providers.

| Current preset | Median range | 95th percentile range |
| --- | --- | --- |
| `minimal` | 4.246–4.269 ms | 4.609–4.733 ms |
| `default` | 7.011–7.092 ms | 7.445–7.572 ms |
| `ops` | 8.116–8.209 ms | 8.619–8.719 ms |

**Proposed decision limits.** Repeat baseline and candidate on the same machine. For unchanged presets require the median of three p95 values to stay within 20% of the paired baseline. For `system` target p95 at or below 15 ms outside Git on the reference setup. Treat these as review targets until M0 reproduces the baseline. Measure cold activation, ordinary repositories, a detached head and large worktrees separately. Never hide a latency regression by dropping required information.

Require zero steady-state subprocesses outside Git with unchanged terminal capabilities, zero reads for disabled unshared providers, no per-render configuration I/O and no persistent sample history beyond the latest CPU counters. Interrogate terminal capabilities at activation or capability change. Verify counts independently of timings. The ordinary Git path uses one local status request. `pk_context.sh:230–246` can use both `symbolic-ref` and `rev-parse` for a detached head when both detail switches are off. Preserve that bounded exception or improve it after measurement. A process count does not bound Git latency.

### Risk register

Likelihood is a qualitative engineering estimate. The owner column specifies proposed review responsibility. Actual assignments remain with the repository owner. No external service, secret or runtime credential is needed.

| Concern and likelihood | Impact | Control, trigger and recovery | Proposed reviewer |
| --- | --- | --- | --- |
| Shell expansion or invalid visual input · possible | Misleading or unsafe prompt | Reject unsafe files and control bytes. Sanitize values before measuring. Encode literal text at the final Bash boundary for both `promptvars` states. On validation failure keep the old state. | Parser and security reviewer |
| Font, locale or resize variation · likely | Wrap or cursor drift | Test measured widths and repeated refreshes. Use plain separators and sequential output for unknown widths. Any input corruption blocks release. | Terminal operator |
| Peer hooks, style ownership or host theme mutation · observed or possible | Wrong status, double updates or host-wide visual changes | Test actual prompt loops and live switches. Read host slots without calling `theme_apply` during preview or redraw. Treat an explicit host theme change as a separate user action. If isolation cannot be proven, keep the old bundle. | Both maintainers |
| Changing Linux data or slow sysfs reads · possible | Stale information or delayed typing | Drop invalid samples, test hot removal and slow devices. Compare enabled and disabled latency. Disable a costly block explicitly while investigating. | Provider maintainer |
| Sensitive context on screen or in saved data · possible | Disclosure through screenshots or shared files | Preserve identity suppression and use synthetic examples. Save settings only. Diagnostics report source, key, block and reason without dumping values. | Operator |
| Interrupted write or incompatible configuration · possible | Lost customization or failed activation | No replacement on save. Test interrupted publication, invalid keys, old startup settings and recovery from a preserved pair. | Storage maintainer |
| Duplicated defaults and optional asset upkeep · likely without review | Higher support and upgrade cost | Keep one registry and one preset schema. Review icon licenses and mappings before shipping and when upstream changes. Retain the ASCII path independently. | Project maintainer |

Use existing `status`, `doctor` and `preview` for inspection. Expose configured and effective height, source of the selected preset, active icon set and specific fallback reason. No background logging or telemetry. The main costs are parser, rendering and regression work, operator migration, terminal testing and maintaining icon maps. Deployment remains a user-owned bundle. Monetary cost, field latency and cross-terminal fidelity are `not-assessed`. Measure before release. Recheck after Bash, Readline, font or host changes.

## Migration and delivery

### Direct migration guide

This is a breaking release. Keep the old engine and its unmodified configuration together until the replacement passes acceptance. Prepare a separate copy of the settings, verify both initialization paths and replace the pair as a unit. Do not edit the live startup file during migration tests. A user with no shape settings can keep the existing preset name. At narrow widths the new fit policy retains the requested height. The baseline's automatic collapse to one row is retired.

| Existing input | New input or action | Verification |
| --- | --- | --- |
| `SHAPE=inherit` | Remove the key. | The selected preset owns the height. |
| `SHAPE=singleline` or `SHAPE=twoline` | Use `LINES=singleline` or `LINES=twoline`. | Verify the generated order if changing the preset's native height. |
| `SHAPE=boxed` | Select a two-line preset with the explicit frame below. | Confirm one newline, matching separators and closing edge. |
| `prompt_k shape singleline` or `prompt_k shape twoline` | Use `prompt_k lines singleline` or `prompt_k lines twoline`. | Check `status` and `preview`. For a third row use `prompt_k lines threeline`. |
| `prompt_k shape boxed` | Select a personal framed preset by name. | The word `boxed` is never a height. |
| `PRESET=twoline` | Keep as written. | A preset name and a height are independent fields. |
| A full copy of `prompt.conf.example` | Leave only intentional overrides, preserving deliberate feature restrictions. | Select two different presets and confirm their intended visibility and path styles. |

A replacement for the former frame can start from this complete personal preset. Add any other desired IDs to the first list in the original order. Set corresponding delimiters explicitly if they differ. Use `PRESET=framed` to select a file named `framed.conf`.

```text
LINES=twoline
LINE_1_LEFT=userhost,cwd,git
LINE_1_PREFIX=+--
LINE_1_LEFT_JOIN=--
LINE_1_SUFFIX=--+
BLOCK_USERHOST_OPEN=[
BLOCK_USERHOST_CLOSE=]
BLOCK_CWD_OPEN=[
BLOCK_CWD_CLOSE=]
BLOCK_GIT_OPEN=[
BLOCK_GIT_CLOSE=]
LINE_2_PREFIX=+--
MARK=$
```

No alias, dual parser or automatic rewrite ships. An old key or height in a file must stop that load with a migration diagnostic. An old CLI spelling returns usage status 2. On the first failed activation keep standalone input usable or let the host fall back. A failed live reload preserves the prior valid plan. Restore both the old engine and its matching files to roll back. The old engine cannot interpret a new preset. Preserve custom files separately.

### Phases and milestones

Each phase starts only after its stated prerequisites. The order keeps a usable baseline at each checkpoint. Publish the changed vocabulary and schema together only after the final gate. Internal development checkpoints do not create a compatibility period.

| Phase and prerequisite | Work and deliverable | Exit milestone and decision | Reversal |
| --- | --- | --- | --- |
| 0 · Approved development scope | Freeze the two revisions. Reproduce the mode matrix and timing baseline. Test scalar and array status capture in real prompt loops and confirm host theme boundaries. | **M0** · R01–R03 have repeatable fixtures and an agreed status contract. Owners review the performance limits. | Keep the current build and test evidence. |
| 1 · M0 | Define one registry, separate appearance from information, compile lists, migrate built-in definitions and validate the new grammar in isolation. | **M1** · R04, R07, R12 and R14 pass component checks. Reject malformed plans before publication. | Keep the current compiler as the released version. |
| 2 · M1 | Implement measured row composition, safe literal encoding, joins, fill, foregrounds, backgrounds and final input. | **M2** · R05, R06, R08, R09, R15 and R16 pass deterministic fixtures and interactive resize trials. | Return to the verified M1 checkpoint and defer cutover. |
| 3 · M2 | Add icon maps and the three opt-in readings. Exercise missing sensors and narrow displays. | **M3** · R10 and R17–R20 pass with collected timing, I/O and fallback evidence. | Isolate the failing provider or glyph and repeat the gate. |
| 4 · M3 | Complete native presets, save-as, custom selection, preview, reload, help, status and diagnostics. | **M4** · R11–R15 pass both modes, concurrent saves, interrupted writes and read-back tests. | Discard only test fixtures. Leave user files untouched. |
| 5 · M4 | Exercise the migration guide, update the example and README together, repeat mechanical checks, regression tests and operator trials. | **M5** · R01–R21 pass on the release candidate, including the rollback drill. Record disposition separately. | Restore the verified pre-upgrade pair. Keep the host default available. |

**Verification gate.** Require the Bash source verifier across the selected files, explicit status and stream assertions, synthetic readings and exact visible-cell fixtures. Include disabled blocks, invalid enums and bytes, name collisions, save races, paths with punctuation, a detached Git head, noninteractive startup and a host without a theme. For each requirement record the tested revision, environment, expected and observed outcome and residual risk. Reproduce failures before changing the fixture.

**Operator validation gate.** In standalone and integrated shells, create a file from scratch, customize a copy of `system`, switch to `blocks`, hide and restore Git, remove an optional data source, resize during input, recall a wrapped command, switch back to the host default and recover from an invalid edit. Cover real UTF-8 and ASCII-only presentation, optional Nerd Font Mono, no color and the actual operator's terminal. Confirm the path, errors and typing position remain recognizable. Stop promotion on a failed case. Recheck affected cases and then the full matrix.

**Retirement.** Switch the host to `default` or `distro` or release the standalone hook before removing its opt-in. Verify no prompt-k hook, pending process or startup dependency remains. User presets and maps remain user data. Removing them requires a separate operator decision.

## Review record

| Question | State | Resolution or evidence required |
| --- | --- | --- |
| Must three rows always follow a fixed content split? | `resolved` | The requester chose a native convention with free custom composition. |
| May the editable row have a right column? | `resolved` | The requester restricted right columns to upper rows. This also governs single-line prompts. |
| Which new readings, persistence and migration are in scope? | `resolved` | The requester chose CPU, memory and battery when available, editable files with explicit save-as, and direct migration without aliases. |
| Can the current integration preserve both status and peer-provided context? | `open` | M0 must resolve the observed scalar case. Confirm hook ordering and host palette isolation with both maintainers before fixing the interface. |
| Is terminal fidelity adequate across the target fonts and widths? | `open` | At M2 and M5 test the right edge, unknown widths, wrapping and mark behavior. Require readable fallback and a usable editing line. |
| Can the proposed cost and asset constraints be met? | `open` | At M3 measure real sensor latency, confirm bounded work and verify the licenses of any shipped mappings. |

No formal disposition has been recorded. The repository owner can request revision, defer, reject or accept the design after review. Silence does not resolve an open issue. Record any decision with its date, scope, conditions and development handoff. Implementation, release and installation remain separate actions.
