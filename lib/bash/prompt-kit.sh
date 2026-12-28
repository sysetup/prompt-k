#!/bin/bash
# prompt-kit.sh - Version 1.0.0
# Created: 2026-12-28
# Passive session-scoped interactive control plane for prompt-kit providing
# twelve in-memory subcommands with strict argument validation and zero disk writes.
#
# Usage:
#   # Loaded exclusively by prompt-kit/prompt-kit.sh after trust verification:
#   prompt-kit <subcommand> [arg]
#   prompt-kit --help
#
# Features:
#   - Implements status, on, off, enable, disable, preset, shape, theme, reload, preview, doctor, and help
#   - Operates strictly in session memory with zero config-file writes and zero exit calls
#   - Returns deterministic statuses 0 (success), 1 (operational/diagnostic failure), and 2 (usage error)
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Canonical toggle-name mapping, feature print order, and internal module inventory.
declare -g -A _PROMPT_KIT_CLI_TOGGLES=(
  ['userhost']='FEAT_USERHOST'
  ['userhost_ssh_only']='FEAT_USERHOST_SSH_ONLY'
  ['cwd']='FEAT_CWD'
  ['readonly']='FEAT_READONLY'
  ['git']='FEAT_GIT'
  ['git_dirty']='FEAT_GIT_DIRTY'
  ['git_ahead_behind']='FEAT_GIT_AHEAD_BEHIND'
  ['exit_status']='FEAT_EXIT_STATUS'
  ['jobs']='FEAT_JOBS'
  ['venv']='FEAT_VENV'
  ['ssh']='FEAT_SSH'
  ['chroot']='FEAT_CHROOT'
  ['container']='FEAT_CONTAINER'
  ['time']='FEAT_TIME'
  ['root_mark']='FEAT_ROOT_MARK'
  ['color']='COLOR'
  ['adaptive_width']='ADAPTIVE_WIDTH'
)
declare -g -a _PROMPT_KIT_CLI_FEAT_ORDER=(
  'FEAT_USERHOST'
  'FEAT_USERHOST_SSH_ONLY'
  'FEAT_CWD'
  'FEAT_READONLY'
  'FEAT_GIT'
  'FEAT_GIT_DIRTY'
  'FEAT_GIT_AHEAD_BEHIND'
  'FEAT_EXIT_STATUS'
  'FEAT_JOBS'
  'FEAT_VENV'
  'FEAT_SSH'
  'FEAT_CHROOT'
  'FEAT_CONTAINER'
  'FEAT_TIME'
  'FEAT_ROOT_MARK'
)
declare -g -a _PROMPT_KIT_CLI_TRUST_FILES=(
  'init.sh'
  'prompt-kit.sh'
  'lib/bash/pk_context.sh'
  'lib/bash/pk_segments.sh'
  'lib/bash/pk_layout.sh'
  'lib/bash/pk_render.sh'
  'lib/bash/pk_composed.sh'
  'lib/bash/prompt-kit.sh'
)

# Purpose: Emit the single shared usage synopsis line for help, empty invocation, and errors.
# In: none; Out: stdout; Status: 0.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_synopsis() {
  printf '%s\n' 'Usage: prompt-kit [--] <subcommand> [arg]'
}

# Purpose: Print usage or validation diagnostic with shared synopsis to stderr and return 2.
# In: error message; Out: stderr; Status: 2.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_usage_err() {
  printf 'prompt-kit: %s\n' "$1" >&2
  _prompt_kit_cli_synopsis >&2
  printf '%s\n' "Run 'prompt-kit --help' for available subcommands and values." >&2
  return 2
}

# Purpose: Print operational or diagnostic error message to stderr and return 1.
# In: error message; Out: stderr; Status: 1.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_op_err() {
  printf 'prompt-kit: %s\n' "$1" >&2
  return 1
}

# Purpose: Print compact zero-argument technical screen to stdout.
# In: none; Out: stdout; Status: 0.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_empty_screen() {
  printf '%s\n' 'prompt-kit - session-scoped interactive Bash prompt control'
  _prompt_kit_cli_synopsis
  printf '%s\n' "Run 'prompt-kit --help' for subcommands, presets, shapes, and toggles."
}

