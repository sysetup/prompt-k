#!/bin/bash
# pk_segments.sh - Version 1.0.0
# Created: 2026-12-28
# Provides two-pass promptvars sanitization and decoupled printable ASCII
# segment formatters for interactive Bash prompts.
#
# Usage:
#   builtin 'source' "${root}/lib/bash/pk_segments.sh"
#   pk_segments_sanitize "${raw}" 'ps1' 'safe_out'
#   pk_segments_render 'git' 'ascii' 'ps1' 'seg_text' 'seg_slot' 'main' 'true' 0 1 0 1 0
#
# Features:
#   - Strips ASCII control and UTF-8 C1 escape sequences and applies two-pass promptvars escaping
#   - Renders 12 decoupled printable ASCII prompt segments across ascii, brackets, and plain profiles
#   - Emits empty text for inactive segments so callers omit wrapper chrome cleanly
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Canonical renderable segment registry (zero lateral module dependencies).
declare -g -A _PK_SEGMENTS_KNOWN=(
  ['exit_status']=1
  ['time']=1
  ['container']=1
  ['chroot']=1
  ['ssh']=1
  ['userhost']=1
  ['cwd']=1
  ['readonly']=1
  ['git']=1
  ['venv']=1
  ['jobs']=1
  ['prompt_mark']=1
)

