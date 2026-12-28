#!/bin/bash
# prompt_kit.sh - Version 1.0.0
# Created: 2026-12-28
# Passive prompt_kit plugin entrypoint providing strict 25-key config parsing,
# dual-mode file trust verification, and scalar/array PROMPT_COMMAND lifecycle management.
#
# Usage:
#   builtin 'source' "${root}/prompt_kit.sh"
#   prompt_kit_enable
#   # Or invoke prompt_style_render / prompt_style_teardown from a prompt host.
#
# Features:
#   - Loads passively with zero side effects and verifies module and config trust before use
#   - Parses UTF-8/LF KEY=value prompt.conf files atomically against a 25-key allowlist
#   - Appends _prompt_kit_precmd idempotently while preserving scalar/array PROMPT_COMMAND and $?
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Canonical 25-key defaults allowlist, active config store, and runtime lifecycle state.
declare -g -A _PROMPT_KIT_DEFAULTS=(
  ['ENABLED']='true'
  ['PRESET']='default'
  ['SHAPE']='inherit'
  ['SYMBOLS']='inherit'
  ['THEME']='auto'
  ['COLOR']='true'
  ['ADAPTIVE_WIDTH']='true'
  ['NARROW_THRESHOLD']=60
  ['PATH_STYLE']='short'
  ['PATH_MAX_LEN']=36
  ['FEAT_USERHOST']='true'
  ['FEAT_USERHOST_SSH_ONLY']='false'
  ['FEAT_CWD']='true'
  ['FEAT_READONLY']='true'
  ['FEAT_GIT']='true'
  ['FEAT_GIT_DIRTY']='true'
  ['FEAT_GIT_AHEAD_BEHIND']='true'
  ['FEAT_EXIT_STATUS']='true'
  ['FEAT_JOBS']='true'
  ['FEAT_VENV']='true'
  ['FEAT_SSH']='true'
  ['FEAT_CHROOT']='true'
  ['FEAT_CONTAINER']='true'
  ['FEAT_TIME']='false'
  ['FEAT_ROOT_MARK']='true'
)
declare -g -a _PROMPT_KIT_MODULES=(
  'lib/bash/pk_context.sh'
  'lib/bash/pk_segments.sh'
  'lib/bash/pk_layout.sh'
  'lib/bash/pk_render.sh'
  'lib/bash/pk_composed.sh'
  'lib/bash/prompt_kit.sh'
)
declare -g -a _PROMPT_KIT_FEAT_KEYS=(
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
if [[ ! -v 'PROMPT_KIT_CONFIG' ]]; then
  declare -g -A PROMPT_KIT_CONFIG=()
fi
if [[ ! -v '_PROMPT_KIT_MODES' ]]; then
  declare -g -A _PROMPT_KIT_MODES=()
fi
if [[ "${BASH_SOURCE[0]}" == /* ]]; then
  _PROMPT_KIT_SOURCE_FILE="${BASH_SOURCE[0]}"
else
  _PROMPT_KIT_SOURCE_FILE="${PWD%/}/${BASH_SOURCE[0]}"
fi
_PROMPT_KIT_ROOT="${_PROMPT_KIT_ROOT:-}"
_PROMPT_KIT_MODE="${_PROMPT_KIT_MODE:-standalone}"
_PROMPT_KIT_ACTIVE="${_PROMPT_KIT_ACTIVE:-false}"
_PROMPT_KIT_LOADED="${_PROMPT_KIT_LOADED:-false}"
_PROMPT_KIT_CONFIG_INITIALIZED="${_PROMPT_KIT_CONFIG_INITIALIZED:-false}"
_PROMPT_KIT_PREV_PS1_SET="${_PROMPT_KIT_PREV_PS1_SET:-false}"
_PROMPT_KIT_PREV_PS1="${_PROMPT_KIT_PREV_PS1:-}"
_PROMPT_KIT_CONFIG_REV="${_PROMPT_KIT_CONFIG_REV:-0}"
_PROMPT_KIT_BUNDLE_CONF="${_PROMPT_KIT_BUNDLE_CONF:-}"
_PROMPT_KIT_XDG_CONF="${_PROMPT_KIT_XDG_CONF:-}"

# Purpose: Emit standardized prompt_kit diagnostic to stderr and return 1.
# In: message; Out: stderr; Status: 1.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_warn() {
  printf 'prompt_kit: %s\n' "$1" >&2
  return 1
}

# Purpose: Emit standardized unsafe-file diagnostic to stderr and return 1.
# In: file path, reason; Out: stderr; Status: 1.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_reject() {
  printf 'prompt_kit: skipped unsafe file: %s (%s)\n' "$1" "$2" >&2
  return 1
}

# Purpose: Verify octal permission string has neither group-write nor world-write bits.
# In: octal mode string; Out: none; Status: 0 safe, 1 unsafe.
# Globals: none; Prereqs: none; Effects: none.
_prompt_kit_mode_ok() {
  local mode="$1" perm_g='' perm_o=''
  [[ "${mode}" =~ ^[0-7]{3,4}$ ]] || return 1
  perm_g="${mode: -2:1}"
  perm_o="${mode: -1:1}"
  (( (perm_g & 2) == 0 && (perm_o & 2) == 0 ))
}

# Purpose: Preload octal modes for candidate paths via one stat call when standalone.
# In: paths...; Out: none; Status: 0.
# Globals: writes _PROMPT_KIT_MODES; Prereqs: stat; Effects: caches modes temporarily.
_prompt_kit_preload_modes() {
  local path='' entry='' mode='' out=''
  local -a existing=()
  if declare -F 'safe_source_preload_modes' >/dev/null 2>&1; then
    return 0
  fi
  for path in "$@"; do
    [[ -n "${path}" && -e "${path}" && ! -L "${path}" ]] && existing+=("${path}")
  done
  (( ${#existing[@]} > 0 )) || return 0
  out="$(stat -c '%a:%n' -- "${existing[@]}" 2>/dev/null)" || return 0
  while IFS= read -r entry; do
    mode="${entry%%:*}"
    path="${entry#*:}"
    [[ -n "${path}" && "${mode}" =~ ^[0-7]{3,4}$ ]] && _PROMPT_KIT_MODES["${path}"]="${mode}"
  done <<<"${out}"
}

# Purpose: Fetch octal mode for path from standalone cache or stat.
# In: path, out_var; Out: none; Status: 0 ok, 1 stat failed.
# Globals: reads _PROMPT_KIT_MODES; Prereqs: stat; Effects: sets out_var.
_prompt_kit_get_mode() {
  local _pkm_path="$1" _pkm_out="$2" _pkm_val=''
  _pkm_val="${_PROMPT_KIT_MODES["${_pkm_path}"]:-}"
  if [[ -z "${_pkm_val}" ]]; then
    _pkm_val="$(stat -c '%a' -- "${_pkm_path}" 2>/dev/null)" || return 1
  fi
  printf -v "${_pkm_out}" '%s' "${_pkm_val}"
}

# Purpose: Verify target path stays within an owned non-symlink safe-mode root.
# In: file path, allowed_root; Out: none; Status: 0 contained, 1 rejected.
# Globals: reads _PROMPT_KIT_MODES; Prereqs: stat; Effects: none.
_prompt_kit_within_root() {
  local file="$1" root="${2%/}" dir='' mode=''
  [[ -n "${root}" && -d "${root}" && ! -L "${root}" && -O "${root}" ]] || return 1
  _prompt_kit_get_mode "${root}" 'mode' && _prompt_kit_mode_ok "${mode}" || return 1
  [[ "${file}" == "${root}/"* && "${file}" != *'/../'* && "${file}" != *'/..' ]] || return 1
  dir="${file%/*}"
  while [[ "${dir}" != "${root}" ]]; do
    [[ -d "${dir}" && ! -L "${dir}" && -O "${dir}" ]] || return 1
    _prompt_kit_get_mode "${dir}" 'mode' && _prompt_kit_mode_ok "${mode}" || return 1
    dir="${dir%/*}"
  done
}

# Purpose: Validate file trust via safe_source_check when present or standalone verifier.
# In: file path, allowed_root; Out: stderr on reject; Status: 0 safe, 1 unsafe.
# Globals: reads _PROMPT_KIT_MODES, optional safe_source_check; Prereqs: stat if uncached; Effects: none.
_prompt_kit_trust_check() {
  local file="${1:-}" root="${2:-}" mode=''
  if declare -F 'safe_source_check' >/dev/null 2>&1; then
    safe_source_check "${file}" "${root}"
    return "$?"
  fi
  [[ -n "${file}" ]] || _prompt_kit_reject '' 'empty path' || return 1
  [[ ! -L "${file}" ]] || _prompt_kit_reject "${file}" 'symlink forbidden' || return 1
  [[ -f "${file}" ]] || _prompt_kit_reject "${file}" 'not a regular file' || return 1
  [[ -r "${file}" ]] || _prompt_kit_reject "${file}" 'unreadable' || return 1
  [[ -O "${file}" ]] || _prompt_kit_reject "${file}" 'not owned by active user' || return 1
  if [[ -n "${root}" ]]; then
    _prompt_kit_within_root "${file}" "${root}" || _prompt_kit_reject "${file}" 'outside allowed root' || return 1
  fi
  _prompt_kit_get_mode "${file}" 'mode' || _prompt_kit_reject "${file}" 'stat failed' || return 1
  _prompt_kit_mode_ok "${mode}" || _prompt_kit_reject "${file}" "unsafe mode ${mode}" || return 1
}

# Purpose: Resolve and validate the canonical physical prompt_kit root directory.
# In: none; Out: stderr on error; Status: 0 resolved, 1 invalid root.
# Globals: reads _PROMPT_KIT_SOURCE_FILE; writes _PROMPT_KIT_ROOT; Prereqs: stat; Effects: updates _PROMPT_KIT_ROOT.
_prompt_kit_resolve_root() {
  local src_dir='' resolved='' mode=''
  [[ -n "${_PROMPT_KIT_SOURCE_FILE}" ]] || _prompt_kit_warn 'unable to locate prompt_kit source path' || return 1
  if [[ "${_PROMPT_KIT_SOURCE_FILE}" == */* ]]; then
    src_dir="${_PROMPT_KIT_SOURCE_FILE%/*}"
    [[ -z "${src_dir}" ]] && src_dir='/'
  else
    src_dir='.'
  fi
  [[ -d "${src_dir}" && ! -L "${src_dir}" && -O "${src_dir}" ]] \
    || _prompt_kit_reject "${src_dir}" 'unsafe root directory' \
    || return 1
  resolved="$(cd -P -- "${src_dir}" 2>/dev/null && pwd -P)" || _prompt_kit_warn 'failed to resolve prompt_kit root' || return 1
  [[ -n "${resolved}" && -d "${resolved}" && ! -L "${resolved}" && -O "${resolved}" ]] \
    || _prompt_kit_reject "${resolved}" 'unsafe resolved root' \
    || return 1
  _prompt_kit_get_mode "${resolved}" 'mode' || _prompt_kit_reject "${resolved}" 'stat failed' || return 1
  _prompt_kit_mode_ok "${mode}" || _prompt_kit_reject "${resolved}" "unsafe mode ${mode}" || return 1
  _PROMPT_KIT_ROOT="${resolved%/}"
}

