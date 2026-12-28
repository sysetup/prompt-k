#!/bin/bash
# pk_render.sh - Version 1.0.0
# Created: 2026-12-28
# Resolves semantic ANSI color palettes via runtime host theme integration or
# built-in standalone palettes and encodes PS1 and plain preview streams.
#
# Usage:
#   builtin 'source' "${root}/lib/bash/pk_render.sh"
#   pk_render_resolve_palette 'auto' 'true'
#   pk_render_token 'PRIMARY' 'user@host' 'ps1' 'styled'
#   pk_render_plan 'ps1' 'out_ps1' 'sep:NONE: ' 'tok:PRIMARY:user@host' 'lit:NONE: '
#
# Features:
#   - Enforces NO_COLOR, empty/dumb TERM, and color kill-switches unconditionally
#   - Adapts runtime host THEME_COLORS when present or falls back to standalone palettes
#   - Wraps PS1 ANSI escapes in \[...\] and emits unwrapped raw ANSI for plain previews
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Semantic slot registries, built-in standalone palettes, and active render state.
declare -g -a _PK_RENDER_SLOTS=(
  'PRIMARY'
  'SECONDARY'
  'ACCENT'
  'MUTED'
  'CONTEXT'
  'ERROR'
  'SUCCESS'
  'WARN'
)
declare -g -A _PK_RENDER_VALID_SLOTS=(
  ['PRIMARY']=1
  ['SECONDARY']=1
  ['ACCENT']=1
  ['MUTED']=1
  ['CONTEXT']=1
  ['ERROR']=1
  ['SUCCESS']=1
  ['WARN']=1
  ['NONE']=1
)
declare -g -A _PK_RENDER_PALETTE_MONO=(
  ['PRIMARY']='1;37'
  ['SECONDARY']='0;37'
  ['ACCENT']='2;37'
  ['MUTED']='0;37'
  ['CONTEXT']='0;37'
  ['ERROR']='1;37'
  ['SUCCESS']='1;37'
  ['WARN']='2;37'
)
declare -g -A _PK_RENDER_PALETTE_GREEN=(
  ['PRIMARY']='0;32'
  ['SECONDARY']='2;32'
  ['ACCENT']='2;32'
  ['MUTED']='2;32'
  ['CONTEXT']='2;32'
  ['ERROR']='1;31'
  ['SUCCESS']='0;32'
  ['WARN']='2;32'
)
declare -g -A _PK_RENDER_PALETTE_OCEAN=(
  ['PRIMARY']='0;34'
  ['SECONDARY']='2;34'
  ['ACCENT']='2;34'
  ['MUTED']='2;34'
  ['CONTEXT']='2;34'
  ['ERROR']='1;31'
  ['SUCCESS']='0;34'
  ['WARN']='2;34'
)
declare -g -A _PK_RENDER_PALETTE_CYBERPUNK=(
  ['PRIMARY']='0;36'
  ['SECONDARY']='0;34'
  ['ACCENT']='0;33'
  ['MUTED']='0;90'
  ['CONTEXT']='0;35'
  ['ERROR']='0;31'
  ['SUCCESS']='0;36'
  ['WARN']='0;33'
)
declare -g -A PK_RENDER_PALETTE=()
PK_RENDER_COLOR_ACTIVE='false'
PK_RENDER_COLOR_DEPTH=0
PK_RENDER_THEME_SOURCE='none'
PK_RENDER_THEME_NAME='auto'
_PK_RENDER_COLOR_KEY=''
_PK_RENDER_COLOR_DEPTH_CACHE=0

# Purpose: Clear active palette slots and mark color rendering inactive.
# In: none; Out: none; Status: 0.
# Globals: reads _PK_RENDER_SLOTS; writes PK_RENDER_PALETTE, PK_RENDER_COLOR_ACTIVE, PK_RENDER_COLOR_DEPTH; Prereqs: none; Effects: clears active palette.
_pk_render_clear_palette() {
  local slot=''
  PK_RENDER_PALETTE=()
  for slot in "${_PK_RENDER_SLOTS[@]}"; do
    PK_RENDER_PALETTE["${slot}"]=''
  done
  PK_RENDER_COLOR_ACTIVE='false'
  PK_RENDER_COLOR_DEPTH=0
}

