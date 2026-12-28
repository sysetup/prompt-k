#!/bin/bash
# pk_context.sh - Version 1.0.0
# Created: 2026-12-28
# Collects demand-driven shell prompt context using pure Bash builtins and
# a single bounded Git probe when inside a repository.
#
# Usage:
#   builtin 'source' "${root}/lib/bash/pk_context.sh"
#   pk_context_reset
#   pk_context_collect "$?" 'cwd,readonly,git' 'short' 36
#   pk_context_get 'readonly' 'ro_val'
#
# Features:
#   - Executes strictly requested sensors with zero forks outside Git repositories
#   - Performs pure-Bash upward .git detection, tilde/short CWD formatting, and [ro] checks
#   - Exposes passive getters avoiding cross-file global references
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Internal valid sensor/data key allowlists and mutable per-render context map.
declare -g -A _PK_CONTEXT_VALID_KEYS=(
  ['user']=1
  ['host']=1
  ['is_root']=1
  ['cwd']=1
  ['cwd_short']=1
  ['cwd_base']=1
  ['cwd_display']=1
  ['readonly']=1
  ['git_ref']=1
  ['git_dirty']=1
  ['git_staged']=1
  ['git_unstaged']=1
  ['git_untracked']=1
  ['git_ahead']=1
  ['git_behind']=1
  ['exit_status']=1
  ['jobs']=1
  ['venv']=1
  ['ssh']=1
  ['chroot']=1
  ['container']=1
  ['time']=1
)
declare -g -A _PK_CONTEXT_VALID_SENSORS=(
  ['userhost']=1
  ['cwd']=1
  ['readonly']=1
  ['git']=1
  ['git_dirty']=1
  ['git_ahead_behind']=1
  ['exit_status']=1
  ['jobs']=1
  ['venv']=1
  ['ssh']=1
  ['chroot']=1
  ['container']=1
  ['time']=1
  ['root_mark']=1
)
declare -g -A PK_CONTEXT_DATA=()
_PK_CONTEXT_MOUNT_PWD=''
_PK_CONTEXT_MOUNT_ROOT=''

# Purpose: Compute full, short, basename, and configured display working-directory paths.
# In: path_style, path_max_len; Out: none; Status: 0.
# Globals: reads PWD, HOME; writes PK_CONTEXT_DATA; Prereqs: validated inputs; Effects: updates cwd entries.
_pk_context_collect_cwd() {
  local style="$1" max_len="$2"
  local cur_pwd="${PWD:-}" cur_home="${HOME:-}"
  local full='' base='' short='' tail='' tilde='~' keep=0
  if [[ -n "${cur_home}" && "${cur_pwd}" == "${cur_home}" ]]; then
    full='~'
  elif [[ -n "${cur_home}" && "${cur_home}" != '/' && "${cur_pwd}" == "${cur_home}/"* ]]; then
    full="${tilde}/${cur_pwd#"${cur_home}/"}"
  else
    full="${cur_pwd}"
  fi
  if [[ "${full}" == '~' || "${full}" == '/' ]]; then
    base="${full}"
  else
    base="${full##*/}"
    [[ -z "${base}" ]] && base='/'
  fi
  if (( ${#full} <= max_len )); then
    short="${full}"
  else
    keep=$(( max_len - 3 ))
    tail="${full: -keep}"
    if [[ "${tail}" == /* ]]; then
      short="...${tail}"
    elif [[ "${tail}" == */* && -n "${tail#*/}" ]]; then
      short=".../${tail#*/}"
    else
      short="...${tail}"
    fi
  fi
  PK_CONTEXT_DATA['cwd']="${full}"
  PK_CONTEXT_DATA['cwd_short']="${short}"
  PK_CONTEXT_DATA['cwd_base']="${base}"
  case "${style}" in
    'full') PK_CONTEXT_DATA['cwd_display']="${full}" ;;
    'basename') PK_CONTEXT_DATA['cwd_display']="${base}" ;;
    *) PK_CONTEXT_DATA['cwd_display']="${short}" ;;
  esac
}

