#!/usr/bin/env bash
# Shared helpers, sourced by the other scripts.

# Exports KEY=VALUE pairs from .env without overriding variables that are already set.
load_env() {
  local line key
  [[ -f .env ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || continue
    key="${line%%=*}"
    [[ -v "$key" ]] || export "$key=${line#*=}"
  done < .env
}
