#!/bin/bash
# pk_layout.sh - Version 1.0.0
# Created: 2026-12-28
# Compiles prompt layout shapes, strict ASCII symbol profiles, active features,
# and narrow-terminal shedding rules into flat render and sensor plans.
#
# Usage:
#   builtin 'source' "${root}/lib/bash/pk_layout.sh"
#   pk_layout_compile 'singleline' 'ascii' 120 60 'FEAT_USERHOST,FEAT_CWD,FEAT_GIT'
#   pk_layout_get_sensors 'sensors_csv'
#   pk_layout_get_plan 'plan_copy'
#
# Features:
#   - Compiles singleline, twoline, and boxed layouts with printable ASCII chrome only
#   - Sheds Tier-3 segments and compacts cwd when adaptive narrow width triggers
#   - Deduplicates active sensor lists so disabled features perform zero probes
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Supported shape, symbol, and feature registries plus compiled flat layout arrays.
declare -g -A _PK_LAYOUT_SHAPES=(
  ['singleline']=1
  ['twoline']=1
  ['boxed']=1
)
declare -g -A _PK_LAYOUT_SYMBOLS=(
  ['ascii']=1
  ['brackets']=1
  ['plain']=1
)
declare -g -A _PK_LAYOUT_VALID_FEATURES=(
  ['FEAT_USERHOST']=1
  ['FEAT_USERHOST_SSH_ONLY']=1
  ['FEAT_CWD']=1
  ['FEAT_READONLY']=1
  ['FEAT_GIT']=1
  ['FEAT_GIT_DIRTY']=1
  ['FEAT_GIT_AHEAD_BEHIND']=1
  ['FEAT_EXIT_STATUS']=1
  ['FEAT_JOBS']=1
  ['FEAT_VENV']=1
  ['FEAT_SSH']=1
  ['FEAT_CHROOT']=1
  ['FEAT_CONTAINER']=1
  ['FEAT_TIME']=1
  ['FEAT_ROOT_MARK']=1
)
declare -g -a PK_LAYOUT_PLAN=()
declare -g -a PK_LAYOUT_SENSORS=()
_PK_LAYOUT_NARROW='false'
_PK_LAYOUT_EFFECTIVE_SHAPE='singleline'
_PK_LAYOUT_EFFECTIVE_SYMBOLS='ascii'