# Purpose: Resolve the longest GIT_CEILING_DIRECTORIES ancestor strictly above start_dir.
# In: start_dir, out_var; Out: none; Status: 0.
# Globals: reads optional GIT_CEILING_DIRECTORIES; Prereqs: none; Effects: sets out_var.
_pk_context_ceiling_root() {
  local _pkcr_start="$1" _pkcr_out="$2"
  local _pkcr_env='GIT_CEILING_DIRECTORIES' _pkcr_raw='' _pkcr_entry='' _pkcr_best=''
  local -a _pkcr_parts=()
  _pkcr_raw="${!_pkcr_env:-}"
  if [[ -n "${_pkcr_raw}" ]]; then
    IFS=':' read -r -a _pkcr_parts <<<"${_pkcr_raw}"
    for _pkcr_entry in "${_pkcr_parts[@]}"; do
      [[ -n "${_pkcr_entry}" && "${_pkcr_entry}" == /* ]] || continue
      _pkcr_entry="${_pkcr_entry%/}"
      [[ -z "${_pkcr_entry}" ]] && _pkcr_entry='/'
      if [[ "${_pkcr_entry}" == '/' ]]; then
        if [[ "${_pkcr_start}" != '/' && -z "${_pkcr_best}" ]]; then
          _pkcr_best='/'
        fi
      elif [[ "${_pkcr_start}" == "${_pkcr_entry}/"* ]]; then
        if (( ${#_pkcr_entry} > ${#_pkcr_best} )); then
          _pkcr_best="${_pkcr_entry}"
        fi
      fi
    done
  fi
  printf -v "${_pkcr_out}" '%s' "${_pkcr_best}"
}

# Purpose: Resolve the longest Linux mountpoint prefix containing start_dir without external forks.
# In: start_dir, out_var; Out: none; Status: 0.
# Globals: reads/writes _PK_CONTEXT_MOUNT_PWD, _PK_CONTEXT_MOUNT_ROOT; Prereqs: optional /proc/self/mountinfo; Effects: caches mount root for start_dir.
_pk_context_mount_root() {
  local _pkmr_start="$1" _pkmr_out="$2"
  local _pkmr_best='/' _pkmr_line='' _pkmr_rest='' _pkmr_mp=''
  local _pkmr_bs=$'\\' _pkmr_tab=$'\t'
  local -a _pkmr_lines=()
  if [[ "${_PK_CONTEXT_MOUNT_PWD}" == "${_pkmr_start}" && -n "${_PK_CONTEXT_MOUNT_ROOT}" ]]; then
    printf -v "${_pkmr_out}" '%s' "${_PK_CONTEXT_MOUNT_ROOT}"
    return 0
  fi
  if [[ -r '/proc/self/mountinfo' ]]; then
    mapfile -t _pkmr_lines <'/proc/self/mountinfo'
    for _pkmr_line in "${_pkmr_lines[@]}"; do
      _pkmr_rest="${_pkmr_line#* * * * }"
      _pkmr_mp="${_pkmr_rest%% *}"
      [[ -n "${_pkmr_mp}" && "${_pkmr_mp}" == /* ]] || continue
      if [[ "${_pkmr_mp}" == *"${_pkmr_bs}"* ]]; then
        _pkmr_mp="${_pkmr_mp//\\040/ }"
        _pkmr_mp="${_pkmr_mp//\\011/${_pkmr_tab}}"
        _pkmr_mp="${_pkmr_mp//\\134/${_pkmr_bs}}"
      fi
      _pkmr_mp="${_pkmr_mp%/}"
      [[ -z "${_pkmr_mp}" ]] && _pkmr_mp='/'
      if [[ "${_pkmr_mp}" == '/' || "${_pkmr_start}" == "${_pkmr_mp}" || "${_pkmr_start}" == "${_pkmr_mp}/"* ]]; then
        if (( ${#_pkmr_mp} > ${#_pkmr_best} )); then
          _pkmr_best="${_pkmr_mp}"
        fi
      fi
    done
  fi
  _PK_CONTEXT_MOUNT_PWD="${_pkmr_start}"
  _PK_CONTEXT_MOUNT_ROOT="${_pkmr_best}"
  printf -v "${_pkmr_out}" '%s' "${_pkmr_best}"
}

# Purpose: Check whether PWD or a same-filesystem ancestor below any ceiling contains .git using pure Bash.
# In: none; Out: none; Status: 0 inside repo, 1 outside repo.
# Globals: reads PWD, optional GIT_DIR, GIT_CEILING_DIRECTORIES, GIT_DISCOVERY_ACROSS_FILESYSTEM; Prereqs: none; Effects: may cache mount root for PWD.
_pk_context_find_git_dir() {
  local start_dir="${PWD:-}" dir='' found='' ceiling='' mount_root='/'
  local git_dir_env='GIT_DIR' across_env='GIT_DISCOVERY_ACROSS_FILESYSTEM' across=''
  if [[ -n "${!git_dir_env:-}" ]]; then
    return 0
  fi
  [[ -n "${start_dir}" && "${start_dir}" == /* ]] || return 1
  if [[ "${start_dir}" != '/' ]]; then
    start_dir="${start_dir%/}"
    [[ -z "${start_dir}" ]] && start_dir='/'
  fi
  _pk_context_ceiling_root "${start_dir}" 'ceiling'
  dir="${start_dir}"
  while [[ -n "${dir}" ]]; do
    if [[ -n "${ceiling}" && "${dir}" == "${ceiling}" ]]; then
      return 1
    fi
    if [[ -e "${dir%/}/.git" ]]; then
      found="${dir}"
      break
    fi
    [[ "${dir}" == '/' ]] && break
    dir="${dir%/*}"
    [[ -z "${dir}" ]] && dir='/'
  done
  [[ -n "${found}" ]] || return 1
  if [[ "${found}" == "${start_dir}" ]]; then
    return 0
  fi
  across="${!across_env:-}"
  case "${across,,}" in
    1 | 'true' | 'yes' | 'on') return 0 ;;
  esac
  _pk_context_mount_root "${start_dir}" 'mount_root'
  if [[ "${mount_root}" == '/' || "${found}" == "${mount_root}" || "${found}" == "${mount_root}/"* ]]; then
    return 0
  fi
  return 1
}

# Purpose: Collect Git branch/detached ref and optional dirty and ahead/behind counts.
# In: want_dirty (true|false), want_ab (true|false); Out: none; Status: 0.
# Globals: writes PK_CONTEXT_DATA; Prereqs: optional git; Effects: updates git_* entries inside repos.
_pk_context_collect_git() {
  local want_dirty="$1" want_ab="$2"
  local ref='' oid='' head='' ab='' ahead_tok='' behind_tok=''
  local out='' line='' xy=''
  local rc=0 staged=0 unstaged=0 untracked=0 ahead=0 behind=0
  local -a git_args=()
  _pk_context_find_git_dir || return 0
  command -v 'git' >/dev/null 2>&1 || return 0
  if [[ "${want_dirty}" == 'false' && "${want_ab}" == 'false' ]]; then
    ref="$(git --no-optional-locks 'symbolic-ref' --quiet --short 'HEAD' 2>/dev/null)" || rc="$?"
    if (( rc == 1 )); then
      ref="$(git --no-optional-locks 'rev-parse' --quiet --short 'HEAD' 2>/dev/null)" || ref=''
      [[ -n "${ref}" ]] && ref="@${ref}"
    elif (( rc != 0 )); then
      return 0
    fi
    PK_CONTEXT_DATA['git_ref']="${ref}"
    return 0
  fi
  git_args=('--no-optional-locks' 'status' '--porcelain=v2' '--branch')
  if [[ "${want_dirty}" == 'false' ]]; then
    git_args+=('--untracked-files=no')
  fi
  out="$(git "${git_args[@]}" 2>/dev/null)" || return 0
  while IFS= read -r line; do
    case "${line}" in
      '# branch.oid '*)
        oid="${line#'# branch.oid '}"
        ;;
      '# branch.head '*)
        head="${line#'# branch.head '}"
        ;;
      '# branch.ab '*)
        ab="${line#'# branch.ab '}"
        ahead_tok="${ab%% *}"
        behind_tok="${ab#* }"
        ahead_tok="${ahead_tok#+}"
        behind_tok="${behind_tok#-}"
        [[ "${ahead_tok}" =~ ^[0-9]+$ ]] && ahead="${ahead_tok}"
        [[ "${behind_tok}" =~ ^[0-9]+$ ]] && behind="${behind_tok}"
        ;;
      '1 '* | '2 '* | 'u '*)
        if [[ "${want_dirty}" == 'true' ]]; then
          xy="${line:2:2}"
          [[ "${xy:0:1}" != '.' ]] && staged=1
          [[ "${xy:1:1}" != '.' ]] && unstaged=1
        fi
        ;;
      '? '*)
        if [[ "${want_dirty}" == 'true' ]]; then
          untracked=1
        fi
        ;;
    esac
  done <<<"${out}"
  if [[ "${head}" == '(detached)' ]]; then
    if [[ -n "${oid}" && "${oid}" != '(initial)' ]]; then
      ref="@${oid:0:7}"
    else
      ref='detached'
    fi
  else
    ref="${head}"
  fi
  [[ -n "${ref}" ]] || return 0
  PK_CONTEXT_DATA['git_ref']="${ref}"
  if [[ "${want_dirty}" == 'true' ]]; then
    PK_CONTEXT_DATA['git_staged']="${staged}"
    PK_CONTEXT_DATA['git_unstaged']="${unstaged}"
    PK_CONTEXT_DATA['git_untracked']="${untracked}"
    if (( staged > 0 || unstaged > 0 || untracked > 0 )); then
      PK_CONTEXT_DATA['git_dirty']='true'
    else
      PK_CONTEXT_DATA['git_dirty']='false'
    fi
  fi
  if [[ "${want_ab}" == 'true' ]]; then
    PK_CONTEXT_DATA['git_ahead']="${ahead}"
    PK_CONTEXT_DATA['git_behind']="${behind}"
  fi
}

# Purpose: Collect user, short host, and root status via pure Bash builtins.
# In: none; Out: none; Status: 0.
# Globals: reads EUID; writes PK_CONTEXT_DATA; Prereqs: none; Effects: updates user, host, is_root.
_pk_context_collect_userhost() {
  local user_esc='\u' host_esc='\h'
  PK_CONTEXT_DATA['user']="${user_esc@P}"
  PK_CONTEXT_DATA['host']="${host_esc@P}"
  if (( EUID == 0 )); then
    PK_CONTEXT_DATA['is_root']='true'
  else
    PK_CONTEXT_DATA['is_root']='false'
  fi
}

# Purpose: Collect active Python, Conda, or Pyenv virtual environment name.
# In: none; Out: none; Status: 0.
# Globals: reads VIRTUAL_ENV, CONDA_DEFAULT_ENV, PYENV_VERSION; writes PK_CONTEXT_DATA; Prereqs: none; Effects: updates venv.
_pk_context_collect_venv() {
  local raw=''
  if [[ -n "${VIRTUAL_ENV:-}" ]]; then
    raw="${VIRTUAL_ENV%/}"
    raw="${raw##*/}"
  elif [[ -n "${CONDA_DEFAULT_ENV:-}" ]]; then
    raw="${CONDA_DEFAULT_ENV}"
  elif [[ -n "${PYENV_VERSION:-}" ]]; then
    raw="${PYENV_VERSION}"
  fi
  PK_CONTEXT_DATA['venv']="${raw}"
}

# Purpose: Collect container indicator from container env var or standard marker files.
# In: none; Out: none; Status: 0.
# Globals: reads container; writes PK_CONTEXT_DATA; Prereqs: none; Effects: updates container.
_pk_context_collect_container() {
  local env_name='container' val=''
  val="${!env_name:-}"
  if [[ -n "${val}" ]]; then
    PK_CONTEXT_DATA['container']="${val}"
  elif [[ -e '/.dockerenv' || -e '/run/.containerenv' ]]; then
    PK_CONTEXT_DATA['container']='ctr'
  else
    PK_CONTEXT_DATA['container']=''
  fi
}

# Purpose: Clear all collected per-render sensor values.
# In: none; Out: none; Status: 0.
# Globals: clears PK_CONTEXT_DATA; Prereqs: none; Effects: resets context map.
pk_context_reset() {
  PK_CONTEXT_DATA=()
}

# Purpose: Collect strictly requested prompt sensors into PK_CONTEXT_DATA.
# In: last_rc, sensor_csv, optional path_style (full|short|basename), optional path_max_len (12..120); Out: none; Status: 0 ok, 1 invalid input.
# Globals: reads _PK_CONTEXT_VALID_SENSORS, environment; writes PK_CONTEXT_DATA; Prereqs: optional git; Effects: populates requested context keys.
pk_context_collect() {
  local last_rc="${1:-}" sensor_csv="${2:-}"
  local path_style="${3:-short}" path_max_len="${4:-36}"
  local token='' want_dirty='false' want_ab='false'
  local jobs_esc='\j' chroot_env='debian_chroot' now=''
  local -a tokens=()
  local -A requested=()
  (( $# >= 2 && $# <= 4 )) || return 1
  [[ "${last_rc}" =~ ^[0-9]+$ ]] || return 1
  case "${path_style}" in
    'full' | 'short' | 'basename') ;;
    *) return 1 ;;
  esac
  [[ "${path_max_len}" =~ ^[0-9]+$ ]] || return 1
  (( path_max_len >= 12 && path_max_len <= 120 )) || return 1
  if [[ -n "${sensor_csv}" ]]; then
    IFS=',' read -r -a tokens <<<"${sensor_csv}"
    for token in "${tokens[@]}"; do
      [[ -z "${token}" ]] && continue
      [[ -v "_PK_CONTEXT_VALID_SENSORS[${token}]" ]] || return 1
      requested["${token}"]=1
    done
  fi
  if [[ -v 'requested[userhost]' ]]; then
    _pk_context_collect_userhost
  elif [[ -v 'requested[root_mark]' ]]; then
    if (( EUID == 0 )); then
      PK_CONTEXT_DATA['is_root']='true'
    else
      PK_CONTEXT_DATA['is_root']='false'
    fi
  fi
  if [[ -v 'requested[cwd]' ]]; then
    _pk_context_collect_cwd "${path_style}" "${path_max_len}"
  fi
  if [[ -v 'requested[readonly]' ]]; then
    if [[ ! -w "${PWD:-}" ]]; then
      PK_CONTEXT_DATA['readonly']='true'
    else
      PK_CONTEXT_DATA['readonly']='false'
    fi
  fi
  if [[ -v 'requested[git]' ]]; then
    [[ -v 'requested[git_dirty]' ]] && want_dirty='true'
    [[ -v 'requested[git_ahead_behind]' ]] && want_ab='true'
    _pk_context_collect_git "${want_dirty}" "${want_ab}"
  fi
  if [[ -v 'requested[exit_status]' ]]; then
    PK_CONTEXT_DATA['exit_status']="${last_rc}"
  fi
  if [[ -v 'requested[jobs]' ]]; then
    PK_CONTEXT_DATA['jobs']="${jobs_esc@P}"
  fi
  if [[ -v 'requested[venv]' ]]; then
    _pk_context_collect_venv
  fi
  if [[ -v 'requested[ssh]' ]]; then
    if [[ -n "${SSH_CONNECTION:-}" || -n "${SSH_TTY:-}" ]]; then
      PK_CONTEXT_DATA['ssh']='true'
    else
      PK_CONTEXT_DATA['ssh']='false'
    fi
  fi
  if [[ -v 'requested[chroot]' ]]; then
    PK_CONTEXT_DATA['chroot']="${!chroot_env:-}"
  fi
  if [[ -v 'requested[container]' ]]; then
    _pk_context_collect_container
  fi
  if [[ -v 'requested[time]' ]]; then
    printf -v now '%(%H:%M:%S)T' -1
    PK_CONTEXT_DATA['time']="${now}"
  fi
}

# Purpose: Read a collected context value into an output variable or stdout.
# In: key, optional out_var; Out: stdout if 1 arg; Status: 0 ok, 1 invalid key or out_var.
# Globals: reads _PK_CONTEXT_VALID_KEYS, PK_CONTEXT_DATA; Prereqs: none; Effects: sets out_var if provided.
pk_context_get() {
  local _pkc_key="${1:-}"
  (( $# == 1 || $# == 2 )) || return 1
  [[ -n "${_pkc_key}" && -v "_PK_CONTEXT_VALID_KEYS[${_pkc_key}]" ]] || return 1
  if (( $# == 2 )); then
    [[ "$2" =~ ^[A-Za-z_][A-Za-z0-9_]*$ && "$2" != '_pkc_'* ]] || return 1
    printf -v "$2" '%s' "${PK_CONTEXT_DATA["${_pkc_key}"]:-}"
  else
    printf '%s\n' "${PK_CONTEXT_DATA["${_pkc_key}"]:-}"
  fi
}