# Purpose: Resolve standalone XDG prompt.conf path per SC-006 (absolute XDG_CONFIG_HOME else HOME/.config).
# In: out_var; Out: none; Status: 0 resolved, 1 unavailable.
# Globals: reads XDG_CONFIG_HOME, HOME; Prereqs: none; Effects: sets out_var.
_prompt_kit_resolve_xdg_conf() {
  local _pkx_out="$1" _pkx_base=''
  if [[ -n "${XDG_CONFIG_HOME:-}" && "${XDG_CONFIG_HOME}" == /* ]]; then
    _pkx_base="${XDG_CONFIG_HOME%/}"
  elif [[ -n "${HOME:-}" && "${HOME}" == /* ]]; then
    _pkx_base="${HOME%/}/.config"
  else
    printf -v "${_pkx_out}" '%s' ''
    return 1
  fi
  printf -v "${_pkx_out}" '%s' "${_pkx_base}/prompt_kit/prompt.conf"
}

# Purpose: Validate one prompt_kit configuration key and literal value against the 25-key schema.
# In: key, value; Out: none; Status: 0 valid, 1 invalid.
# Globals: reads _PROMPT_KIT_DEFAULTS; Prereqs: none; Effects: none.
_prompt_kit_validate_value() {
  local key="$1" val="$2"
  [[ -n "${key}" && -v "_PROMPT_KIT_DEFAULTS[${key}]" ]] || return 1
  case "${key}" in
    'ENABLED' | 'COLOR' | 'ADAPTIVE_WIDTH' | 'FEAT_'*)
      [[ "${val}" == 'true' || "${val}" == 'false' ]]
      ;;
    'PRESET')
      case "${val}" in
        'default' | 'minimal' | 'twoline' | 'ops' | 'compact') return 0 ;;
        *) return 1 ;;
      esac
      ;;
    'SHAPE')
      case "${val}" in
        'inherit' | 'singleline' | 'twoline' | 'boxed') return 0 ;;
        *) return 1 ;;
      esac
      ;;
    'SYMBOLS')
      case "${val}" in
        'inherit' | 'ascii' | 'brackets' | 'plain') return 0 ;;
        *) return 1 ;;
      esac
      ;;
    'THEME')
      if [[ "${val}" == 'auto' || "${val}" == 'none' || "${val}" == 0 ]]; then
        return 0
      fi
      (( ${#val} <= 64 )) && [[ "${val}" =~ ^[a-z0-9][a-z0-9_]*$ ]]
      ;;
    'NARROW_THRESHOLD')
      [[ "${val}" =~ ^(0|[1-9][0-9]*)$ ]] && (( val >= 40 && val <= 200 ))
      ;;
    'PATH_STYLE')
      case "${val}" in
        'full' | 'short' | 'basename') return 0 ;;
        *) return 1 ;;
      esac
      ;;
    'PATH_MAX_LEN')
      [[ "${val}" =~ ^(0|[1-9][0-9]*)$ ]] && (( val >= 12 && val <= 120 ))
      ;;
    *) return 1 ;;
  esac
}

# Purpose: Parse one non-executing UTF-8/LF KEY=value prompt.conf file into a caller associative array.
# In: file path, out_assoc_name; Out: stderr on error; Status: 0 parsed, 1 fail-closed.
# Globals: reads _PROMPT_KIT_DEFAULTS; Prereqs: file already trust-checked; Effects: populates out_assoc_name on success.
_prompt_kit_parse_conf() {
  local _pkc_file="$1" _pkc_out_name="$2"
  local -n _pkc_out="${_pkc_out_name}"
  local _pkc_raw='' _pkc_line='' _pkc_key='' _pkc_val='' _pkc_line_no=0
  local -A _pkc_staged=() _pkc_seen=()
  [[ -f "${_pkc_file}" && -r "${_pkc_file}" ]] \
    || _prompt_kit_warn "unreadable config: ${_pkc_file}" \
    || return 1
  if IFS= read -r -d '' _pkc_raw <"${_pkc_file}"; then
    _prompt_kit_warn "${_pkc_file}: NUL byte rejected"
    return 1
  fi
  if [[ "${_pkc_raw}" == $'\xef\xbb\xbf'* || "${_pkc_raw}" == *$'\r'* ]]; then
    _prompt_kit_warn "${_pkc_file}: BOM or CR rejected"
    return 1
  fi
  while IFS= read -r _pkc_line || [[ -n "${_pkc_line}" ]]; do
    _pkc_line_no=$(( _pkc_line_no + 1 ))
    [[ -z "${_pkc_line}" || "${_pkc_line}" == '#'* ]] && continue
    [[ "${_pkc_line}" == *'='* ]] \
      || _prompt_kit_warn "${_pkc_file}:${_pkc_line_no}: expected KEY=value" \
      || return 1
    _pkc_key="${_pkc_line%%=*}"
    _pkc_val="${_pkc_line#*=}"
    [[ "${_pkc_key}" =~ ^[A-Z][A-Z0-9_]*$ && -v "_PROMPT_KIT_DEFAULTS[${_pkc_key}]" ]] \
      || _prompt_kit_warn "${_pkc_file}:${_pkc_line_no}: unknown key ${_pkc_key}" \
      || return 1
    [[ ! -v "_pkc_seen[${_pkc_key}]" ]] \
      || _prompt_kit_warn "${_pkc_file}:${_pkc_line_no}: duplicate key ${_pkc_key}" \
      || return 1
    _prompt_kit_validate_value "${_pkc_key}" "${_pkc_val}" \
      || _prompt_kit_warn "${_pkc_file}:${_pkc_line_no}: invalid value for ${_pkc_key}" \
      || return 1
    _pkc_seen["${_pkc_key}"]=1
    _pkc_staged["${_pkc_key}"]="${_pkc_val}"
  done <"${_pkc_file}"
  _pkc_out=()
  for _pkc_key in "${!_pkc_staged[@]}"; do
    _pkc_out["${_pkc_key}"]="${_pkc_staged["${_pkc_key}"]}"
  done
}

# Purpose: Verify trust and source all internal prompt_kit leaf and binder modules.
# In: none; Out: stderr on error; Status: 0 loaded, 1 fail-closed.
# Globals: reads _PROMPT_KIT_ROOT, _PROMPT_KIT_MODULES; writes _PROMPT_KIT_LOADED, _PROMPT_KIT_MODES; Prereqs: _PROMPT_KIT_ROOT; Effects: sources lib/bash/*.sh.
_prompt_kit_load_modules() {
  local rel='' full=''
  local -a paths=()
  if [[ "${_PROMPT_KIT_LOADED}" == 'true' ]] && declare -F 'prompt_kit' >/dev/null 2>&1; then
    return 0
  fi
  paths=("${_PROMPT_KIT_ROOT}" "${_PROMPT_KIT_ROOT}/lib" "${_PROMPT_KIT_ROOT}/lib/bash" "${_PROMPT_KIT_ROOT}/prompt.conf")
  for rel in "${_PROMPT_KIT_MODULES[@]}"; do
    paths+=("${_PROMPT_KIT_ROOT}/${rel}")
  done
  _prompt_kit_preload_modes "${paths[@]}"
  for rel in "${_PROMPT_KIT_MODULES[@]}"; do
    full="${_PROMPT_KIT_ROOT}/${rel}"
    if ! _prompt_kit_trust_check "${full}" "${_PROMPT_KIT_ROOT}"; then
      _PROMPT_KIT_MODES=()
      return 1
    fi
    if ! builtin 'source' "${full}"; then
      _PROMPT_KIT_MODES=()
      _prompt_kit_warn "failed to source module: ${full}"
      return 1
    fi
  done
  _PROMPT_KIT_MODES=()
  _PROMPT_KIT_LOADED='true'
}

# Purpose: Populate PROMPT_KIT_CONFIG with built-in defaults if not yet initialized.
# In: none; Out: none; Status: 0.
# Globals: reads _PROMPT_KIT_DEFAULTS; writes PROMPT_KIT_CONFIG; Prereqs: none; Effects: initializes defaults.
_prompt_kit_seed_defaults() {
  local key=''
  if (( ${#PROMPT_KIT_CONFIG[@]} > 0 )); then
    return 0
  fi
  for key in "${!_PROMPT_KIT_DEFAULTS[@]}"; do
    PROMPT_KIT_CONFIG["${key}"]="${_PROMPT_KIT_DEFAULTS["${key}"]}"
  done
}

# Purpose: Atomically load layered config (defaults < PRESET < bundle conf < standalone XDG conf).
# In: none; Out: stderr on trust/parse error; Status: 0 applied, 1 fail-closed preserving prior state.
# Globals: reads _PROMPT_KIT_ROOT, _PROMPT_KIT_MODE, _PROMPT_KIT_DEFAULTS; writes PROMPT_KIT_CONFIG, _PROMPT_KIT_*; Prereqs: pk_composed.sh; Effects: updates config atomically.
_prompt_kit_load_all_config() {
  local bundle_conf="${_PROMPT_KIT_ROOT}/prompt.conf" xdg_conf='' xdg_dir=''
  local eff_preset='default' key='' val=''
  local loaded_bundle='' loaded_xdg=''
  local -A bundle_map=() xdg_map=() staged=()
  _prompt_kit_seed_defaults
  if [[ -e "${bundle_conf}" || -L "${bundle_conf}" ]]; then
    _prompt_kit_trust_check "${bundle_conf}" "${_PROMPT_KIT_ROOT}" || return 1
    _prompt_kit_parse_conf "${bundle_conf}" 'bundle_map' || return 1
    loaded_bundle="${bundle_conf}"
  fi
  if [[ "${_PROMPT_KIT_MODE}" == 'standalone' ]]; then
    if _prompt_kit_resolve_xdg_conf 'xdg_conf' && [[ -n "${xdg_conf}" ]]; then
      if [[ "${xdg_conf}" != "${bundle_conf}" ]] && [[ ! "${xdg_conf}" -ef "${bundle_conf}" ]]; then
        if [[ -e "${xdg_conf}" || -L "${xdg_conf}" ]]; then
          xdg_dir="${xdg_conf%/*}"
          _prompt_kit_trust_check "${xdg_conf}" "${xdg_dir}" || return 1
          _prompt_kit_parse_conf "${xdg_conf}" 'xdg_map' || return 1
          loaded_xdg="${xdg_conf}"
        fi
      fi
    fi
  fi
  if [[ -v 'bundle_map[PRESET]' ]]; then
    eff_preset="${bundle_map['PRESET']}"
  fi
  if [[ -v 'xdg_map[PRESET]' ]]; then
    eff_preset="${xdg_map['PRESET']}"
  fi
  for key in "${!_PROMPT_KIT_DEFAULTS[@]}"; do
    staged["${key}"]="${_PROMPT_KIT_DEFAULTS["${key}"]}"
  done
  staged['PRESET']="${eff_preset}"
  if declare -F 'pk_composed_preset_get' >/dev/null 2>&1; then
    if pk_composed_preset_get "${eff_preset}" 'PATH_STYLE' 'val'; then
      staged['PATH_STYLE']="${val}"
    fi
    for key in "${_PROMPT_KIT_FEAT_KEYS[@]}"; do
      if pk_composed_preset_get "${eff_preset}" "${key}" 'val'; then
        staged["${key}"]="${val}"
      fi
    done
  fi
  for key in "${!bundle_map[@]}"; do
    staged["${key}"]="${bundle_map["${key}"]}"
  done
  for key in "${!xdg_map[@]}"; do
    staged["${key}"]="${xdg_map["${key}"]}"
  done
  PROMPT_KIT_CONFIG=()
  for key in "${!staged[@]}"; do
    PROMPT_KIT_CONFIG["${key}"]="${staged["${key}"]}"
  done
  _PROMPT_KIT_BUNDLE_CONF="${loaded_bundle}"
  _PROMPT_KIT_XDG_CONF="${loaded_xdg}"
  _PROMPT_KIT_CONFIG_INITIALIZED='true'
  _PROMPT_KIT_CONFIG_REV=$(( _PROMPT_KIT_CONFIG_REV + 1 ))
}

# Purpose: Check whether _prompt_kit_precmd is currently attached to PROMPT_COMMAND.
# In: none; Out: none; Status: 0 attached, 1 detached.
# Globals: reads PROMPT_COMMAND; Prereqs: none; Effects: none.
_prompt_kit_hook_is_attached() {
  local item='' cur='' pc_ref='PROMPT_COMMAND'
  local re='(^|[;[:space:]])_prompt_kit_precmd($|[;[:space:]])'
  if [[ -v 'PROMPT_COMMAND' && "${PROMPT_COMMAND@a}" == *a* ]]; then
    for item in "${PROMPT_COMMAND[@]}"; do
      [[ "${item}" == '_prompt_kit_precmd' ]] && return 0
    done
    return 1
  fi
  cur="${!pc_ref:-}"
  [[ "${cur}" =~ ${re} ]]
}

# Purpose: Idempotently append _prompt_kit_precmd to PROMPT_COMMAND preserving scalar or array type.
# In: none; Out: none; Status: 0.
# Globals: reads/writes PROMPT_COMMAND; Prereqs: none; Effects: appends _prompt_kit_precmd.
_prompt_kit_hook_attach() {
  local cur='' trimmed='' next='' pc_ref='PROMPT_COMMAND'
  if _prompt_kit_hook_is_attached; then
    return 0
  fi
  if [[ -v 'PROMPT_COMMAND' && "${PROMPT_COMMAND@a}" == *a* ]]; then
    PROMPT_COMMAND+=('_prompt_kit_precmd')
    return 0
  fi
  cur="${!pc_ref:-}"
  trimmed="${cur%"${cur##*[![:space:]]}"}"
  if [[ -z "${trimmed}" ]]; then
    next='_prompt_kit_precmd'
  elif [[ "${trimmed}" == *';' ]]; then
    next="${trimmed} _prompt_kit_precmd"
  elif [[ "${cur}" == *$'\n' ]]; then
    next="${cur}_prompt_kit_precmd"
  else
    next="${trimmed}; _prompt_kit_precmd"
  fi
  printf -v "${pc_ref}" '%s' "${next}"
}

# Purpose: Idempotently remove strictly _prompt_kit_precmd from PROMPT_COMMAND preserving peer hooks and type.
# In: none; Out: none; Status: 0.
# Globals: reads/writes PROMPT_COMMAND; Prereqs: none; Effects: removes _prompt_kit_precmd.
_prompt_kit_hook_detach() {
  local item='' cur='' prev='' pc_ref='PROMPT_COMMAND'
  local re_only='^[[:space:]]*_prompt_kit_precmd[[:space:]]*$'
  local re_mid='^(.*);[[:space:]]*_prompt_kit_precmd[[:space:]]*;[[:space:]]*(.*)$'
  local re_mid_nl='^(.*)'$'\n''[[:space:]]*_prompt_kit_precmd[[:space:]]*'$'\n''(.*)$'
  local re_end='^(.*)[[:space:]]*(;|'$'\n'')[[:space:]]*_prompt_kit_precmd[[:space:]]*$'
  local re_start='^[[:space:]]*_prompt_kit_precmd[[:space:]]*(;|'$'\n'')[[:space:]]*(.*)$'
  local -a kept=()
  if [[ -v 'PROMPT_COMMAND' && "${PROMPT_COMMAND@a}" == *a* ]]; then
    for item in "${PROMPT_COMMAND[@]}"; do
      [[ "${item}" == '_prompt_kit_precmd' ]] && continue
      kept+=("${item}")
    done
    PROMPT_COMMAND=()
    for item in "${kept[@]}"; do
      PROMPT_COMMAND+=("${item}")
    done
    return 0
  fi
  cur="${!pc_ref:-}"
  while [[ "${cur}" != "${prev}" ]]; do
    prev="${cur}"
    if [[ "${cur}" =~ ${re_only} ]]; then
      cur=''
    elif [[ "${cur}" =~ ${re_mid} ]]; then
      cur="${BASH_REMATCH[1]}; ${BASH_REMATCH[2]}"
    elif [[ "${cur}" =~ ${re_mid_nl} ]]; then
      cur="${BASH_REMATCH[1]}"$'\n'"${BASH_REMATCH[2]}"
    elif [[ "${cur}" =~ ${re_end} ]]; then
      cur="${BASH_REMATCH[1]}"
    elif [[ "${cur}" =~ ${re_start} ]]; then
      cur="${BASH_REMATCH[2]}"
    fi
  done
  printf -v "${pc_ref}" '%s' "${cur}"
}

# Purpose: Render PS1 on each prompt cycle while preserving the foreground command exit status.
# In: none ($? from previous command); Out: none; Status: exact caller $?.
# Globals: reads _PROMPT_KIT_ACTIVE, PROMPT_KIT_CONFIG; writes PS1; Prereqs: pk_composed.sh; Effects: updates PS1.
_prompt_kit_precmd() {
  local _pk_rc="$?"
  local _pk_ps1=''
  if [[ "${_PROMPT_KIT_ACTIVE}" != 'true' ]] || [[ "${PROMPT_KIT_CONFIG['ENABLED']:-false}" != 'true' ]]; then
    return "${_pk_rc}"
  fi
  if pk_composed_build_prompt "${_pk_rc}" 'ps1' '_pk_ps1'; then
    PS1="${_pk_ps1}"
  fi
  return "${_pk_rc}"
}

# Purpose: Snapshot caller PS1 once, load modules and config, and activate if ENABLED=true.
# In: none; Out: stderr on error; Status: 0 ok, 1 fail-closed.
# Globals: reads/writes _PROMPT_KIT_*, PROMPT_KIT_CONFIG, PS1, PROMPT_COMMAND; Prereqs: trusted tree; Effects: activates prompt_kit when enabled.
_prompt_kit_bootstrap() {
  local ps1_out=''
  if [[ "$-" != *i* ]]; then
    return 0
  fi
  if [[ "${_PROMPT_KIT_PREV_PS1_SET}" != 'true' ]]; then
    _PROMPT_KIT_PREV_PS1="${PS1:-}"
    _PROMPT_KIT_PREV_PS1_SET='true'
  fi
  _prompt_kit_resolve_root || return 1
  _prompt_kit_load_modules || return 1
  _prompt_kit_load_all_config || return 1
  if [[ "${PROMPT_KIT_CONFIG['ENABLED']:-false}" != 'true' ]]; then
    _PROMPT_KIT_ACTIVE='false'
    _prompt_kit_hook_detach
    PS1="${_PROMPT_KIT_PREV_PS1}"
    return 0
  fi
  _PROMPT_KIT_ACTIVE='true'
  pk_composed_recompile || return 1
  _prompt_kit_hook_attach
  if pk_composed_build_prompt 0 'ps1' 'ps1_out'; then
    PS1="${ps1_out}"
  fi
}

# Purpose: Read a validated prompt_kit configuration key into an output variable or stdout.
# In: key, optional out_var; Out: stdout if 1 arg; Status: 0 ok, 1 invalid key or out_var.
# Globals: reads _PROMPT_KIT_DEFAULTS, PROMPT_KIT_CONFIG; Prereqs: none; Effects: sets out_var when given.
prompt_kit_config_get() {
  local _pkcfg_key="${1:-}" _pkcfg_val=''
  (( $# == 1 || $# == 2 )) || return 1
  [[ -n "${_pkcfg_key}" && -v "_PROMPT_KIT_DEFAULTS[${_pkcfg_key}]" ]] || return 1
  if [[ -v "PROMPT_KIT_CONFIG[${_pkcfg_key}]" ]]; then
    _pkcfg_val="${PROMPT_KIT_CONFIG["${_pkcfg_key}"]}"
  else
    _pkcfg_val="${_PROMPT_KIT_DEFAULTS["${_pkcfg_key}"]}"
  fi
  if (( $# == 2 )); then
    [[ "$2" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$2" != '_pkcfg_'* ]] || return 1
    printf -v "$2" '%s' "${_pkcfg_val}"
  else
    printf '%s\n' "${_pkcfg_val}"
  fi
}

# Purpose: Validate and update one prompt_kit configuration value strictly in session memory.
# In: key, value; Out: none; Status: 0 updated, 1 invalid key or value.
# Globals: writes PROMPT_KIT_CONFIG, _PROMPT_KIT_CONFIG_REV; Prereqs: none; Effects: updates session config.
prompt_kit_config_set() {
  local key="${1:-}" val="${2:-}"
  (( $# == 2 )) || return 1
  _prompt_kit_validate_value "${key}" "${val}" || return 1
  _prompt_kit_seed_defaults
  PROMPT_KIT_CONFIG["${key}"]="${val}"
  _PROMPT_KIT_CONFIG_REV=$(( _PROMPT_KIT_CONFIG_REV + 1 ))
}

# Purpose: Read prompt_kit runtime metadata into an output variable or stdout.
# In: state key, optional out_var; Out: stdout if 1 arg; Status: 0 ok, 1 invalid key or out_var.
# Globals: reads _PROMPT_KIT_*, PROMPT_COMMAND; Prereqs: none; Effects: sets out_var when given.
prompt_kit_state_get() {
  local _pkst_key="${1:-}" _pkst_val=''
  (( $# == 1 || $# == 2 )) || return 1
  case "${_pkst_key}" in
    'active') _pkst_val="${_PROMPT_KIT_ACTIVE}" ;;
    'mode') _pkst_val="${_PROMPT_KIT_MODE}" ;;
    'root') _pkst_val="${_PROMPT_KIT_ROOT}" ;;
    'loaded') _pkst_val="${_PROMPT_KIT_LOADED}" ;;
    'config_rev') _pkst_val="${_PROMPT_KIT_CONFIG_REV}" ;;
    'prev_ps1_set') _pkst_val="${_PROMPT_KIT_PREV_PS1_SET}" ;;
    'bundle_conf') _pkst_val="${_PROMPT_KIT_BUNDLE_CONF}" ;;
    'xdg_conf') _pkst_val="${_PROMPT_KIT_XDG_CONF}" ;;
    'hook_attached')
      if _prompt_kit_hook_is_attached; then
        _pkst_val='true'
      else
        _pkst_val='false'
      fi
      ;;
    *) return 1 ;;
  esac
  if (( $# == 2 )); then
    [[ "$2" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$2" != '_pkst_'* ]] || return 1
    printf -v "$2" '%s' "${_pkst_val}"
  else
    printf '%s\n' "${_pkst_val}"
  fi
}

# Purpose: Enable prompt_kit in an interactive shell (bootstrapping on first call or re-enabling live).
# In: none; Out: stderr on error; Status: 0 enabled/noop, 1 fail-closed.
# Globals: reads/writes _PROMPT_KIT_*, PROMPT_KIT_CONFIG, PS1, PROMPT_COMMAND; Prereqs: interactive shell; Effects: attaches hook and updates PS1.
prompt_kit_enable() {
  local ps1_out=''
  if [[ "$-" != *i* ]]; then
    return 0
  fi
  if [[ "${_PROMPT_KIT_CONFIG_INITIALIZED}" != 'true' ]]; then
    _PROMPT_KIT_MODE='standalone'
    _prompt_kit_bootstrap
    return "$?"
  fi
  if [[ "${_PROMPT_KIT_PREV_PS1_SET}" != 'true' ]]; then
    _PROMPT_KIT_PREV_PS1="${PS1:-}"
    _PROMPT_KIT_PREV_PS1_SET='true'
  fi
  _prompt_kit_load_modules || return 1
  PROMPT_KIT_CONFIG['ENABLED']='true'
  _PROMPT_KIT_CONFIG_REV=$(( _PROMPT_KIT_CONFIG_REV + 1 ))
  _PROMPT_KIT_ACTIVE='true'
  pk_composed_recompile || return 1
  _prompt_kit_hook_attach
  if pk_composed_build_prompt 0 'ps1' 'ps1_out'; then
    PS1="${ps1_out}"
  fi
}

# Purpose: Disable prompt_kit in session, detaching _prompt_kit_precmd and restoring prior PS1.
# In: none; Out: none; Status: 0.
# Globals: writes _PROMPT_KIT_ACTIVE, PROMPT_KIT_CONFIG, PS1, PROMPT_COMMAND; Prereqs: none; Effects: detaches hook and restores PS1.
prompt_kit_disable() {
  _prompt_kit_seed_defaults
  PROMPT_KIT_CONFIG['ENABLED']='false'
  _PROMPT_KIT_CONFIG_REV=$(( _PROMPT_KIT_CONFIG_REV + 1 ))
  _PROMPT_KIT_ACTIVE='false'
  _prompt_kit_hook_detach
  if [[ "${_PROMPT_KIT_PREV_PS1_SET}" == 'true' ]]; then
    PS1="${_PROMPT_KIT_PREV_PS1}"
  fi
}

# Purpose: Clear session overrides and atomically reload configuration from disk.
# In: none; Out: stderr on error; Status: 0 reloaded, 1 fail-closed preserving active state.
# Globals: reads/writes _PROMPT_KIT_*, PROMPT_KIT_CONFIG, PS1, PROMPT_COMMAND; Prereqs: trusted root; Effects: reloads config and updates hook/PS1.
prompt_kit_reload() {
  local ps1_out=''
  _prompt_kit_resolve_root || return 1
  _prompt_kit_load_modules || return 1
  _prompt_kit_load_all_config || return 1
  if [[ "${PROMPT_KIT_CONFIG['ENABLED']:-false}" != 'true' ]]; then
    _PROMPT_KIT_ACTIVE='false'
    _prompt_kit_hook_detach
    if [[ "${_PROMPT_KIT_PREV_PS1_SET}" == 'true' ]]; then
      PS1="${_PROMPT_KIT_PREV_PS1}"
    fi
    return 0
  fi
  _PROMPT_KIT_ACTIVE='true'
  pk_composed_recompile || return 1
  if [[ "$-" == *i* ]]; then
    _prompt_kit_hook_attach
    if pk_composed_build_prompt 0 'ps1' 'ps1_out'; then
      PS1="${ps1_out}"
    fi
  fi
}

# Purpose: Fully detach prompt_kit hooks, restore prior PS1, and unset session CLI.
# In: none; Out: none; Status: 0.
# Globals: resets _PROMPT_KIT_* lifecycle state; writes PS1, PROMPT_COMMAND; Prereqs: none; Effects: detaches hook, restores PS1, unsets prompt_kit.
prompt_kit_teardown() {
  _prompt_kit_hook_detach
  if [[ "${_PROMPT_KIT_PREV_PS1_SET}" == 'true' ]]; then
    PS1="${_PROMPT_KIT_PREV_PS1}"
  fi
  _PROMPT_KIT_ACTIVE='false'
  _PROMPT_KIT_LOADED='false'
  _PROMPT_KIT_PREV_PS1_SET='false'
  _PROMPT_KIT_CONFIG_INITIALIZED='false'
  unset -f prompt_kit 2>/dev/null || true
}

# Purpose: Host plugin render hook invoked by bashrc.d/modules/prompt.sh.
# In: none; Out: stderr on trust/load error; Status: 0 applied/disabled, 1 fail-closed.
# Globals: sets _PROMPT_KIT_MODE='integrated'; Prereqs: interactive shell; Effects: bootstraps integrated prompt_kit.
prompt_style_render() {
  if [[ "$-" != *i* ]]; then
    return 0
  fi
  _PROMPT_KIT_MODE='integrated'
  _prompt_kit_bootstrap
}

# Purpose: Host plugin teardown hook invoked by bashrc.d/modules/prompt.sh before style switches.
# In: none; Out: none; Status: 0.
# Globals: delegates to prompt_kit_teardown; Prereqs: none; Effects: cleans up prompt_kit session hooks.
prompt_style_teardown() {
  prompt_kit_teardown
}