# Purpose: Probe terminal ANSI color capability honoring NO_COLOR and dumb TERM.
# In: none; Out: none; Status: 0 supported, 1 unsupported.
# Globals: reads NO_COLOR, TERM, COLORTERM; writes PK_RENDER_COLOR_DEPTH, _PK_RENDER_COLOR_KEY, _PK_RENDER_COLOR_DEPTH_CACHE; Prereqs: optional theme_supports_color or tput; Effects: updates depth cache.
_pk_render_probe_color() {
  local cur_term="${TERM:-}" cur_colorterm="${COLORTERM:-}"
  local cache_key='' tput_colors='' depth_ref='THEME_COLOR_DEPTH' host_depth=''
  if [[ -n "${NO_COLOR:-}" || -z "${cur_term}" || "${cur_term}" == 'dumb' ]]; then
    PK_RENDER_COLOR_DEPTH=0
    return 1
  fi
  if declare -F 'theme_supports_color' >/dev/null 2>&1; then
    if ! theme_supports_color; then
      PK_RENDER_COLOR_DEPTH=0
      return 1
    fi
    host_depth="${!depth_ref:-}"
    if [[ "${host_depth}" =~ ^[0-9]+$ ]] && (( host_depth > 0 )); then
      PK_RENDER_COLOR_DEPTH="${host_depth}"
    else
      PK_RENDER_COLOR_DEPTH=8
    fi
    return 0
  fi
  cache_key="${cur_term}|${cur_colorterm}"
  if [[ "${_PK_RENDER_COLOR_KEY}" != "${cache_key}" ]]; then
    _PK_RENDER_COLOR_KEY="${cache_key}"
    _PK_RENDER_COLOR_DEPTH_CACHE=0
    if command -v 'tput' >/dev/null 2>&1 && tput 'setaf' 1 >/dev/null 2>&1; then
      tput_colors="$(tput 'colors' 2>/dev/null)" || tput_colors=''
      if [[ "${cur_colorterm}" == 'truecolor' || "${cur_colorterm}" == '24bit' ]]; then
        _PK_RENDER_COLOR_DEPTH_CACHE=16777216
      elif [[ "${tput_colors}" =~ ^[0-9]+$ ]]; then
        if (( tput_colors >= 256 )); then
          _PK_RENDER_COLOR_DEPTH_CACHE=256
        elif (( tput_colors >= 16 )); then
          _PK_RENDER_COLOR_DEPTH_CACHE=16
        elif (( tput_colors >= 8 )); then
          _PK_RENDER_COLOR_DEPTH_CACHE=8
        else
          _PK_RENDER_COLOR_DEPTH_CACHE=0
        fi
      else
        _PK_RENDER_COLOR_DEPTH_CACHE=8
      fi
    fi
  fi
  PK_RENDER_COLOR_DEPTH="${_PK_RENDER_COLOR_DEPTH_CACHE}"
  (( PK_RENDER_COLOR_DEPTH > 0 ))
}

# Purpose: Load a built-in standalone 8-slot palette into PK_RENDER_PALETTE.
# In: built-in palette name (mono|green|ocean|cyberpunk); Out: none; Status: 0 loaded, 1 unknown.
# Globals: reads _PK_RENDER_SLOTS, _PK_RENDER_PALETTE_*; writes PK_RENDER_PALETTE; Prereqs: none; Effects: populates PK_RENDER_PALETTE.
_pk_render_load_builtin() {
  local name="$1" slot=''
  local -A staged=()
  case "${name}" in
    'mono')
      for slot in "${_PK_RENDER_SLOTS[@]}"; do
        staged["${slot}"]="${_PK_RENDER_PALETTE_MONO["${slot}"]}"
      done
      ;;
    'green')
      for slot in "${_PK_RENDER_SLOTS[@]}"; do
        staged["${slot}"]="${_PK_RENDER_PALETTE_GREEN["${slot}"]}"
      done
      ;;
    'ocean')
      for slot in "${_PK_RENDER_SLOTS[@]}"; do
        staged["${slot}"]="${_PK_RENDER_PALETTE_OCEAN["${slot}"]}"
      done
      ;;
    'cyberpunk')
      for slot in "${_PK_RENDER_SLOTS[@]}"; do
        staged["${slot}"]="${_PK_RENDER_PALETTE_CYBERPUNK["${slot}"]}"
      done
      ;;
    *) return 1 ;;
  esac
  PK_RENDER_PALETTE=()
  for slot in "${_PK_RENDER_SLOTS[@]}"; do
    PK_RENDER_PALETTE["${slot}"]="${staged["${slot}"]}"
  done
}

