#!/bin/bash
# Install or remove a plugin from this repo into Omarchy.
#
#   ./install.sh <plugin>            install (or update) a plugin
#   ./install.sh --remove <plugin>   uninstall it
#   ./install.sh --list              list the plugins in this repo
#
# Installing copies the plugin into ~/.config/omarchy/plugins/<id>, enables it,
# and, if the plugin ships a bindings.lua, adds those key bindings to
# ~/.config/hypr/bindings.lua between marker comments (backing the file up
# first). Removing undoes all three.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGINS_DIR="$HOME/.config/omarchy/plugins"
BINDINGS_FILE="$HOME/.config/hypr/bindings.lua"

die() { echo "error: $*" >&2; exit 1; }

list_plugins() {
  for dir in "$REPO_DIR"/*/; do
    [[ -f $dir/manifest.json ]] || continue
    name=$(basename "$dir")
    desc=$(jq -r '.description // ""' "$dir/manifest.json")
    printf '  %-16s %s\n' "$name" "$desc"
  done
}

usage() {
  echo "Usage: $0 <plugin> | --remove <plugin> | --list"
  echo
  echo "Plugins:"
  list_plugins
  exit 1
}

command -v jq >/dev/null || die "jq is required"
command -v omarchy >/dev/null || die "this doesn't look like an Omarchy system (no 'omarchy' command)"

remove=0
case "${1:-}" in
  --list) list_plugins; exit 0 ;;
  --remove) remove=1; shift ;;
  -h | --help | "") usage ;;
esac

name="${1:-}"
[[ -n $name ]] || usage
[[ $name =~ ^[A-Za-z0-9._-]+$ ]] || die "invalid plugin name: $name"
src="$REPO_DIR/$name"
[[ -f $src/manifest.json ]] || die "no plugin named '$name' in this repo (try --list)"

id=$(jq -r '.id' "$src/manifest.json")
[[ $id =~ ^[A-Za-z0-9._-]+$ ]] || die "plugin manifest has an invalid id: $id"
target="$PLUGINS_DIR/$id"
begin_marker="-- >>> omarchy-plugins: $id >>>"
end_marker="-- <<< omarchy-plugins: $id <<<"

strip_bindings() {
  [[ -f $BINDINGS_FILE ]] || return 0
  grep -qF -- "$begin_marker" "$BINDINGS_FILE" || return 0
  cp "$BINDINGS_FILE" "$BINDINGS_FILE.bak.$(date +%s)"
  awk -v b="$begin_marker" -v e="$end_marker" '
    $0 == b { skip = 1; next }
    $0 == e { skip = 0; next }
    !skip
  ' "$BINDINGS_FILE" > "$BINDINGS_FILE.tmp"
  mv "$BINDINGS_FILE.tmp" "$BINDINGS_FILE"
}

reload_hyprland() {
  if command -v hyprctl >/dev/null && hyprctl reload >/dev/null 2>&1; then
    errors=$(hyprctl configerrors 2>/dev/null | sed '/^\s*$/d' || true)
    [[ -z $errors ]] || echo "warning: Hyprland reports config errors:"$'\n'"$errors" >&2
  fi
}

if (( remove )); then
  omarchy plugin disable "$id" >/dev/null 2>&1 || true
  rm -rf -- "$target"
  strip_bindings
  reload_hyprland
  omarchy restart shell >/dev/null 2>&1 || true
  echo "Removed $id."
  exit 0
fi

omarchy plugin validate "$src" || die "plugin failed validation"

# Install a clean copy: only the files the plugin needs at runtime.
mkdir -p "$PLUGINS_DIR"
rm -rf -- "$target"
mkdir -p "$target"
find "$src" -maxdepth 1 -type f \( -name '*.qml' -o -name '*.js' -o -name 'manifest.json' \) -exec cp -t "$target" {} +
[[ -d $src/i18n ]] && cp -r "$src/i18n" "$target/"

# The shell only knows about a newly copied plugin after a rescan.
omarchy-shell -q shell rescanPlugins >/dev/null 2>&1 || true
enabled=0
for _ in 1 2 3 4 5; do
  if omarchy plugin enable "$id" >/dev/null 2>&1; then enabled=1; break; fi
  sleep 1
  omarchy-shell -q shell rescanPlugins >/dev/null 2>&1 || true
done
(( enabled )) || die "couldn't enable $id; is the Omarchy shell running? (omarchy restart shell)"

if [[ -f $src/bindings.lua ]]; then
  [[ -f $BINDINGS_FILE ]] || die "$BINDINGS_FILE not found"
  strip_bindings
  cp "$BINDINGS_FILE" "$BINDINGS_FILE.bak.$(date +%s)"
  {
    echo
    echo "$begin_marker"
    cat "$src/bindings.lua"
    echo "$end_marker"
  } >> "$BINDINGS_FILE"
  reload_hyprland
fi

# Omarchy's live plugin reload doesn't always pick up a changed plugin, so
# restart the shell to be sure the new code is running.
omarchy restart shell >/dev/null 2>&1 || true

echo "Installed $id."
[[ -f $src/bindings.lua ]] && echo "Key bindings added to $BINDINGS_FILE (a backup was saved next to it)."
exit 0
