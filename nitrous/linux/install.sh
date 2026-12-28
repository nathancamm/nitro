#!/usr/bin/env bash
set -euo pipefail
umask 022

usage() {
  cat <<'USAGE'
Usage: install.sh [--dry-run] [--prefix DIR]

Installs a Nitrous package staged by nitrous/linux/package.py, beside any Ardia.

  --dry-run      print every path the install would write, one per line, and
                 write nothing
  --prefix DIR   install below DIR instead of /, for a trial without root; the
                 installed files name their place below DIR

It writes only these:
  /opt/nitrous                                 the browser
  /opt/nitrous.new, /opt/nitrous.old             only while it swaps the new copy in
  /usr/local/bin/nitrous                       the command
  /usr/local/share/applications/nitrous*.desktop, and mimeinfo.cache beside them
  /usr/local/share/icons/hicolor/*/apps/nitrous.png
  /etc/apparmor.d/nitrous                      where AppArmor reads the 4.0 ABI

A running Nitrous keeps the files it has open, and a failed copy leaves the old
install whole. Without --prefix it needs root, makes chrome-sandbox setuid root
and loads the AppArmor profile, which Chromium's sandbox needs on Ubuntu.
USAGE
}

fail() {
  printf 'install.sh: %s\n' "$1" >&2
  exit "${2:-1}"
}

prefix=""
dry=""
while (($#)); do
  case "$1" in
    --prefix) prefix="${2:?--prefix needs a directory}"; shift 2 ;;
    --dry-run) dry=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
  esac
done
if [[ -n "$prefix" ]]; then
  [[ "$prefix" =~ ^/[A-Za-z0-9._/+-]*$ && "/$prefix/" != */../* ]] || fail "--prefix must be an absolute path of letters, digits and ._/+-, without ..: $prefix" 2
  while [[ "$prefix" == */ ]]; do prefix=${prefix%/}; done
fi

package=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
for required in bin/ardia lib/ardia/ardia lib/ardia/ardia-launch lib/ardia/ardia-launch-upstream share/applications/nitrous.desktop share/apparmor.d/nitrous; do
  [[ -f "$package/$required" ]] || fail "$package is not a staged Nitrous package (missing $required)"
done

installed="$prefix/opt/nitrous"
staged="$installed.new"
retired="$installed.old"
command_link="$prefix/usr/local/bin/nitrous"
profile="$prefix/etc/apparmor.d/nitrous"
[[ -n "$prefix" || -e /etc/apparmor.d/abi/4.0 ]] || profile=""

sources=()
targets=()
for entry in "$package"/share/applications/nitrous*.desktop "$package"/share/icons/hicolor/*/apps/nitrous.png; do
  [[ -f "$entry" ]] || continue
  sources+=("$entry")
  targets+=("$prefix/usr/local/share/${entry#"$package/share/"}")
done

if [[ -n "$dry" ]]; then
  printf '%s\n' "$staged" "$retired" "$installed" "$command_link" "${targets[@]}" ${profile:+"$profile"}
  exit 0
fi

if [[ -z "$prefix" && "$(id -u)" != 0 ]]; then
  fail "installing into /opt/nitrous needs root; run it with sudo, or try it with --dry-run or --prefix DIR"
fi
if [[ -L "$installed" || ( -e "$installed" && ! -f "$installed/lib/ardia/ardia" ) ]]; then
  fail "$installed exists and is not a Nitrous install; move it away first"
fi
if [[ -e "$command_link" && ! -L "$command_link" ]]; then
  fail "$command_link exists and is not a link to Nitrous; move it away first"
fi

finish() {
  if [[ -d "$retired" && ! -e "$installed" ]]; then
    mv -- "$retired" "$installed" || true
  fi
  rm -rf -- "$staged"
}
trap finish EXIT

if [[ -d "$retired" && ! -e "$installed" ]]; then
  mv -- "$retired" "$installed"
fi
rm -rf -- "$staged" "$retired"
mkdir -p "$staged"
cp -Rp "$package/bin" "$package/lib" "$staged/"
if [[ "$(id -u)" == 0 ]]; then
  chown -R 0:0 "$staged"
  if [[ -z "$prefix" && -f "$staged/lib/ardia/chrome-sandbox" ]]; then
    chmod 4755 "$staged/lib/ardia/chrome-sandbox"
  fi
fi
[[ ! -e "$installed" ]] || mv -- "$installed" "$retired"
mv -- "$staged" "$installed"
rm -rf -- "$retired"

mkdir -p "$(dirname -- "$command_link")"
ln -sfn "$installed/lib/ardia/ardia-launch" "$command_link"

write_from() {
  mkdir -p "$(dirname -- "$1")"
  rm -f -- "$1"
  sed "$2" "$3" > "$1"
}
for index in "${!sources[@]}"; do
  if [[ "${sources[index]}" == *.desktop ]]; then
    write_from "${targets[index]}" "s|^Exec=nitrous |Exec=$command_link |" "${sources[index]}"
  else
    mkdir -p "$(dirname -- "${targets[index]}")"
    install -m 0644 "${sources[index]}" "${targets[index]}"
  fi
done

if [[ -z "$prefix" ]] && command -v update-desktop-database >/dev/null; then
  update-desktop-database -q /usr/local/share/applications || true
fi

if [[ -n "$profile" ]]; then
  write_from "$profile" "s|/opt/nitrous/|$installed/|" "$package/share/apparmor.d/nitrous"
  if [[ -z "$prefix" ]] && command -v apparmor_parser >/dev/null && [[ "$(cat /sys/module/apparmor/parameters/enabled 2>/dev/null)" == Y ]]; then
    apparmor_parser -r "$profile"
  fi
fi
printf 'Nitrous is installed in %s; start it with %s\n' "$installed" "$command_link"
