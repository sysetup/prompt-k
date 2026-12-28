#!/bin/bash
# pk_composed.sh - Version 1.0.0
# Created: 2026-12-28
# Defines five built-in prompt presets and binds context sensors, ASCII
# segment formatters, compiled layout plans, and semantic rendering into one pipeline.
#
# Usage:
#   builtin 'source' "${root}/lib/bash/pk_composed.sh"
#   pk_composed_apply_preset 'default'
#   pk_composed_build_prompt "$?" 'ps1' 'out_ps1'
#
# Features:
#   - Provides default, minimal, twoline, ops, and compact ASCII prompt presets
#   - Recompiles layout plans on config changes or narrow-terminal width transitions
#   - Executes strictly active sensors and renders PS1 or unwrapped plain previews
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Supported preset registry, preset profiles, and active compiled binder state.
declare -g -A _PK_COMPOSED_PRESETS=(
  ['default']=1
  ['minimal']=1
  ['twoline']=1
  ['ops']=1
  ['compact']=1
)
declare -g -A _PK_COMPOSED_PRESET_SHAPE=(
  ['default']='singleline'
  ['minimal']='singleline'
  ['twoline']='twoline'
  ['ops']='twoline'
  ['compact']='singleline'
)
declare -g -A _PK_COMPOSED_PRESET_SYMBOLS=(
  ['default']='ascii'
  ['minimal']='plain'
  ['twoline']='ascii'
  ['ops']='brackets'
  ['compact']='plain'
)
declare -g -A _PK_COMPOSED_PRESET_PATH_STYLE=(
  ['default']='short'
  ['minimal']='short'
  ['twoline']='short'
  ['ops']='short'
  ['compact']='basename'
)
declare -g -a _PK_COMPOSED_FEAT_KEYS=(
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
declare -g -A _PK_COMPOSED_PRESET_FEATS=(
  ['default']='FEAT_USERHOST,FEAT_CWD,FEAT_READONLY,FEAT_GIT,FEAT_GIT_DIRTY,FEAT_GIT_AHEAD_BEHIND,FEAT_EXIT_STATUS,FEAT_JOBS,FEAT_VENV,FEAT_SSH,FEAT_CHROOT,FEAT_CONTAINER,FEAT_ROOT_MARK'
  ['minimal']='FEAT_CWD,FEAT_GIT,FEAT_GIT_DIRTY,FEAT_EXIT_STATUS,FEAT_ROOT_MARK'
  ['twoline']='FEAT_USERHOST,FEAT_CWD,FEAT_READONLY,FEAT_GIT,FEAT_GIT_DIRTY,FEAT_GIT_AHEAD_BEHIND,FEAT_EXIT_STATUS,FEAT_JOBS,FEAT_VENV,FEAT_SSH,FEAT_CHROOT,FEAT_CONTAINER,FEAT_ROOT_MARK'
  ['ops']='FEAT_USERHOST,FEAT_CWD,FEAT_READONLY,FEAT_GIT,FEAT_GIT_DIRTY,FEAT_GIT_AHEAD_BEHIND,FEAT_EXIT_STATUS,FEAT_JOBS,FEAT_VENV,FEAT_SSH,FEAT_CHROOT,FEAT_CONTAINER,FEAT_TIME,FEAT_ROOT_MARK'
  ['compact']='FEAT_CWD,FEAT_READONLY,FEAT_GIT,FEAT_GIT_DIRTY,FEAT_EXIT_STATUS,FEAT_SSH,FEAT_ROOT_MARK'
)
declare -g -A _PK_COMPOSED_FALLBACK=(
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
declare -g -a _PK_COMPOSED_PLAN=()
_PK_COMPOSED_SENSORS_CSV=''
_PK_COMPOSED_EFF_SHAPE='singleline'
_PK_COMPOSED_EFF_SYMBOLS='ascii'
_PK_COMPOSED_PATH_STYLE='short'
_PK_COMPOSED_PATH_MAX_LEN=36
_PK_COMPOSED_ADAPTIVE='true'
_PK_COMPOSED_THRESHOLD=60
_PK_COMPOSED_NARROW='false'
_PK_COMPOSED_COLOR='true'
_PK_COMPOSED_THEME='auto'
_PK_COMPOSED_COLOR_ENV_KEY=''
_PK_COMPOSED_SYNCED_REV=-1
PK_COMPOSED_COMPILED='false'

# Purpose: Check whether a preset identifier exists in the built-in preset registry.
# In: preset name; Out: none; Status: 0 known, 1 unknown.
# Globals: reads _PK_COMPOSED_PRESETS; Prereqs: none; Effects: none.
pk_composed_is_preset() {
  (( $# == 1 )) || return 1
  [[ -n "$1" && -v "_PK_COMPOSED_PRESETS[$1]" ]]
}

# Purpose: Read a single preset default value (shape, symbols, path_style, or FEAT_*).
# In: preset name, key, optional out_var; Out: stdout if 2 args; Status: 0 ok, 1 invalid input.
# Globals: reads _PK_COMPOSED_PRESET_*; Prereqs: none; Effects: sets out_var when given.
pk_composed_preset_get() {
  local _pkp_preset="${1:-}" _pkp_key="${2:-}" _pkp_val='' _pkp_feats=''
  (( $# == 2 || $# == 3 )) || return 1
  pk_composed_is_preset "${_pkp_preset}" || return 1
  case "${_pkp_key}" in
    'PRESET') _pkp_val="${_pkp_preset}" ;;
    'SHAPE') _pkp_val="${_PK_COMPOSED_PRESET_SHAPE["${_pkp_preset}"]}" ;;
    'SYMBOLS') _pkp_val="${_PK_COMPOSED_PRESET_SYMBOLS["${_pkp_preset}"]}" ;;
    'PATH_STYLE') _pkp_val="${_PK_COMPOSED_PRESET_PATH_STYLE["${_pkp_preset}"]}" ;;
    'FEAT_'*)
      [[ -v "_PK_COMPOSED_FALLBACK[${_pkp_key}]" ]] || return 1
      _pkp_feats="${_PK_COMPOSED_PRESET_FEATS["${_pkp_preset}"]}"
      if [[ ",${_pkp_feats}," == *",${_pkp_key},"* ]]; then
        _pkp_val='true'
      else
        _pkp_val='false'
      fi
      ;;
    *) return 1 ;;
  esac
  if (( $# == 3 )); then
    [[ "$3" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$3" != '_pkp_'* ]] || return 1
    printf -v "$3" '%s' "${_pkp_val}"
  else
    printf '%s\n' "${_pkp_val}"
  fi
}

# Purpose: Read an effective config setting from prompt_kit_config_get or local fallback.
# In: key, out_var; Out: none; Status: 0 ok, 1 unknown key.
# Globals: reads _PK_COMPOSED_FALLBACK, optional prompt_kit_config_get; Prereqs: none; Effects: sets out_var.
_pk_composed_setting() {
  local _pks_key="$1" _pks_out="$2" _pks_val=''
  if declare -F 'prompt_kit_config_get' >/dev/null 2>&1; then
    prompt_kit_config_get "${_pks_key}" '_pks_val' || _pks_val=''
  fi
  if [[ -z "${_pks_val}" ]]; then
    [[ -v "_PK_COMPOSED_FALLBACK[${_pks_key}]" ]] || return 1
    _pks_val="${_PK_COMPOSED_FALLBACK["${_pks_key}"]}"
  fi
  printf -v "${_pks_out}" '%s' "${_pks_val}"
}

# Purpose: Resolve active terminal column count safely as a non-negative integer.
# In: out_var; Out: none; Status: 0.
# Globals: reads COLUMNS; Prereqs: none; Effects: sets out_var.
_pk_composed_columns() {
  local _pkcol_val="${COLUMNS:-0}"
  if [[ ! "${_pkcol_val}" =~ ^[0-9]+$ ]]; then
    _pkcol_val=0
  fi
  printf -v "$1" '%s' "${_pkcol_val}"
}

# Purpose: Compute current narrow-width boolean for given adaptive policy and threshold.
# In: adaptive (true|false), columns, threshold, out_var; Out: none; Status: 0.
# Globals: none; Prereqs: none; Effects: sets out_var to true or false.
_pk_composed_is_narrow() {
  local _pkn_adaptive="$1" _pkn_cols="$2" _pkn_thresh="$3" _pkn_val='false'
  if [[ "${_pkn_adaptive}" == 'true' ]] && (( _pkn_cols > 0 && _pkn_cols < _pkn_thresh )); then
    _pkn_val='true'
  fi
  printf -v "$4" '%s' "${_pkn_val}"
}

# Purpose: Build comma-separated enabled FEAT_* list from active settings.
# In: out_var; Out: none; Status: 0.
# Globals: reads _PK_COMPOSED_FEAT_KEYS; Prereqs: _pk_composed_setting; Effects: sets out_var.
_pk_composed_collect_features_csv() {
  local _pkf_key='' _pkf_val='' _pkf_csv=''
  for _pkf_key in "${_PK_COMPOSED_FEAT_KEYS[@]}"; do
    _pk_composed_setting "${_pkf_key}" '_pkf_val' || _pkf_val='false'
    if [[ "${_pkf_val}" == 'true' ]]; then
      _pkf_csv+="${_pkf_csv:+,}${_pkf_key}"
    fi
  done
  printf -v "$1" '%s' "${_pkf_csv}"
}

# Purpose: Apply a built-in named preset to active settings and recompile the pipeline.
# In: preset name; Out: none; Status: 0 applied, 1 unknown preset or compile failure.
# Globals: writes _PK_COMPOSED_FALLBACK, optional prompt_kit_config_set; Prereqs: leaf modules; Effects: updates active preset and compiled plan.
pk_composed_apply_preset() {
  local preset="${1:-}" path_style='' key='' val='' has_setter='false'
  (( $# == 1 )) || return 1
  pk_composed_is_preset "${preset}" || return 1
  if declare -F 'prompt_kit_config_set' >/dev/null 2>&1; then
    has_setter='true'
  fi
  path_style="${_PK_COMPOSED_PRESET_PATH_STYLE["${preset}"]}"
  _PK_COMPOSED_FALLBACK['PRESET']="${preset}"
  _PK_COMPOSED_FALLBACK['SHAPE']='inherit'
  _PK_COMPOSED_FALLBACK['SYMBOLS']='inherit'
  _PK_COMPOSED_FALLBACK['PATH_STYLE']="${path_style}"
  if [[ "${has_setter}" == 'true' ]]; then
    prompt_kit_config_set 'PRESET' "${preset}" || return 1
    prompt_kit_config_set 'SHAPE' 'inherit' || return 1
    prompt_kit_config_set 'SYMBOLS' 'inherit' || return 1
    prompt_kit_config_set 'PATH_STYLE' "${path_style}" || return 1
  fi
  for key in "${_PK_COMPOSED_FEAT_KEYS[@]}"; do
    pk_composed_preset_get "${preset}" "${key}" 'val' || return 1
    _PK_COMPOSED_FALLBACK["${key}"]="${val}"
    if [[ "${has_setter}" == 'true' ]]; then
      prompt_kit_config_set "${key}" "${val}" || return 1
    fi
  done
  pk_composed_recompile
}

# Purpose: Compile layout plan, sensor list, and semantic palette from active configuration.
# In: none; Out: none; Status: 0 compiled, 1 prerequisite or compilation failure.
# Globals: reads COLUMNS, NO_COLOR, TERM, COLORTERM; writes _PK_COMPOSED_*, PK_COMPOSED_COMPILED; Prereqs: pk_layout.sh, pk_render.sh; Effects: updates compiled prompt pipeline.
pk_composed_recompile() {
  local preset='' shape='' symbols='' eff_shape='' eff_symbols=''
  local theme='' color='' adaptive='' threshold=60 path_style='' path_max_len=36
  local cols=0 narrow='false' features_csv='' rev=''
  declare -F 'pk_context_collect' >/dev/null 2>&1 || return 1
  declare -F 'pk_segments_render' >/dev/null 2>&1 || return 1
  declare -F 'pk_layout_compile' >/dev/null 2>&1 || return 1
  declare -F 'pk_render_resolve_palette' >/dev/null 2>&1 || return 1
  declare -F 'pk_render_plan' >/dev/null 2>&1 || return 1
  _pk_composed_setting 'PRESET' 'preset' || return 1
  pk_composed_is_preset "${preset}" || preset='default'
  _pk_composed_setting 'SHAPE' 'shape' || return 1
  _pk_composed_setting 'SYMBOLS' 'symbols' || return 1
  _pk_composed_setting 'THEME' 'theme' || return 1
  _pk_composed_setting 'COLOR' 'color' || return 1
  _pk_composed_setting 'ADAPTIVE_WIDTH' 'adaptive' || return 1
  _pk_composed_setting 'NARROW_THRESHOLD' 'threshold' || return 1
  _pk_composed_setting 'PATH_STYLE' 'path_style' || return 1
  _pk_composed_setting 'PATH_MAX_LEN' 'path_max_len' || return 1
  if [[ "${shape}" == 'inherit' ]]; then
    eff_shape="${_PK_COMPOSED_PRESET_SHAPE["${preset}"]}"
  else
    eff_shape="${shape}"
  fi
  if [[ "${symbols}" == 'inherit' ]]; then
    eff_symbols="${_PK_COMPOSED_PRESET_SYMBOLS["${preset}"]}"
  else
    eff_symbols="${symbols}"
  fi
  _pk_composed_columns 'cols'
  _pk_composed_is_narrow "${adaptive}" "${cols}" "${threshold}" 'narrow'
  _pk_composed_collect_features_csv 'features_csv'
  pk_layout_compile "${eff_shape}" "${eff_symbols}" "${cols}" "${threshold}" "${features_csv}" "${adaptive}" || return 1
  pk_layout_get_plan '_PK_COMPOSED_PLAN' || return 1
  pk_layout_get_sensors '_PK_COMPOSED_SENSORS_CSV' || return 1
  pk_render_resolve_palette "${theme}" "${color}" || true
  _PK_COMPOSED_EFF_SHAPE="${eff_shape}"
  _PK_COMPOSED_EFF_SYMBOLS="${eff_symbols}"
  _PK_COMPOSED_PATH_STYLE="${path_style}"
  _PK_COMPOSED_PATH_MAX_LEN="${path_max_len}"
  _PK_COMPOSED_ADAPTIVE="${adaptive}"
  _PK_COMPOSED_THRESHOLD="${threshold}"
  _PK_COMPOSED_NARROW="${narrow}"
  _PK_COMPOSED_COLOR="${color}"
  _PK_COMPOSED_THEME="${theme}"
  _PK_COMPOSED_COLOR_ENV_KEY="${NO_COLOR:+1}|${TERM:-}|${COLORTERM:-}"
  if declare -F 'prompt_kit_state_get' >/dev/null 2>&1; then
    prompt_kit_state_get 'config_rev' 'rev' || rev=''
    [[ "${rev}" =~ ^[0-9]+$ ]] && _PK_COMPOSED_SYNCED_REV="${rev}"
  fi
  PK_COMPOSED_COMPILED='true'
}

# Purpose: Render one compiled layout plan against freshly collected context into out_var.
# In: last_rc, mode (ps1|plain), symbols, path_style, path_max_len, sensors_csv, plan_array_name, out_var; Out: none; Status: 0 ok, 1 error.
# Globals: reads leaf APIs; Prereqs: pk_context, pk_segments, pk_render; Effects: sets out_var.
_pk_composed_execute_plan() {
  local _pkb_rc="$1" _pkb_mode="$2" _pkb_sym="$3" _pkb_pstyle="$4" _pkb_pmax="$5"
  local _pkb_sensors="$6" _pkb_plan_name="$7" _pkb_out="$8"
  local -n _pkb_plan="${_pkb_plan_name}"
  local _pkb_item='' _pkb_rest='' _pkb_seg='' _pkb_flags=''
  local _pkb_text='' _pkb_slot='' _pkb_wrap='false' _pkb_ssh_only='false'
  local _pkb_compact='false' _pkb_dirty_f='false' _pkb_ab_f='false' _pkb_root_f='false'
  local _pkb_v1='' _pkb_v2='' _pkb_v3='' _pkb_v4='' _pkb_v5='' _pkb_v6='' _pkb_v7=''
  local -a _pkb_stream=()
  pk_context_reset
  pk_context_collect "${_pkb_rc}" "${_pkb_sensors}" "${_pkb_pstyle}" "${_pkb_pmax}" || return 1
  for _pkb_item in "${_pkb_plan[@]}"; do
    if [[ "${_pkb_item}" != 'seg:'* ]]; then
      _pkb_stream+=("${_pkb_item}")
      continue
    fi
    _pkb_rest="${_pkb_item#seg:}"
    _pkb_seg="${_pkb_rest%%:*}"
    _pkb_flags="${_pkb_rest#*:}"
    _pkb_text=''
    _pkb_slot='NONE'
    case "${_pkb_seg}" in
      'exit_status')
        pk_context_get 'exit_status' '_pkb_v1' || _pkb_v1=0
        if [[ "${_pkb_v1}" =~ ^[0-9]+$ ]] && (( _pkb_v1 > 0 )); then
          pk_segments_render 'exit_status' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'time')
        pk_context_get 'time' '_pkb_v1' || _pkb_v1=''
        if [[ -n "${_pkb_v1}" ]]; then
          pk_segments_render 'time' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'container')
        pk_context_get 'container' '_pkb_v1' || _pkb_v1=''
        if [[ -n "${_pkb_v1}" && "${_pkb_v1}" != 'false' ]]; then
          pk_segments_render 'container' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'chroot')
        pk_context_get 'chroot' '_pkb_v1' || _pkb_v1=''
        if [[ -n "${_pkb_v1}" ]]; then
          pk_segments_render 'chroot' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'ssh')
        pk_context_get 'ssh' '_pkb_v1' || _pkb_v1='false'
        if [[ "${_pkb_v1}" == 'true' ]]; then
          pk_segments_render 'ssh' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'userhost')
        _pkb_wrap='false'
        _pkb_ssh_only='false'
        [[ ",${_pkb_flags}," == *',wrap,'* ]] && _pkb_wrap='true'
        [[ ",${_pkb_flags}," == *',ssh_only,'* ]] && _pkb_ssh_only='true'
        pk_context_get 'user' '_pkb_v1' || _pkb_v1=''
        pk_context_get 'host' '_pkb_v2' || _pkb_v2=''
        pk_context_get 'is_root' '_pkb_v3' || _pkb_v3='false'
        if [[ "${_pkb_ssh_only}" == 'true' ]]; then
          pk_context_get 'ssh' '_pkb_v4' || _pkb_v4='false'
        else
          _pkb_v4='false'
        fi
        if ! pk_segments_render 'userhost' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' \
          "${_pkb_v1}" "${_pkb_v2}" "${_pkb_v3}" "${_pkb_v4}" "${_pkb_ssh_only}" "${_pkb_wrap}"; then
          return 1
        fi
        ;;
      'cwd')
        _pkb_wrap='false'
        _pkb_compact='false'
        [[ ",${_pkb_flags}," == *',wrap,'* ]] && _pkb_wrap='true'
        [[ ",${_pkb_flags}," == *',compact,'* ]] && _pkb_compact='true'
        if [[ "${_pkb_compact}" == 'true' ]]; then
          pk_context_get 'cwd_base' '_pkb_v1' || _pkb_v1=''
        else
          pk_context_get 'cwd_display' '_pkb_v1' || _pkb_v1=''
        fi
        if ! pk_segments_render 'cwd' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' \
          "${_pkb_v1}" "${_pkb_wrap}"; then
          return 1
        fi
        ;;
      'readonly')
        pk_context_get 'readonly' '_pkb_v1' || _pkb_v1='false'
        if [[ "${_pkb_v1}" == 'true' ]]; then
          pk_segments_render 'readonly' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'git')
        _pkb_dirty_f='false'
        _pkb_ab_f='false'
        [[ ",${_pkb_flags}," == *',dirty,'* ]] && _pkb_dirty_f='true'
        [[ ",${_pkb_flags}," == *',ab,'* ]] && _pkb_ab_f='true'
        pk_context_get 'git_ref' '_pkb_v1' || _pkb_v1=''
        if [[ -n "${_pkb_v1}" ]]; then
          if [[ "${_pkb_dirty_f}" == 'true' ]]; then
            pk_context_get 'git_dirty' '_pkb_v2' || _pkb_v2='false'
            pk_context_get 'git_staged' '_pkb_v3' || _pkb_v3=0
            pk_context_get 'git_unstaged' '_pkb_v4' || _pkb_v4=0
            pk_context_get 'git_untracked' '_pkb_v5' || _pkb_v5=0
          else
            _pkb_v2='false'
            _pkb_v3=0
            _pkb_v4=0
            _pkb_v5=0
          fi
          if [[ "${_pkb_ab_f}" == 'true' ]]; then
            pk_context_get 'git_ahead' '_pkb_v6' || _pkb_v6=0
            pk_context_get 'git_behind' '_pkb_v7' || _pkb_v7=0
          else
            _pkb_v6=0
            _pkb_v7=0
          fi
          if ! pk_segments_render 'git' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' \
            "${_pkb_v1}" "${_pkb_v2}" "${_pkb_v3}" "${_pkb_v4}" "${_pkb_v5}" "${_pkb_v6}" "${_pkb_v7}"; then
            return 1
          fi
        fi
        ;;
      'venv')
        pk_context_get 'venv' '_pkb_v1' || _pkb_v1=''
        if [[ -n "${_pkb_v1}" ]]; then
          pk_segments_render 'venv' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'jobs')
        pk_context_get 'jobs' '_pkb_v1' || _pkb_v1=0
        if [[ "${_pkb_v1}" =~ ^[0-9]+$ ]] && (( _pkb_v1 > 0 )); then
          pk_segments_render 'jobs' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' "${_pkb_v1}" || return 1
        fi
        ;;
      'prompt_mark')
        _pkb_root_f='false'
        _pkb_v1='false'
        if [[ "${_pkb_flags}" == 'root_mark' ]]; then
          _pkb_root_f='true'
          pk_context_get 'is_root' '_pkb_v1' || _pkb_v1='false'
        fi
        if ! pk_segments_render 'prompt_mark' "${_pkb_sym}" "${_pkb_mode}" '_pkb_text' '_pkb_slot' \
          "${_pkb_v1}" "${_pkb_root_f}"; then
          return 1
        fi
        ;;
      *) return 1 ;;
    esac
    if [[ -n "${_pkb_text}" ]]; then
      _pkb_stream+=("tok:${_pkb_slot}:${_pkb_text}")
    fi
  done
  pk_render_plan "${_pkb_mode}" "${_pkb_out}" "${_pkb_stream[@]}"
}