# Purpose: Check whether a layout shape identifier is supported.
# In: shape name; Out: none; Status: 0 valid, 1 invalid.
# Globals: reads _PK_LAYOUT_SHAPES; Prereqs: none; Effects: none.
pk_layout_is_shape() {
  (( $# == 1 )) || return 1
  [[ -n "$1" && -v "_PK_LAYOUT_SHAPES[$1]" ]]
}

# Purpose: Check whether an ASCII symbol profile identifier is supported.
# In: symbols profile name; Out: none; Status: 0 valid, 1 invalid.
# Globals: reads _PK_LAYOUT_SYMBOLS; Prereqs: none; Effects: none.
pk_layout_is_symbols() {
  (( $# == 1 )) || return 1
  [[ -n "$1" && -v "_PK_LAYOUT_SYMBOLS[$1]" ]]
}

# Purpose: Compile shape, symbol profile, width policy, and features into flat plan and sensor arrays.
# In: shape, symbols, columns, narrow_threshold (40..200), features_csv, optional adaptive_width (true|false); Out: none; Status: 0 ok, 1 invalid input.
# Globals: reads _PK_LAYOUT_* registries; writes PK_LAYOUT_PLAN, PK_LAYOUT_SENSORS, _PK_LAYOUT_* state; Prereqs: none; Effects: updates compiled layout atomically.
pk_layout_compile() {
  local shape="${1:-}" symbols="${2:-}" columns="${3:-}" threshold="${4:-}"
  local features_csv="${5:-}" adaptive="${6:-true}"
  local narrow='false' eff_shape='' wrap='false'
  local token='' seg='' flags=''
  local -a tokens=() order=() staged_plan=() staged_sensors=()
  local -A feat=() seen_sensor=()
  (( $# == 5 || $# == 6 )) || return 1
  pk_layout_is_shape "${shape}" || return 1
  pk_layout_is_symbols "${symbols}" || return 1
  [[ "${columns}" =~ ^[0-9]+$ ]] || return 1
  [[ "${threshold}" =~ ^[0-9]+$ ]] || return 1
  (( threshold >= 40 && threshold <= 200 )) || return 1
  case "${adaptive}" in
    'true' | 'false') ;;
    *) return 1 ;;
  esac
  if [[ -n "${features_csv}" ]]; then
    IFS=',' read -r -a tokens <<<"${features_csv}"
    for token in "${tokens[@]}"; do
      [[ -z "${token}" ]] && continue
      [[ -v "_PK_LAYOUT_VALID_FEATURES[${token}]" ]] || return 1
      feat["${token}"]=1
    done
  fi
  if [[ "${adaptive}" == 'true' ]] && (( columns > 0 && columns < threshold )); then
    narrow='true'
  fi
  if [[ "${narrow}" == 'true' ]]; then
    eff_shape='singleline'
    unset 'feat[FEAT_TIME]' 'feat[FEAT_CONTAINER]' 'feat[FEAT_JOBS]' 'feat[FEAT_VENV]'
  else
    eff_shape="${shape}"
  fi
  if [[ "${symbols}" == 'brackets' || "${eff_shape}" == 'twoline' || "${eff_shape}" == 'boxed' ]]; then
    wrap='true'
  fi
  if [[ "${symbols}" == 'brackets' ]]; then
    order=('time' 'container' 'chroot' 'ssh' 'userhost' 'cwd' 'readonly' 'git' 'venv' 'jobs' 'exit_status')
  else
    order=('exit_status' 'time' 'container' 'chroot' 'ssh' 'userhost' 'cwd' 'readonly' 'git' 'venv' 'jobs')
  fi
  if [[ "${eff_shape}" == 'twoline' && "${symbols}" == 'brackets' ]]; then
    staged_plan+=('lit:MUTED:+-')
  elif [[ "${eff_shape}" == 'twoline' || "${eff_shape}" == 'boxed' ]]; then
    staged_plan+=('lit:MUTED:+--')
  fi
  if [[ "${eff_shape}" == 'boxed' ]]; then
    staged_plan+=('sep:MUTED:--')
  elif [[ "${symbols}" == 'brackets' ]]; then
    staged_plan+=('sep:MUTED:-')
  else
    staged_plan+=('sep:NONE: ')
  fi
  for seg in "${order[@]}"; do
    flags=''
    case "${seg}" in
      'exit_status')
        [[ -v 'feat[FEAT_EXIT_STATUS]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[exit_status]' ]]; then
          seen_sensor['exit_status']=1
          staged_sensors+=('exit_status')
        fi
        ;;
      'time')
        [[ -v 'feat[FEAT_TIME]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[time]' ]]; then
          seen_sensor['time']=1
          staged_sensors+=('time')
        fi
        ;;
      'container')
        [[ -v 'feat[FEAT_CONTAINER]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[container]' ]]; then
          seen_sensor['container']=1
          staged_sensors+=('container')
        fi
        ;;
      'chroot')
        [[ -v 'feat[FEAT_CHROOT]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[chroot]' ]]; then
          seen_sensor['chroot']=1
          staged_sensors+=('chroot')
        fi
        ;;
      'ssh')
        [[ -v 'feat[FEAT_SSH]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[ssh]' ]]; then
          seen_sensor['ssh']=1
          staged_sensors+=('ssh')
        fi
        ;;
      'userhost')
        [[ -v 'feat[FEAT_USERHOST]' ]] || continue
        [[ "${wrap}" == 'true' ]] && flags='wrap'
        if [[ -v 'feat[FEAT_USERHOST_SSH_ONLY]' ]]; then
          flags="${flags:+${flags},}ssh_only"
          if [[ ! -v 'seen_sensor[ssh]' ]]; then
            seen_sensor['ssh']=1
            staged_sensors+=('ssh')
          fi
        fi
        [[ -z "${flags}" ]] && flags='none'
        if [[ ! -v 'seen_sensor[userhost]' ]]; then
          seen_sensor['userhost']=1
          staged_sensors+=('userhost')
        fi
        ;;
      'cwd')
        [[ -v 'feat[FEAT_CWD]' ]] || continue
        [[ "${wrap}" == 'true' ]] && flags='wrap'
        if [[ "${narrow}" == 'true' ]]; then
          flags="${flags:+${flags},}compact"
        fi
        [[ -z "${flags}" ]] && flags='none'
        if [[ ! -v 'seen_sensor[cwd]' ]]; then
          seen_sensor['cwd']=1
          staged_sensors+=('cwd')
        fi
        ;;
      'readonly')
        [[ -v 'feat[FEAT_READONLY]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[readonly]' ]]; then
          seen_sensor['readonly']=1
          staged_sensors+=('readonly')
        fi
        ;;
      'git')
        [[ -v 'feat[FEAT_GIT]' ]] || continue
        if [[ ! -v 'seen_sensor[git]' ]]; then
          seen_sensor['git']=1
          staged_sensors+=('git')
        fi
        if [[ -v 'feat[FEAT_GIT_DIRTY]' ]]; then
          flags='dirty'
          if [[ ! -v 'seen_sensor[git_dirty]' ]]; then
            seen_sensor['git_dirty']=1
            staged_sensors+=('git_dirty')
          fi
        fi
        if [[ -v 'feat[FEAT_GIT_AHEAD_BEHIND]' ]]; then
          flags="${flags:+${flags},}ab"
          if [[ ! -v 'seen_sensor[git_ahead_behind]' ]]; then
            seen_sensor['git_ahead_behind']=1
            staged_sensors+=('git_ahead_behind')
          fi
        fi
        [[ -z "${flags}" ]] && flags='none'
        ;;
      'venv')
        [[ -v 'feat[FEAT_VENV]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[venv]' ]]; then
          seen_sensor['venv']=1
          staged_sensors+=('venv')
        fi
        ;;
      'jobs')
        [[ -v 'feat[FEAT_JOBS]' ]] || continue
        flags='none'
        if [[ ! -v 'seen_sensor[jobs]' ]]; then
          seen_sensor['jobs']=1
          staged_sensors+=('jobs')
        fi
        ;;
    esac
    staged_plan+=("seg:${seg}:${flags}")
  done
  if [[ "${eff_shape}" == 'boxed' ]]; then
    staged_plan+=('end:MUTED:--+')
  fi
  if [[ "${eff_shape}" == 'twoline' || "${eff_shape}" == 'boxed' ]]; then
    staged_plan+=('nl')
    if [[ "${symbols}" == 'brackets' ]]; then
      staged_plan+=('lit:MUTED:+-')
    else
      staged_plan+=('lit:MUTED:+--')
    fi
  else
    staged_plan+=('sep:NONE: ')
  fi
  if [[ -v 'feat[FEAT_ROOT_MARK]' ]]; then
    staged_plan+=('seg:prompt_mark:root_mark')
    if [[ ! -v 'seen_sensor[root_mark]' ]]; then
      seen_sensor['root_mark']=1
      staged_sensors+=('root_mark')
    fi
  else
    staged_plan+=('seg:prompt_mark:none')
  fi
  staged_plan+=('lit:NONE: ')
  PK_LAYOUT_PLAN=()
  for token in "${staged_plan[@]}"; do
    PK_LAYOUT_PLAN+=("${token}")
  done
  PK_LAYOUT_SENSORS=()
  for token in "${staged_sensors[@]}"; do
    PK_LAYOUT_SENSORS+=("${token}")
  done
  _PK_LAYOUT_NARROW="${narrow}"
  _PK_LAYOUT_EFFECTIVE_SHAPE="${eff_shape}"
  _PK_LAYOUT_EFFECTIVE_SYMBOLS="${symbols}"
}

