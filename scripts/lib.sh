#!/usr/bin/env bash
# Shared helpers, sourced by the other scripts.

die() { echo "$*" >&2; exit 1; }

# Exports KEY=VALUE pairs from .env without overriding set variables, then applies defaults.
load_env() {
  local line key
  if [[ -f .env ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      [[ "$line" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]] || continue
      key="${line%%=*}"
      [[ -v "$key" ]] || export "$key=${line#*=}"
    done < .env
  fi
  : "${POSTGRES_USER:=postgres}" "${POSTGRES_DB:=central}"
  export POSTGRES_USER POSTGRES_DB
}

# Schema and role names: lowercase, digits, underscore, at most 63 characters.
validate_identifier() { [[ "${1:-}" =~ ^[a-z][a-z0-9_]{0,62}$ ]]; }

# Writes a random 48 character hex secret to a new file readable only by the owner.
generate_secret() {
  local path="$1"
  [[ ! -e "$path" ]] || { echo "secret already exists: $path" >&2; return 1; }
  ( umask 077; head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$path" )
}