# Purpose: Read host THEME_COLORS into PK_RENDER_PALETTE via theme_get or indirect expansion.
# In: none; Out: none; Status: 0 active host colors, 1 unavailable/invalid, 2 host colorless (THEME=0).
# Globals: reads _PK_RENDER_SLOTS, optional theme_get/THEME_COLORS; writes PK_RENDER_PALETTE; Prereqs: host theme.sh; Effects: populates PK_RENDER_PALETTE.
_pk_render_load_host() {
  local slot='' sgr='' ref='' any_active='false' has_getter='false'
  local sgr_re='^[0-9;]*$'
  local -A staged=()
  declare -p 'THEME_COLORS' >/dev/null 2>&1 || return 1
  if declare -F 'theme_get' >/dev/null 2>&1; then
    has_getter='true'
  fi
  for slot in "${_PK_RENDER_SLOTS[@]}"; do
    sgr=''
    if [[ "${has_getter}" == 'true' ]]; then
      theme_get "${slot}" 'sgr' || sgr=''
    else
      ref="THEME_COLORS[${slot}]"
      sgr="${!ref:-}"
    fi
    [[ "${sgr}" =~ ${sgr_re} ]] || return 1
    staged["${slot}"]="${sgr}"
    [[ -n "${sgr}" ]] && any_active='true'
  done
  if [[ "${any_active}" == 'false' ]]; then
    _pk_render_clear_palette
    return 2
  fi
  if [[ -z "${staged['SUCCESS']}" ]]; then
    staged['SUCCESS']="${staged['PRIMARY']}"
  fi
  if [[ -z "${staged['WARN']}" ]]; then
    staged['WARN']="${staged['ACCENT']}"
  fi
  PK_RENDER_PALETTE=()
  for slot in "${_PK_RENDER_SLOTS[@]}"; do
    PK_RENDER_PALETTE["${slot}"]="${staged["${slot}"]}"
  done
  return 0
}