# Purpose: Read the compiled layout plan into a caller array variable or stdout.
# In: optional out_array_var; Out: stdout if 0 args; Status: 0 ok, 1 invalid out_array_var.
# Globals: reads PK_LAYOUT_PLAN; Prereqs: none; Effects: assigns caller array when given.
pk_layout_get_plan() {
  (( $# <= 1 )) || return 1
  if (( $# == 1 )); then
    [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$1" != '_pkl_'* ]] || return 1
    local -n _pkl_dst="$1"
    local _pkl_item=''
    _pkl_dst=()
    for _pkl_item in "${PK_LAYOUT_PLAN[@]}"; do
      _pkl_dst+=("${_pkl_item}")
    done
  elif (( ${#PK_LAYOUT_PLAN[@]} > 0 )); then
    printf '%s\n' "${PK_LAYOUT_PLAN[@]}"
  fi
}

# Purpose: Read the deduplicated active sensor list as comma-separated text.
# In: optional out_var; Out: stdout if 0 args; Status: 0 ok, 1 invalid out_var.
# Globals: reads PK_LAYOUT_SENSORS; Prereqs: none; Effects: sets out_var when given.
pk_layout_get_sensors() {
  local _pkl_sensor='' _pkl_csv=''
  (( $# <= 1 )) || return 1
  for _pkl_sensor in "${PK_LAYOUT_SENSORS[@]}"; do
    _pkl_csv+="${_pkl_csv:+,}${_pkl_sensor}"
  done
  if (( $# == 1 )); then
    [[ "$1" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$1" != '_pkl_'* ]] || return 1
    printf -v "$1" '%s' "${_pkl_csv}"
  else
    printf '%s\n' "${_pkl_csv}"
  fi
}
