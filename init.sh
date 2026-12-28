#!/bin/bash
# init.sh - Version 1.0.0
# Created: 2026-12-28
# Standalone interactive Bash bootstrapper that verifies prompt_kit trust,
# sources prompt_kit.sh, activates the prompt, and clears all scratch variables.
#
# Usage:
#   # Manual opt-in inside ~/.bashrc:
#   if [[ -r "${HOME}/.local/share/prompt_kit/init.sh" ]]; then
#     . "${HOME}/.local/share/prompt_kit/init.sh"
#   fi
#
# Features:
#   - Returns silently with status 0 in non-interactive shells
#   - Enforces non-symlink, owner, and mode & 022 == 0 trust checks before sourcing
#   - Clears all bootstrap scratch variables before returning to caller shell
#
# Author: Carlos HRG
# Role: Software Developer
# Organization: SYSETUP.COM
# License: MIT

# Configuration
# Bootstrap scratch state (_pk_init_*) is strictly transient and unset before return.

[[ "$-" == *i* ]] || return 0
[[ "${_PROMPT_KIT_ACTIVE:-false}" != 'true' ]] || return 0
[[ "${_pk_init_guard:-0}" == 0 ]] || return 0
_pk_init_guard=1
_pk_init_rc=1
_pk_init_src="${BASH_SOURCE[0]}"
_pk_init_dir=''
_pk_init_root=''
_pk_init_entry=''
_pk_init_mode=''
_pk_init_pg=0
_pk_init_po=0

if [[ "${_pk_init_src}" == */* ]]; then
  _pk_init_dir="${_pk_init_src%/*}"
  [[ -z "${_pk_init_dir}" ]] && _pk_init_dir='/'
else
  _pk_init_dir='.'
fi

if [[ ! -d "${_pk_init_dir}" || -L "${_pk_init_dir}" || ! -O "${_pk_init_dir}" ]]; then
  printf 'prompt_kit: skipped unsafe file: %s (unsafe root directory)\n' "${_pk_init_dir}" >&2
else
  _pk_init_root="$(cd -P -- "${_pk_init_dir}" 2>/dev/null && pwd -P)" || _pk_init_root=''
  if [[ -z "${_pk_init_root}" || ! -d "${_pk_init_root}" || -L "${_pk_init_root}" || ! -O "${_pk_init_root}" ]]; then
    printf 'prompt_kit: skipped unsafe file: %s (unsafe resolved root)\n' "${_pk_init_dir}" >&2
  else
    _pk_init_mode="$(stat -c '%a' -- "${_pk_init_root}" 2>/dev/null)" || _pk_init_mode=''
    if [[ ! "${_pk_init_mode}" =~ ^[0-7]{3,4}$ ]]; then
      printf 'prompt_kit: skipped unsafe file: %s (stat failed)\n' "${_pk_init_root}" >&2
    else
      _pk_init_pg="${_pk_init_mode: -2:1}"
      _pk_init_po="${_pk_init_mode: -1:1}"
      if (( (_pk_init_pg & 2) != 0 || (_pk_init_po & 2) != 0 )); then
        printf 'prompt_kit: skipped unsafe file: %s (unsafe mode %s)\n' "${_pk_init_root}" "${_pk_init_mode}" >&2
      else
        _pk_init_entry="${_pk_init_root%/}/prompt_kit.sh"
        if [[ -L "${_pk_init_entry}" || ! -f "${_pk_init_entry}" || ! -r "${_pk_init_entry}" || ! -O "${_pk_init_entry}" ]]; then
          printf 'prompt_kit: skipped unsafe file: %s (invalid entrypoint)\n' "${_pk_init_entry}" >&2
        else
          _pk_init_mode="$(stat -c '%a' -- "${_pk_init_entry}" 2>/dev/null)" || _pk_init_mode=''
          if [[ ! "${_pk_init_mode}" =~ ^[0-7]{3,4}$ ]]; then
            printf 'prompt_kit: skipped unsafe file: %s (stat failed)\n' "${_pk_init_entry}" >&2
          else
            _pk_init_pg="${_pk_init_mode: -2:1}"
            _pk_init_po="${_pk_init_mode: -1:1}"
            if (( (_pk_init_pg & 2) != 0 || (_pk_init_po & 2) != 0 )); then
              printf 'prompt_kit: skipped unsafe file: %s (unsafe mode %s)\n' "${_pk_init_entry}" "${_pk_init_mode}" >&2
            elif builtin 'source' "${_pk_init_entry}"; then
              if prompt_kit_enable; then
                _pk_init_rc=0
              fi
            fi
          fi
        fi
      fi
    fi
  fi
fi

if (( _pk_init_rc == 0 )); then
  unset _pk_init_guard _pk_init_rc _pk_init_src _pk_init_dir _pk_init_root _pk_init_entry _pk_init_mode _pk_init_pg _pk_init_po
  return 0
fi
unset _pk_init_guard _pk_init_rc _pk_init_src _pk_init_dir _pk_init_root _pk_init_entry _pk_init_mode _pk_init_pg _pk_init_po
return 1