# Purpose: Build the complete PS1 or plain preview string from active state or an optional preset override.
# In: last_rc, mode (ps1|plain), out_var, optional preset_override; Out: none; Status: 0 ok, 1 error.
# Globals: reads COLUMNS, NO_COLOR, TERM, COLORTERM, _PK_COMPOSED_*; Prereqs: leaf modules; Effects: sets out_var without mutating live state on preset_override.
pk_composed_build_prompt() {
  local _pkbp_rc="${1:-}" _pkbp_mode="${2:-}" _pkbp_out="${3:-}" _pkbp_preset="${4:-}"
  local _pkbp_cols=0 _pkbp_narrow='false' _pkbp_env_key='' _pkbp_rev='' _pkbp_need_compile='false'
  local _pkbp_shape='' _pkbp_sym='' _pkbp_pstyle='' _pkbp_feats='' _pkbp_sensors='' _pkbp_ret=0
  local -a _pkbp_tmp_plan=()
  (( $# == 3 || $# == 4 )) || return 1
  [[ "${_pkbp_rc}" =~ ^[0-9]+$ ]] || return 1
  case "${_pkbp_mode}" in
    'ps1' | 'plain') ;;
    *) return 1 ;;
  esac
  [[ "${_pkbp_out}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "${_pkbp_out}" != '_pkbp_'* && "${_pkbp_out}" != '_pkb_'* ]] || return 1
  if [[ -n "${_pkbp_preset}" ]]; then
    pk_composed_is_preset "${_pkbp_preset}" || return 1
    if [[ "${PK_COMPOSED_COMPILED}" != 'true' ]]; then
      pk_composed_recompile || return 1
    fi
    _pkbp_env_key="${NO_COLOR:+1}|${TERM:-}|${COLORTERM:-}"
    if [[ "${_pkbp_env_key}" != "${_PK_COMPOSED_COLOR_ENV_KEY}" ]]; then
      pk_render_resolve_palette "${_PK_COMPOSED_THEME}" "${_PK_COMPOSED_COLOR}" || true
      _PK_COMPOSED_COLOR_ENV_KEY="${_pkbp_env_key}"
    fi
    _pk_composed_columns '_pkbp_cols'
    _pkbp_shape="${_PK_COMPOSED_PRESET_SHAPE["${_pkbp_preset}"]}"
    _pkbp_sym="${_PK_COMPOSED_PRESET_SYMBOLS["${_pkbp_preset}"]}"
    _pkbp_pstyle="${_PK_COMPOSED_PRESET_PATH_STYLE["${_pkbp_preset}"]}"
    _pkbp_feats="${_PK_COMPOSED_PRESET_FEATS["${_pkbp_preset}"]}"
    if ! pk_layout_compile "${_pkbp_shape}" "${_pkbp_sym}" "${_pkbp_cols}" "${_PK_COMPOSED_THRESHOLD}" \
      "${_pkbp_feats}" "${_PK_COMPOSED_ADAPTIVE}"; then
      return 1
    fi
    pk_layout_get_plan '_pkbp_tmp_plan' || return 1
    pk_layout_get_sensors '_pkbp_sensors' || return 1
    if ! _pk_composed_execute_plan "${_pkbp_rc}" "${_pkbp_mode}" "${_pkbp_sym}" "${_pkbp_pstyle}" \
      "${_PK_COMPOSED_PATH_MAX_LEN}" "${_pkbp_sensors}" '_pkbp_tmp_plan' "${_pkbp_out}"; then
      _pkbp_ret=1
    fi
    pk_composed_recompile || true
    return "${_pkbp_ret}"
  fi
  if declare -F 'prompt_kit_state_get' >/dev/null 2>&1; then
    prompt_kit_state_get 'config_rev' '_pkbp_rev' || _pkbp_rev=''
  fi
  _pk_composed_columns '_pkbp_cols'
  _pk_composed_is_narrow "${_PK_COMPOSED_ADAPTIVE}" "${_pkbp_cols}" "${_PK_COMPOSED_THRESHOLD}" '_pkbp_narrow'
  _pkbp_env_key="${NO_COLOR:+1}|${TERM:-}|${COLORTERM:-}"
  if [[ "${PK_COMPOSED_COMPILED}" != 'true' || "${_pkbp_narrow}" != "${_PK_COMPOSED_NARROW}" ]]; then
    _pkbp_need_compile='true'
  elif [[ -n "${_pkbp_rev}" && "${_pkbp_rev}" =~ ^[0-9]+$ ]]; then
    if (( _pkbp_rev != _PK_COMPOSED_SYNCED_REV )); then
      _pkbp_need_compile='true'
    fi
  fi
  if [[ "${_pkbp_need_compile}" == 'true' ]]; then
    pk_composed_recompile || return 1
  elif [[ "${_pkbp_env_key}" != "${_PK_COMPOSED_COLOR_ENV_KEY}" ]]; then
    pk_render_resolve_palette "${_PK_COMPOSED_THEME}" "${_PK_COMPOSED_COLOR}" || true
    _PK_COMPOSED_COLOR_ENV_KEY="${_pkbp_env_key}"
  fi
  _pk_composed_execute_plan "${_pkbp_rc}" "${_pkbp_mode}" "${_PK_COMPOSED_EFF_SYMBOLS}" \
    "${_PK_COMPOSED_PATH_STYLE}" "${_PK_COMPOSED_PATH_MAX_LEN}" "${_PK_COMPOSED_SENSORS_CSV}" \
    '_PK_COMPOSED_PLAN' "${_pkbp_out}"
}