# Purpose: Check whether a named palette file exists under the active host theme root.
# In: theme name; Out: none; Status: 0 exists and readable, 1 absent.
# Globals: reads _THEME_ROOT, _bashrc_d_root, HOME; Prereqs: none; Effects: none.
_pk_render_host_has_palette() {
  local name="$1" root_ref='_THEME_ROOT' brc_ref='_bashrc_d_root' root=''
  root="${!root_ref:-}"
  if [[ -z "${root}" ]]; then
    root="${!brc_ref:-}"
  fi
  if [[ -z "${root}" && -n "${HOME:-}" && "${HOME}" == /* ]]; then
    root="${HOME%/}/.bashrc.d"
  fi
  [[ -n "${root}" && -r "${root%/}/custom.d/color_palettes/${name}.conf" ]]
}

# Purpose: Resolve active semantic palette applying kill-switches and host or standalone fallback.
# In: theme_name (auto|none|0|<name>), optional color_enabled (true|false); Out: none; Status: 0 resolved, 1 invalid input or fallback for unknown name.
# Globals: reads NO_COLOR, TERM, COLORTERM, optional host theme API; writes PK_RENDER_*; Prereqs: none; Effects: updates active palette state.
pk_render_resolve_palette() {
  local theme="${1:-}" color_enabled="${2:-true}" host_rc=0
  (( $# == 1 || $# == 2 )) || return 1
  case "${color_enabled}" in
    'true' | 'false') ;;
    *) return 1 ;;
  esac
  if [[ "${theme}" != 'auto' && "${theme}" != 'none' && "${theme}" != 0 ]]; then
    if (( ${#theme} > 64 )) || [[ ! "${theme}" =~ ^[a-z0-9][a-z0-9_]*$ ]]; then
      return 1
    fi
  fi
  if [[ -n "${NO_COLOR:-}" || -z "${TERM:-}" || "${TERM}" == 'dumb' ]] \
    || [[ "${color_enabled}" == 'false' || "${theme}" == 'none' || "${theme}" == 0 ]]; then
    _pk_render_clear_palette
    PK_RENDER_THEME_SOURCE='none'
    PK_RENDER_THEME_NAME="${theme}"
    return 0
  fi
  if ! _pk_render_probe_color; then
    _pk_render_clear_palette
    PK_RENDER_THEME_SOURCE='none'
    PK_RENDER_THEME_NAME="${theme}"
    return 0
  fi
  if [[ "${theme}" == 'auto' ]]; then
    if declare -F 'theme_supports_color' >/dev/null 2>&1; then
      _pk_render_load_host || host_rc="$?"
      if (( host_rc == 0 )); then
        PK_RENDER_COLOR_ACTIVE='true'
        PK_RENDER_THEME_SOURCE='host'
        PK_RENDER_THEME_NAME='auto'
        return 0
      elif (( host_rc == 2 )); then
        PK_RENDER_THEME_SOURCE='host'
        PK_RENDER_THEME_NAME='auto'
        return 0
      fi
    fi
    _pk_render_load_builtin 'mono'
    PK_RENDER_COLOR_ACTIVE='true'
    PK_RENDER_THEME_SOURCE='builtin'
    PK_RENDER_THEME_NAME='mono'
    return 0
  fi
  if declare -F 'theme_apply' >/dev/null 2>&1 && _pk_render_host_has_palette "${theme}"; then
    theme_apply "${theme}" || true
    _pk_render_load_host || host_rc="$?"
    if (( host_rc == 0 )); then
      PK_RENDER_COLOR_ACTIVE='true'
      PK_RENDER_THEME_SOURCE='host'
      PK_RENDER_THEME_NAME="${theme}"
      return 0
    elif (( host_rc == 2 )); then
      PK_RENDER_THEME_SOURCE='host'
      PK_RENDER_THEME_NAME="${theme}"
      return 0
    fi
  fi
  if _pk_render_load_builtin "${theme}"; then
    PK_RENDER_COLOR_ACTIVE='true'
    PK_RENDER_THEME_SOURCE='builtin'
    PK_RENDER_THEME_NAME="${theme}"
    return 0
  fi
  _pk_render_load_builtin 'mono'
  PK_RENDER_COLOR_ACTIVE='true'
  PK_RENDER_THEME_SOURCE='builtin'
  PK_RENDER_THEME_NAME='mono'
  return 1
}

# Purpose: Encode one text token with its semantic ANSI color for ps1 or plain output.
# In: slot, text, mode (ps1|plain), out_var; Out: none; Status: 0 ok, 1 invalid args.
# Globals: reads _PK_RENDER_VALID_SLOTS, PK_RENDER_COLOR_ACTIVE, PK_RENDER_PALETTE; Prereqs: none; Effects: sets out_var.
pk_render_token() {
  local _pkr_tok_slot='' _pkr_tok_sgr=''
  (( $# == 4 )) || return 1
  _pkr_tok_slot="$1"
  [[ -n "${_pkr_tok_slot}" && -v "_PK_RENDER_VALID_SLOTS[${_pkr_tok_slot}]" ]] || return 1
  case "$3" in
    'ps1' | 'plain') ;;
    *) return 1 ;;
  esac
  [[ "$4" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$4" != '_pkr_tok_'* ]] || return 1
  if [[ -z "$2" ]]; then
    printf -v "$4" '%s' ''
    return 0
  fi
  if [[ "${PK_RENDER_COLOR_ACTIVE}" != 'true' || "${_pkr_tok_slot}" == 'NONE' ]]; then
    printf -v "$4" '%s' "$2"
    return 0
  fi
  _pkr_tok_sgr="${PK_RENDER_PALETTE["${_pkr_tok_slot}"]:-}"
  if [[ -z "${_pkr_tok_sgr}" ]]; then
    printf -v "$4" '%s' "$2"
    return 0
  fi
  if [[ "$3" == 'ps1' ]]; then
    printf -v "$4" '%s' "\\[\\033[${_pkr_tok_sgr}m\\]$2\\[\\033[0m\\]"
  else
    printf -v "$4" '%s' $'\033['"${_pkr_tok_sgr}"'m'"$2"$'\033[0m'
  fi
}

# Purpose: Assemble a sequence of rendered token and chrome directives into one prompt string.
# In: mode (ps1|plain), out_var, stream items (lit|sep|tok|end:<slot>:<text>, nl); Out: none; Status: 0 ok, 1 invalid args or directive.
# Globals: reads PK_RENDER_* via pk_render_token; Prereqs: none; Effects: sets out_var.
pk_render_plan() {
  local _pkr_mode='' _pkr_out_var='' _pkr_item='' _pkr_kind='' _pkr_rest='' _pkr_slot='' _pkr_text=''
  local _pkr_buf='' _pkr_piece='' _pkr_sep_slot='NONE' _pkr_sep_text='' _pkr_has_tok='false'
  (( $# >= 2 )) || return 1
  _pkr_mode="$1"
  _pkr_out_var="$2"
  case "${_pkr_mode}" in
    'ps1' | 'plain') ;;
    *) return 1 ;;
  esac
  [[ "${_pkr_out_var}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "${_pkr_out_var}" != '_pkr_'* ]] || return 1
  shift 2
  for _pkr_item in "$@"; do
    if [[ "${_pkr_item}" == 'nl' ]]; then
      _pkr_buf+=$'\n'
      _pkr_has_tok='false'
      _pkr_sep_slot='NONE'
      _pkr_sep_text=''
      continue
    fi
    [[ "${_pkr_item}" == *':'*':'* ]] || return 1
    _pkr_kind="${_pkr_item%%:*}"
    _pkr_rest="${_pkr_item#*:}"
    _pkr_slot="${_pkr_rest%%:*}"
    _pkr_text="${_pkr_rest#*:}"
    case "${_pkr_kind}" in
      'sep')
        [[ -n "${_pkr_slot}" && -v "_PK_RENDER_VALID_SLOTS[${_pkr_slot}]" ]] || return 1
        _pkr_sep_slot="${_pkr_slot}"
        _pkr_sep_text="${_pkr_text}"
        ;;
      'lit')
        pk_render_token "${_pkr_slot}" "${_pkr_text}" "${_pkr_mode}" '_pkr_piece' || return 1
        _pkr_buf+="${_pkr_piece}"
        ;;
      'tok')
        [[ -z "${_pkr_text}" ]] && continue
        if [[ "${_pkr_has_tok}" == 'true' && -n "${_pkr_sep_text}" ]]; then
          pk_render_token "${_pkr_sep_slot}" "${_pkr_sep_text}" "${_pkr_mode}" '_pkr_piece' || return 1
          _pkr_buf+="${_pkr_piece}"
        fi
        pk_render_token "${_pkr_slot}" "${_pkr_text}" "${_pkr_mode}" '_pkr_piece' || return 1
        _pkr_buf+="${_pkr_piece}"
        _pkr_has_tok='true'
        ;;
      'end')
        if [[ "${_pkr_has_tok}" == 'true' && -n "${_pkr_text}" ]]; then
          pk_render_token "${_pkr_slot}" "${_pkr_text}" "${_pkr_mode}" '_pkr_piece' || return 1
          _pkr_buf+="${_pkr_piece}"
        fi
        ;;
      *) return 1 ;;
    esac
  done
  printf -v "${_pkr_out_var}" '%s' "${_pkr_buf}"
}

# Purpose: Read active renderer metadata or resolved semantic slot SGR into an output variable or stdout.
# In: key (color_active|color_depth|theme_source|theme_name|slot), optional out_var; Out: stdout if 1 arg; Status: 0 ok, 1 invalid key or out_var.
# Globals: reads PK_RENDER_*; Prereqs: none; Effects: sets out_var when given.
pk_render_get() {
  local _pkr_key="${1:-}" _pkr_val=''
  (( $# == 1 || $# == 2 )) || return 1
  case "${_pkr_key}" in
    'color_active') _pkr_val="${PK_RENDER_COLOR_ACTIVE}" ;;
    'color_depth') _pkr_val="${PK_RENDER_COLOR_DEPTH}" ;;
    'theme_source') _pkr_val="${PK_RENDER_THEME_SOURCE}" ;;
    'theme_name') _pkr_val="${PK_RENDER_THEME_NAME}" ;;
    *)
      [[ -n "${_pkr_key}" && "${_pkr_key}" != 'NONE' && -v "_PK_RENDER_VALID_SLOTS[${_pkr_key}]" ]] || return 1
      _pkr_val="${PK_RENDER_PALETTE["${_pkr_key}"]:-}"
      ;;
  esac
  if (( $# == 2 )); then
    [[ "$2" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$2" != '_pkr_'* ]] || return 1
    printf -v "$2" '%s' "${_pkr_val}"
  else
    printf '%s\n' "${_pkr_val}"
  fi
}