# Purpose: Check whether a segment identifier exists in the segment registry.
# In: segment name; Out: none; Status: 0 known, 1 unknown.
# Globals: reads _PK_SEGMENTS_KNOWN; Prereqs: none; Effects: none.
pk_segments_is_known() {
  (( $# == 1 )) || return 1
  [[ -n "$1" && -v "_PK_SEGMENTS_KNOWN[$1]" ]]
}

# Purpose: Strip control and UTF-8 C1 escapes and neutralize promptvars expansion in dynamic text.
# In: raw string, mode (ps1|plain), out_var; Out: none; Status: 0 ok, 1 invalid args.
# Globals: reads shopt promptvars; Prereqs: none; Effects: sets out_var.
pk_segments_sanitize() {
  local _pks_san_val='' _pks_san_prev=''
  local _pks_san_bs=$'\\' _pks_san_rbs=$'\\\\\\\\' _pks_san_dbs=$'\\\\'
  local _pks_san_dl='$' _pks_san_rdl='\\$'
  local _pks_san_bt='`' _pks_san_rbt='\\`'
  local _pks_san_dq='"' _pks_san_rdq='\\"'
  (( $# == 3 )) || return 1
  case "$2" in
    'ps1' | 'plain') ;;
    *) return 1 ;;
  esac
  [[ "$3" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$3" != '_pks_san_'* ]] || return 1
  _pks_san_val="$1"
  while [[ "${_pks_san_val}" != "${_pks_san_prev}" ]]; do
    _pks_san_prev="${_pks_san_val}"
    _pks_san_val="${_pks_san_val//[[:cntrl:]]/}"
    _pks_san_val="${_pks_san_val//$'\xc2'[$'\x80'-$'\x9f']/}"
  done
  if [[ "$2" == 'ps1' ]]; then
    if shopt -q promptvars; then
      _pks_san_val="${_pks_san_val//"${_pks_san_bs}"/"${_pks_san_rbs}"}"
      _pks_san_val="${_pks_san_val//"${_pks_san_dl}"/"${_pks_san_rdl}"}"
      _pks_san_val="${_pks_san_val//"${_pks_san_bt}"/"${_pks_san_rbt}"}"
      _pks_san_val="${_pks_san_val//"${_pks_san_dq}"/"${_pks_san_rdq}"}"
    else
      _pks_san_val="${_pks_san_val//"${_pks_san_bs}"/"${_pks_san_dbs}"}"
    fi
  fi
  printf -v "$3" '%s' "${_pks_san_val}"
}

# Purpose: Format a single segment and its semantic color slot from caller-supplied inputs.
# In: segment, symbols (ascii|brackets|plain), mode (ps1|plain), out_text_var, out_slot_var, segment args...; Out: none; Status: 0 ok, 1 invalid args.
# Globals: reads _PK_SEGMENTS_KNOWN; Prereqs: none; Effects: sets out_text_var and out_slot_var.
pk_segments_render() {
  local _pks_seg='' _pks_sym='' _pks_mode='' _pks_out_text='' _pks_out_slot=''
  local _pks_text='' _pks_slot='NONE' _pks_clean='' _pks_clean2=''
  local _pks_dirty_mark='' _pks_ab_mark='' _pks_status=''
  local _pks_rc='' _pks_jobs='' _pks_staged=0 _pks_unstaged=0 _pks_untracked=0 _pks_ahead=0 _pks_behind=0
  (( $# >= 5 )) || return 1
  _pks_seg="$1"
  _pks_sym="$2"
  _pks_mode="$3"
  _pks_out_text="$4"
  _pks_out_slot="$5"
  pk_segments_is_known "${_pks_seg}" || return 1
  case "${_pks_sym}" in
    'ascii' | 'brackets' | 'plain') ;;
    *) return 1 ;;
  esac
  case "${_pks_mode}" in
    'ps1' | 'plain') ;;
    *) return 1 ;;
  esac
  [[ "${_pks_out_text}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "${_pks_out_text}" != '_pks_'* ]] || return 1
  [[ "${_pks_out_slot}" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "${_pks_out_slot}" != '_pks_'* ]] || return 1
  [[ "${_pks_out_text}" != "${_pks_out_slot}" ]] || return 1
  shift 5
  case "${_pks_seg}" in
    'exit_status')
      _pks_rc="${1:-0}"
      if [[ "${_pks_rc}" =~ ^[0-9]+$ ]] && (( _pks_rc > 0 )); then
        _pks_text="[err:${_pks_rc}]"
        _pks_slot='ERROR'
      fi
      ;;
    'time')
      if [[ -n "${1:-}" ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          _pks_text="[${_pks_clean}]"
          _pks_slot='MUTED'
        fi
      fi
      ;;
    'container')
      if [[ -n "${1:-}" && "$1" != 'false' ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          case "$1" in
            'true' | 1 | 'ctr') _pks_text='[ctr]' ;;
            *) _pks_text="[ctr:${_pks_clean}]" ;;
          esac
          _pks_slot='CONTEXT'
        fi
      fi
      ;;
    'chroot')
      if [[ -n "${1:-}" ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          _pks_text="(${_pks_clean})"
          _pks_slot='CONTEXT'
        fi
      fi
      ;;
    'ssh')
      if [[ "${1:-}" == 'true' ]]; then
        _pks_text='[ssh]'
        _pks_slot='WARN'
      fi
      ;;
    'userhost')
      if [[ "${5:-false}" == 'true' && "${4:-false}" != 'true' && "${3:-false}" != 'true' ]]; then
        _pks_text=''
      elif [[ -n "${1:-}" ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        pk_segments_sanitize "${2:-}" "${_pks_mode}" '_pks_clean2' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          if [[ -n "${_pks_clean2}" ]]; then
            _pks_text="${_pks_clean}@${_pks_clean2}"
          else
            _pks_text="${_pks_clean}"
          fi
          if [[ "${6:-false}" == 'true' ]]; then
            _pks_text="[${_pks_text}]"
          fi
          if [[ "${3:-false}" == 'true' ]]; then
            _pks_slot='ERROR'
          else
            _pks_slot='PRIMARY'
          fi
        fi
      fi
      ;;
    'cwd')
      if [[ -n "${1:-}" ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          if [[ "${2:-false}" == 'true' ]]; then
            _pks_text="[${_pks_clean}]"
          else
            _pks_text="${_pks_clean}"
          fi
          _pks_slot='ACCENT'
        fi
      fi
      ;;
    'readonly')
      if [[ "${1:-}" == 'true' ]]; then
        _pks_text='[ro]'
        _pks_slot='WARN'
      fi
      ;;
    'git')
      if [[ -n "${1:-}" ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          [[ "${3:-0}" =~ ^[0-9]+$ ]] && _pks_staged="$3"
          [[ "${4:-0}" =~ ^[0-9]+$ ]] && _pks_unstaged="$4"
          [[ "${5:-0}" =~ ^[0-9]+$ ]] && _pks_untracked="$5"
          [[ "${6:-0}" =~ ^[0-9]+$ ]] && _pks_ahead="$6"
          [[ "${7:-0}" =~ ^[0-9]+$ ]] && _pks_behind="$7"
          if (( _pks_staged > 0 || _pks_unstaged > 0 )); then
            _pks_dirty_mark+='*'
          fi
          if (( _pks_untracked > 0 )); then
            _pks_dirty_mark+='?'
          fi
          if [[ "${2:-false}" == 'true' && -z "${_pks_dirty_mark}" ]]; then
            _pks_dirty_mark='*'
          fi
          if (( _pks_ahead > 0 )); then
            _pks_ab_mark+="+${_pks_ahead}"
          fi
          if (( _pks_behind > 0 )); then
            _pks_ab_mark+="-${_pks_behind}"
          fi
          _pks_status="${_pks_dirty_mark}${_pks_ab_mark}"
          if [[ "${_pks_sym}" == 'ascii' ]]; then
            if [[ -n "${_pks_ab_mark}" ]]; then
              _pks_text="[git:${_pks_clean} ${_pks_status}]"
            else
              _pks_text="[git:${_pks_clean}${_pks_status}]"
            fi
          else
            _pks_text="(${_pks_clean}${_pks_status})"
          fi
          if [[ "${2:-false}" == 'true' || -n "${_pks_dirty_mark}" ]]; then
            _pks_slot='WARN'
          else
            _pks_slot='SUCCESS'
          fi
        fi
      fi
      ;;
    'venv')
      if [[ -n "${1:-}" ]]; then
        pk_segments_sanitize "$1" "${_pks_mode}" '_pks_clean' || return 1
        if [[ -n "${_pks_clean}" ]]; then
          _pks_text="(${_pks_clean})"
          _pks_slot='SECONDARY'
        fi
      fi
      ;;
    'jobs')
      _pks_jobs="${1:-0}"
      if [[ "${_pks_jobs}" =~ ^[0-9]+$ ]] && (( _pks_jobs > 0 )); then
        _pks_text="[jobs:${_pks_jobs}]"
        _pks_slot='CONTEXT'
      fi
      ;;
    'prompt_mark')
      if [[ "${1:-false}" == 'true' && "${2:-true}" == 'true' ]]; then
        _pks_text='#'
        _pks_slot='ERROR'
      elif [[ "${_pks_sym}" == 'brackets' ]]; then
        _pks_text='>'
        _pks_slot='PRIMARY'
      else
        _pks_text='$'
        _pks_slot='PRIMARY'
      fi
      ;;
  esac
  printf -v "${_pks_out_text}" '%s' "${_pks_text}"
  printf -v "${_pks_out_slot}" '%s' "${_pks_slot}"
}