# Purpose: Print complete English CLI help synopsis, allowed enums, statuses, and examples.
# In: none; Out: stdout; Status: 0.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_help() {
  printf '%s\n' 'prompt-kit - session-scoped interactive Bash prompt control (in-memory only)'
  _prompt_kit_cli_synopsis
  printf '\n%s\n' 'Subcommands:'
  printf '  %s\n' 'status                  Show active state, theme, color depth, hook, and FEAT_* toggles'
  printf '  %s\n' 'on                      Enable prompt-kit, attach hook, and render PS1'
  printf '  %s\n' 'off                     Disable prompt-kit, detach hook, and restore prior PS1'
  printf '  %s\n' 'enable <toggle>         Enable one feature or option toggle in session memory'
  printf '  %s\n' 'disable <toggle>        Disable one feature or option toggle in session memory'
  printf '  %s\n' 'preset <name>           Apply a built-in preset and re-render PS1'
  printf '  %s\n' 'shape <name>            Apply a layout shape and re-render PS1'
  printf '  %s\n' 'theme <name>            Apply a semantic theme and re-render PS1'
  printf '  %s\n' 'reload                  Clear session overrides and atomically reload prompt.conf'
  printf '  %s\n' 'preview [preset]        Render current or named preset to stdout without mutating PS1'
  printf '  %s\n' 'doctor                  Run read-only environment, trust, hook, and render diagnostics'
  printf '  %s\n' 'help                    Show this help message'
  printf '\n%s\n' 'Options:'
  printf '  %s\n' '-h, --help              Show this help message and return 0'
  printf '  %s\n' '--                      Terminate option parsing before positional operands'
  printf '\n%s\n' 'Valid values:'
  printf '  %s\n' 'presets:  default, minimal, twoline, ops, compact'
  printf '  %s\n' 'shapes:   singleline, twoline, boxed'
  printf '  %s\n' 'themes:   auto, none, 0, mono, green, ocean, cyberpunk (or host palette in integrated mode)'
  printf '  %s\n' 'toggles:  userhost, userhost_ssh_only, cwd, readonly, git, git_dirty, git_ahead_behind,'
  printf '  %s\n' '          exit_status, jobs, venv, ssh, chroot, container, time, root_mark, color, adaptive_width'
  printf '\n%s\n' 'Return status:'
  printf '  %s\n' '0  Success'
  printf '  %s\n' '1  Operational or diagnostic failure'
  printf '  %s\n' '2  Usage or input validation error'
  printf '\n%s\n' 'Examples:'
  printf '  %s\n' 'prompt-kit status'
  printf '  %s\n' 'prompt-kit disable git_dirty'
  printf '  %s\n' 'prompt-kit preset ops'
  printf '  %s\n' 'prompt-kit preview minimal'
}

# Purpose: Re-render live PS1 when prompt-kit is active and enabled in an interactive shell.
# In: none; Out: stderr on error; Status: 0 ok, 1 render error.
# Globals: writes PS1 when active; Prereqs: prompt_kit_*, pk_composed_build_prompt; Effects: updates PS1.
_prompt_kit_cli_render_live() {
  local enabled='false' active='false' ps1_out=''
  prompt_kit_config_get 'ENABLED' 'enabled' || enabled='false'
  prompt_kit_state_get 'active' 'active' || active='false'
  if [[ "${enabled}" == 'true' && "${active}" == 'true' && "$-" == *i* ]]; then
    if ! pk_composed_build_prompt 0 'ps1' 'ps1_out'; then
      _prompt_kit_cli_op_err 'failed to render prompt'
      return 1
    fi
    PS1="${ps1_out}"
  fi
}

# Purpose: Recompile compiled layout and palette, then update live PS1 when active.
# In: none; Out: stderr on error; Status: 0 ok, 1 compile/render error.
# Globals: writes PS1 when active; Prereqs: pk_composed_recompile, _prompt_kit_cli_render_live; Effects: recompiles and renders.
_prompt_kit_cli_apply_render() {
  if ! pk_composed_recompile; then
    _prompt_kit_cli_op_err 'failed to recompile prompt layout'
    return 1
  fi
  _prompt_kit_cli_render_live
}

