#!/usr/bin/env bash
# Preview the package diff between a machine's running system and a local build.
set -euo pipefail

readonly PROG="${0##*/}"

usage() {
  cat <<EOF
Usage: $PROG [OPTIONS] MACHINE

Build MACHINE locally and show the package diff between its running system
and the new build.

Options:
  -t, --target-host HOST  SSH target to inspect (default: the machine's
                          clan.core.networking.targetHost, or local)
      --full              Also show packages whose version did not change
      --no-build          Reuse an existing result-MACHINE-toplevel link
  -h, --help              Show this help

Examples:
  $PROG server-legion
  $PROG zephyrus-g14
  $PROG server-legion --target-host homelab
EOF
}

die() {
  printf '%s: %s\n' "$PROG" "$*" >&2
  exit 1
}

machine=""
target=""
build=1
diff_args=()

while (($# > 0)); do
  case "$1" in
    -t | --target-host)
      [[ $# -ge 2 ]] || die "missing value for $1"
      target="$2"
      shift 2
      ;;
    --full)
      diff_args+=(--full)
      shift
      ;;
    --no-build)
      build=0
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      (($# <= 1)) || die "expected one machine, got: $*"
      if (($# == 1)); then
        [[ -z "$machine" ]] || die "expected one machine, got: $machine $1"
        machine="$1"
        shift
      fi
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$machine" ]] || die "unexpected argument: $1"
      machine="$1"
      shift
      ;;
  esac
done

[[ -n "$machine" ]] || {
  usage >&2
  exit 2
}

host="$(uname -n)"
if [[ -z "$target" ]]; then
  if [[ "$machine" == "$host" ]]; then
    target="local"
  elif target="$(clan select "nixosConfigurations.\"$machine\".config.clan.core.networking.targetHost" 2>/dev/null | jq -r 'if type == "string" then . else empty end' 2>/dev/null)" && [[ -n "$target" ]]; then
    :
  else
    target="$machine"
  fi
fi

if ((build)); then
  clan machines build "$machine"
fi

result="result-$machine-toplevel"
[[ -e "$result" ]] || die "missing $result; build $machine first or drop --no-build"

target_host="${target#*@}"
is_local=0
case "$target" in
  local | localhost | 127.0.0.1 | ::1) is_local=1 ;;
  *) [[ "$target_host" == "$host" ]] && is_local=1 ;;
esac
target_label="$target"
if ((is_local)); then
  target_label="$host"
fi

run_target() {
  if ((is_local)); then
    /bin/sh -c "$1"
  else
    # The command is intentionally evaluated on the target.
    # shellcheck disable=SC2029
    ssh "$target" "$1"
  fi
}

run_target true >/dev/null ||
  die "cannot run commands on $target_label (check SSH access and host keys)"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT
old="$tmpdir/old.json"
new="$tmpdir/new.json"

if run_target 'test -x /run/current-system/sw/bin/dix'; then
  run_target '/run/current-system/sw/bin/dix snapshot /run/current-system' >"$old"
else
  printf '%s: dix is not installed on %s yet, using nix path-info\n' "$PROG" "$target_label" >&2
  root="$(run_target '/run/current-system/sw/bin/readlink -f /run/current-system')"
  run_target '/run/current-system/sw/bin/nix path-info --json --json-format 1 -r /run/current-system' |
    jq --arg path "$root" \
      '{version: 1, path: $path, closure: (to_entries | map({path: .key, narSize: .value.narSize})), selected: []}' \
      >"$old"
fi

dix snapshot "$result" >"$new"
dix diff "${diff_args[@]}" "$old" "$new"

cat <<EOF

Deploy this build without rebuilding on the target:
  clan machines update $machine --build-host localhost
EOF