# Purpose: Verify a theme name resolves to auto, none, 0, built-in palette, or integrated host palette.
# In: theme name; Out: none; Status: 0 supported, 1 unknown.
# Globals: reads optional _THEME_ROOT, _bashrc_d_root, HOME; Prereqs: prompt_kit_state_get; Effects: none.
_prompt_kit_cli_theme_exists() {
  local name="$1" mode='standalone' root=''
  local theme_root_ref='_THEME_ROOT' brc_ref='_bashrc_d_root'
  case "${name}" in
    'auto' | 'none' | 0 | 'mono' | 'green' | 'ocean' | 'cyberpunk') return 0 ;;
  esac
  prompt_kit_state_get 'mode' 'mode' || mode='standalone'
  if [[ "${mode}" == 'integrated' ]] && declare -F 'theme_apply' >/dev/null 2>&1; then
    root="${!theme_root_ref:-}"
    if [[ -z "${root}" ]]; then
      root="${!brc_ref:-}"
    fi
    if [[ -z "${root}" && -n "${HOME:-}" && "${HOME}" == /* ]]; then
      root="${HOME%/}/.bashrc.d"
    fi
    if [[ -n "${root}" && -r "${root%/}/custom.d/color_palettes/${name}.conf" ]]; then
      return 0
    fi
  fi
  return 1
}

# Purpose: Verify octal permission string has neither group-write nor world-write bits.
# In: octal mode string; Out: none; Status: 0 safe, 1 unsafe.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_mode_ok() {
  local mode="$1" perm_g='' perm_o=''
  [[ "${mode}" =~ ^[0-7]{3,4}$ ]] || return 1
  perm_g="${mode: -2:1}"
  perm_o="${mode: -1:1}"
  (( (perm_g & 2) == 0 && (perm_o & 2) == 0 ))
}

# Purpose: Print full session status for prompt-kit without mutating runtime state.
# In: none; Out: stdout; Status: 0 ok, 1 missing runtime API.
# Globals: reads NO_COLOR, TERM via environment and getter APIs; Prereqs: prompt_kit_*, pk_*; Effects: none.
_prompt_kit_cli_cmd_status() {
  local enabled='' active='' mode='' hook_attached=''
  local preset='' shape='' eff_shape='' symbols='' eff_symbols=''
  local theme='' resolved_theme='' theme_source=''
  local color='' color_active='' color_depth=''
  local adaptive='' threshold='' path_style='' path_max_len=''
  local no_color_state='unset' term_val='unset' feat_key='' feat_val=''
  declare -F 'prompt_kit_config_get' >/dev/null 2>&1 \
    || _prompt_kit_cli_op_err 'prompt-kit core API unavailable' \
    || return 1
  prompt_kit_config_get 'ENABLED' 'enabled' || return 1
  prompt_kit_state_get 'active' 'active' || active='false'
  prompt_kit_state_get 'mode' 'mode' || mode='unknown'
  prompt_kit_state_get 'hook_attached' 'hook_attached' || hook_attached='false'
  prompt_kit_config_get 'PRESET' 'preset' || return 1
  prompt_kit_config_get 'SHAPE' 'shape' || return 1
  prompt_kit_config_get 'SYMBOLS' 'symbols' || return 1
  prompt_kit_config_get 'THEME' 'theme' || return 1
  prompt_kit_config_get 'COLOR' 'color' || return 1
  prompt_kit_config_get 'ADAPTIVE_WIDTH' 'adaptive' || return 1
  prompt_kit_config_get 'NARROW_THRESHOLD' 'threshold' || return 1
  prompt_kit_config_get 'PATH_STYLE' 'path_style' || return 1
  prompt_kit_config_get 'PATH_MAX_LEN' 'path_max_len' || return 1
  if [[ "${shape}" == 'inherit' ]]; then
    pk_composed_preset_get "${preset}" 'SHAPE' 'eff_shape' || eff_shape='unknown'
  else
    eff_shape="${shape}"
  fi
  if [[ "${symbols}" == 'inherit' ]]; then
    pk_composed_preset_get "${preset}" 'SYMBOLS' 'eff_symbols' || eff_symbols='unknown'
  else
    eff_symbols="${symbols}"
  fi
  pk_render_get 'theme_name' 'resolved_theme' || resolved_theme='unknown'
  pk_render_get 'theme_source' 'theme_source' || theme_source='none'
  pk_render_get 'color_active' 'color_active' || color_active='false'
  pk_render_get 'color_depth' 'color_depth' || color_depth=0
  [[ -n "${NO_COLOR:-}" ]] && no_color_state='set'
  if [[ -n "${TERM:-}" ]]; then
    pk_segments_sanitize "${TERM}" 'plain' 'term_val' || term_val='set'
  fi
  printf 'ENABLED=%s\n' "${enabled}"
  printf 'ACTIVE=%s\n' "${active}"
  printf 'MODE=%s\n' "${mode}"
  printf 'HOOK_ATTACHED=%s\n' "${hook_attached}"
  printf 'PRESET=%s\n' "${preset}"
  printf 'SHAPE=%s (effective: %s)\n' "${shape}" "${eff_shape}"
  printf 'SYMBOLS=%s (effective: %s)\n' "${symbols}" "${eff_symbols}"
  printf 'THEME=%s (resolved: %s, source: %s)\n' "${theme}" "${resolved_theme}" "${theme_source}"
  printf 'COLOR=%s (active: %s, depth: %s)\n' "${color}" "${color_active}" "${color_depth}"
  printf 'NO_COLOR=%s\n' "${no_color_state}"
  printf 'TERM=%s\n' "${term_val}"
  printf 'ADAPTIVE_WIDTH=%s (threshold: %s)\n' "${adaptive}" "${threshold}"
  printf 'PATH_STYLE=%s (max_len: %s)\n' "${path_style}" "${path_max_len}"
  for feat_key in "${_PROMPT_KIT_CLI_FEAT_ORDER[@]}"; do
    prompt_kit_config_get "${feat_key}" 'feat_val' || feat_val='unknown'
    printf '%s=%s\n' "${feat_key}" "${feat_val}"
  done
}

# Purpose: Check whether a hook token appears in scalar or array PROMPT_COMMAND.
# In: hook name; Out: none; Status: 0 present, 1 absent.
# Globals: reads PROMPT_COMMAND; Prereqs: none; Effects: none.
_prompt_kit_cli_pc_has_hook() {
  local hook="$1" item='' cur='' pc_ref='PROMPT_COMMAND'
  local re="(^|[;[:space:]])${hook}($|[;[:space:]])"
  if [[ -v 'PROMPT_COMMAND' && "${PROMPT_COMMAND@a}" == *a* ]]; then
    for item in "${PROMPT_COMMAND[@]}"; do
      [[ "${item}" =~ ${re} ]] && return 0
    done
    return 1
  fi
  cur="${!pc_ref:-}"
  [[ "${cur}" =~ ${re} ]]
}

# Purpose: Run read-only environment, trust, hook, color, binary, and render-timing diagnostics.
# In: none; Out: stdout; Status: 0 healthy, 1 one or more checks failed.
# Globals: reads BASH_VERSION, BASH_VERSINFO, PROMPT_COMMAND, NO_COLOR, TERM, COLORTERM, EPOCHREALTIME; Prereqs: prompt_kit_*, pk_*; Effects: none.
_prompt_kit_cli_cmd_doctor() {
  local doctor_rc=0 bash_major=0 bash_minor=0 bash_status='ok'
  local mode='unknown' root='' active='false' hook_attached='false'
  local bundle_conf='' xdg_conf='' pc_type='unset' hooks_csv=''
  local pv_state='off'
  local no_color_state='unset' term_val='unset' colorterm_val='unset'
  local color_active='false' color_depth=0 theme_source='none' theme_name='unknown'
  local git_bin='missing' tput_bin='missing'
  local rel='' trust_status='ok' mode_val='' entry='' path='' stat_out=''
  local t0='' t1='' s0=0 s1=0 us0='' us1='' delta_us=0 ms_whole=0 ms_frac=0
  local elapsed_ms='unavailable' probe_ps1='' render_status='ok'
  local -a check_paths=() stat_paths=()
  local -A mode_map=()
  bash_major="${BASH_VERSINFO[0]:-0}"
  bash_minor="${BASH_VERSINFO[1]:-0}"
  if [[ ! "${bash_major}" =~ ^[0-9]+$ || ! "${bash_minor}" =~ ^[0-9]+$ ]] \
    || (( bash_major < 5 || (bash_major == 5 && bash_minor < 2) )); then
    bash_status='fail'
    doctor_rc=1
  fi
  prompt_kit_state_get 'mode' 'mode' || mode='unknown'
  prompt_kit_state_get 'root' 'root' || root=''
  prompt_kit_state_get 'active' 'active' || active='false'
  prompt_kit_state_get 'hook_attached' 'hook_attached' || hook_attached='false'
  prompt_kit_state_get 'bundle_conf' 'bundle_conf' || bundle_conf=''
  prompt_kit_state_get 'xdg_conf' 'xdg_conf' || xdg_conf=''
  if [[ -v 'PROMPT_COMMAND' && "${PROMPT_COMMAND@a}" == *a* ]]; then
    pc_type='array'
  elif [[ -v 'PROMPT_COMMAND' ]]; then
    pc_type='scalar'
  fi
  _prompt_kit_cli_pc_has_hook '_prompt_kit_precmd' && hooks_csv+="${hooks_csv:+,}_prompt_kit_precmd"
  _prompt_kit_cli_pc_has_hook '_direnv_hook' && hooks_csv+="${hooks_csv:+,}_direnv_hook"
  _prompt_kit_cli_pc_has_hook '__zoxide_hook' && hooks_csv+="${hooks_csv:+,}__zoxide_hook"
  [[ -z "${hooks_csv}" ]] && hooks_csv='none'
  if shopt -q promptvars; then
    pv_state='on'
  fi
  [[ -n "${NO_COLOR:-}" ]] && no_color_state='set'
  if [[ -n "${TERM:-}" ]]; then
    pk_segments_sanitize "${TERM}" 'plain' 'term_val' || term_val='set'
  fi
  if [[ -n "${COLORTERM:-}" ]]; then
    pk_segments_sanitize "${COLORTERM}" 'plain' 'colorterm_val' || colorterm_val='set'
  fi
  pk_render_get 'color_active' 'color_active' || color_active='false'
  pk_render_get 'color_depth' 'color_depth' || color_depth=0
  pk_render_get 'theme_source' 'theme_source' || theme_source='none'
  pk_render_get 'theme_name' 'theme_name' || theme_name='unknown'
  git_bin="$(command -v 'git' 2>/dev/null)" || git_bin='missing'
  tput_bin="$(command -v 'tput' 2>/dev/null)" || tput_bin='missing'
  printf 'bash_version=%s (%s)\n' "${BASH_VERSION:-unknown}" "${bash_status}"
  printf 'runtime_mode=%s\n' "${mode}"
  printf 'active=%s\n' "${active}"
  printf 'root=%s\n' "${root:-unset}"
  printf 'prompt_command_type=%s\n' "${pc_type}"
  printf 'prompt_command_hooks=%s\n' "${hooks_csv}"
  printf 'hook_attached=%s\n' "${hook_attached}"
  printf 'promptvars=%s\n' "${pv_state}"
  printf 'no_color=%s\n' "${no_color_state}"
  printf 'term=%s\n' "${term_val}"
  printf 'colorterm=%s\n' "${colorterm_val}"
  printf 'color_active=%s\n' "${color_active}"
  printf 'color_depth=%s\n' "${color_depth}"
  printf 'theme=%s (source: %s)\n' "${theme_name}" "${theme_source}"
  printf 'bin_git=%s\n' "${git_bin}"
  printf 'bin_tput=%s\n' "${tput_bin}"
  if [[ -z "${root}" ]]; then
    printf 'trust_root=missing (fail)\n'
    doctor_rc=1
  else
    check_paths+=("${root}")
    for rel in "${_PROMPT_KIT_CLI_TRUST_FILES[@]}"; do
      check_paths+=("${root}/${rel}")
    done
    if [[ -e "${root}/prompt.conf" || -L "${root}/prompt.conf" ]]; then
      check_paths+=("${root}/prompt.conf")
    elif [[ -n "${bundle_conf}" ]]; then
      check_paths+=("${bundle_conf}")
    fi
    if [[ -n "${xdg_conf}" && "${xdg_conf}" != "${root}/prompt.conf" ]]; then
      check_paths+=("${xdg_conf}")
    fi
    for path in "${check_paths[@]}"; do
      [[ -e "${path}" && ! -L "${path}" ]] && stat_paths+=("${path}")
    done
    if (( ${#stat_paths[@]} > 0 )); then
      stat_out="$(stat -c '%a:%n' -- "${stat_paths[@]}" 2>/dev/null)" || stat_out=''
      while IFS= read -r entry; do
        mode_val="${entry%%:*}"
        path="${entry#*:}"
        [[ -n "${path}" && "${mode_val}" =~ ^[0-7]{3,4}$ ]] && mode_map["${path}"]="${mode_val}"
      done <<<"${stat_out}"
    fi
    for path in "${check_paths[@]}"; do
      trust_status='ok'
      mode_val="${mode_map["${path}"]:-unknown}"
      if [[ -L "${path}" ]]; then
        trust_status='fail:symlink'
      elif [[ "${path}" == "${root}" ]]; then
        if [[ ! -d "${path}" || ! -O "${path}" ]]; then
          trust_status='fail:owner_or_type'
        elif ! _prompt_kit_cli_mode_ok "${mode_val}"; then
          trust_status='fail:unsafe_mode'
        fi
      else
        if [[ ! -f "${path}" || ! -r "${path}" || ! -O "${path}" ]]; then
          trust_status='fail:missing_or_owner'
        elif ! _prompt_kit_cli_mode_ok "${mode_val}"; then
          trust_status='fail:unsafe_mode'
        fi
      fi
      [[ "${trust_status}" != 'ok' ]] && doctor_rc=1
      printf 'trust=%s mode=%s status=%s\n' "${path}" "${mode_val}" "${trust_status}"
    done
  fi
  t0="${EPOCHREALTIME:-}"
  if ! pk_composed_build_prompt 0 'ps1' 'probe_ps1' || [[ -z "${probe_ps1}" ]]; then
    render_status='fail'
    doctor_rc=1
  else
    t1="${EPOCHREALTIME:-}"
    if [[ "${t0}" == *'.'* && "${t1}" == *'.'* ]]; then
      s0="${t0%%.*}"
      us0="${t0#*.}"
      s1="${t1%%.*}"
      us1="${t1#*.}"
      us0="${us0#"${us0%%[!0]*}"}"
      [[ -z "${us0}" ]] && us0=0
      us1="${us1#"${us1%%[!0]*}"}"
      [[ -z "${us1}" ]] && us1=0
      if [[ "${s0}" =~ ^[0-9]+$ && "${s1}" =~ ^[0-9]+$ && "${us0}" =~ ^[0-9]+$ && "${us1}" =~ ^[0-9]+$ ]]; then
        delta_us=$(( (s1 - s0) * 1000000 + us1 - us0 ))
        (( delta_us < 0 )) && delta_us=0
        ms_whole=$(( delta_us / 1000 ))
        ms_frac=$(( delta_us % 1000 ))
        printf -v elapsed_ms '%d.%03d ms' "${ms_whole}" "${ms_frac}"
      fi
    fi
  fi
  printf 'single_render=%s (%s)\n' "${elapsed_ms}" "${render_status}"
  return "${doctor_rc}"
}

# Purpose: Parse options for zero-argument subcommands allowing sole -h/--help.
# In: subcommand name, args...; Out: stdout on help, stderr on usage error; Status: 0 execute, 3 help printed, 2 error.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_cli_parse_no_args() {
  local sub="$1"
  shift
  if (( $# == 0 )); then
    return 0
  fi
  if (( $# == 1 )) && [[ "$1" == '-h' || "$1" == '--help' ]]; then
    _prompt_kit_cli_help
    return 3
  fi
  _prompt_kit_cli_usage_err "subcommand '${sub}' accepts no arguments"
  return 2
}

# Purpose: Parse options and extract one required positional operand with -- support.
# In: subcommand name, out_arg_var, args...; Out: stdout on help, stderr on usage error; Status: 0 ok, 3 help printed, 2 error.
# Globals: none; Prereqs: none; Effects: sets out_arg_var on status 0.
_prompt_kit_cli_parse_one_arg() {
  local _pkp_sub="$1" _pkp_out="$2"
  shift 2
  while (( $# > 0 )); do
    case "$1" in
      '-h' | '--help')
        if (( $# == 1 )); then
          _prompt_kit_cli_help
          return 3
        fi
        _prompt_kit_cli_usage_err "unexpected arguments with '$1'"
        return 2
        ;;
      '--')
        shift
        break
        ;;
      '-'*)
        _prompt_kit_cli_usage_err "unknown option for '${_pkp_sub}': $1"
        return 2
        ;;
      *) break ;;
    esac
  done
  if (( $# != 1 )); then
    _prompt_kit_cli_usage_err "subcommand '${_pkp_sub}' requires exactly one argument"
    return 2
  fi
  printf -v "${_pkp_out}" '%s' "$1"
}

# Purpose: Session-scoped interactive CLI controlling prompt-kit state strictly in memory.
# In: [subcommand] [arg]; Out: stdout/stderr; Status: 0 success, 1 operational/diagnostic failure, 2 usage/validation error.
# Globals: mutates session PROMPT_KIT_CONFIG, PS1, PROMPT_COMMAND via prompt_kit_* and pk_* APIs; Prereqs: loaded prompt-kit modules; Effects: in-memory prompt updates only (zero disk writes).
prompt-kit() {
  local sub='' arg='' cfg_key='' val='' preview_out='' parse_rc=0
  local theme_re='^[a-z0-9][a-z0-9_]*$'
  if (( $# == 0 )); then
    _prompt_kit_cli_empty_screen
    return 0
  fi
  while (( $# > 0 )); do
    case "$1" in
      '-h' | '--help')
        if (( $# > 1 )); then
          _prompt_kit_cli_usage_err "unexpected arguments with '$1'"
          return 2
        fi
        _prompt_kit_cli_help
        return 0
        ;;
      '--')
        shift
        break
        ;;
      '-'*)
        _prompt_kit_cli_usage_err "unknown option: $1"
        return 2
        ;;
      *) break ;;
    esac
  done
  if (( $# == 0 )); then
    _prompt_kit_cli_usage_err 'missing subcommand'
    return 2
  fi
  sub="$1"
  shift
  case "${sub}" in
    'help')
      if (( $# == 0 )) || { (( $# == 1 )) && [[ "$1" == '-h' || "$1" == '--help' ]]; }; then
        _prompt_kit_cli_help
        return 0
      fi
      _prompt_kit_cli_usage_err "subcommand 'help' accepts no arguments"
      return 2
      ;;
    'status')
      _prompt_kit_cli_parse_no_args 'status' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      _prompt_kit_cli_cmd_status
      ;;
    'on')
      _prompt_kit_cli_parse_no_args 'on' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      prompt_kit_enable
      ;;
    'off')
      _prompt_kit_cli_parse_no_args 'off' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      prompt_kit_disable
      ;;
    'enable' | 'disable')
      _prompt_kit_cli_parse_one_arg "${sub}" 'arg' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      if [[ -z "${arg}" || ! -v "_PROMPT_KIT_CLI_TOGGLES[${arg}]" ]]; then
        _prompt_kit_cli_usage_err "unknown toggle: ${arg}"
        return 2
      fi
      cfg_key="${_PROMPT_KIT_CLI_TOGGLES["${arg}"]}"
      if [[ "${sub}" == 'enable' ]]; then
        val='true'
      else
        val='false'
      fi
      if ! prompt_kit_config_set "${cfg_key}" "${val}"; then
        _prompt_kit_cli_op_err "failed to set ${cfg_key}"
        return 1
      fi
      _prompt_kit_cli_apply_render
      ;;
    'preset')
      _prompt_kit_cli_parse_one_arg 'preset' 'arg' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      if ! pk_composed_is_preset "${arg}"; then
        _prompt_kit_cli_usage_err "unknown preset: ${arg}"
        return 2
      fi
      if ! pk_composed_apply_preset "${arg}"; then
        _prompt_kit_cli_op_err "failed to apply preset: ${arg}"
        return 1
      fi
      _prompt_kit_cli_render_live
      ;;
    'shape')
      _prompt_kit_cli_parse_one_arg 'shape' 'arg' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      if ! pk_layout_is_shape "${arg}"; then
        _prompt_kit_cli_usage_err "unknown shape: ${arg}"
        return 2
      fi
      if ! prompt_kit_config_set 'SHAPE' "${arg}"; then
        _prompt_kit_cli_op_err "failed to set shape: ${arg}"
        return 1
      fi
      _prompt_kit_cli_apply_render
      ;;
    'theme')
      _prompt_kit_cli_parse_one_arg 'theme' 'arg' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      if [[ "${arg}" != 'auto' && "${arg}" != 'none' && "${arg}" != 0 ]]; then
        if (( ${#arg} > 64 )) || [[ ! "${arg}" =~ ${theme_re} ]]; then
          _prompt_kit_cli_usage_err "invalid theme name: ${arg}"
          return 2
        fi
      fi
      if ! _prompt_kit_cli_theme_exists "${arg}"; then
        _prompt_kit_cli_usage_err "unknown theme: ${arg}"
        return 2
      fi
      if ! prompt_kit_config_set 'THEME' "${arg}"; then
        _prompt_kit_cli_op_err "failed to set theme: ${arg}"
        return 1
      fi
      _prompt_kit_cli_apply_render
      ;;
    'reload')
      _prompt_kit_cli_parse_no_args 'reload' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      prompt_kit_reload
      ;;
    'preview')
      while (( $# > 0 )); do
        case "$1" in
          '-h' | '--help')
            if (( $# == 1 )); then
              _prompt_kit_cli_help
              return 0
            fi
            _prompt_kit_cli_usage_err "unexpected arguments with '$1'"
            return 2
            ;;
          '--')
            shift
            break
            ;;
          '-'*)
            _prompt_kit_cli_usage_err "unknown option for 'preview': $1"
            return 2
            ;;
          *) break ;;
        esac
      done
      if (( $# > 1 )); then
        _prompt_kit_cli_usage_err "subcommand 'preview' accepts at most one preset"
        return 2
      fi
      if (( $# == 1 )); then
        arg="$1"
        if ! pk_composed_is_preset "${arg}"; then
          _prompt_kit_cli_usage_err "unknown preset: ${arg}"
          return 2
        fi
        if ! pk_composed_build_prompt 0 'plain' 'preview_out' "${arg}"; then
          _prompt_kit_cli_op_err "failed to preview preset: ${arg}"
          return 1
        fi
      else
        if ! pk_composed_build_prompt 0 'plain' 'preview_out'; then
          _prompt_kit_cli_op_err 'failed to preview prompt'
          return 1
        fi
      fi
      printf '%s\n' "${preview_out}"
      ;;
    'doctor')
      _prompt_kit_cli_parse_no_args 'doctor' "$@" || parse_rc="$?"
      (( parse_rc == 3 )) && return 0
      (( parse_rc != 0 )) && return "${parse_rc}"
      _prompt_kit_cli_cmd_doctor
      ;;
    *)
      _prompt_kit_cli_usage_err "unknown subcommand: ${sub}"
      return 2
      ;;
  esac
}
