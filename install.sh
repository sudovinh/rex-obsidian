#!/bin/sh
# Install or update rex-obsidian:
#   curl -fsSL https://raw.githubusercontent.com/sudovinh/rex-obsidian/main/install.sh | sh
# Options (after `sh -s --` when piped): --yes, --no-reload.
# Clones the plugin beside init.lua, adds a marked setup block to init.lua, checks the
# config, and reloads Rex. Run it again to update. uninstall.sh takes it back out.
set -eu

# The whole script is one function called on the last line, so a download cut short by
# curl | sh runs nothing.
main() {

REPO=${REX_OBSIDIAN_REPO:-https://github.com/sudovinh/rex-obsidian}
BEGIN_MARK='-- rex-obsidian:begin'
END_MARK='-- rex-obsidian:end'
YES=0
RELOAD=1

for arg in "$@"; do
  case $arg in
    -y | --yes) YES=1 ;;
    --no-reload) RELOAD=0 ;;
    -h | --help)
      echo "usage: install.sh [--yes] [--no-reload]"
      exit 0
      ;;
    *)
      echo "install.sh: unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

say() { printf '%s\n' "$*"; }
die() {
  printf 'rex-obsidian: %s\n' "$*" >&2
  exit 1
}

# ask QUESTION: yes unless the user answers no. --yes or no terminal means yes.
ask() {
  [ "$YES" = 1 ] && return 0
  if ! (exec </dev/tty) 2>/dev/null; then return 0; fi
  printf '%s [Y/n] ' "$1" >/dev/tty
  read -r reply </dev/tty || reply=
  case $reply in [Nn]*) return 1 ;; *) return 0 ;; esac
}

command -v git >/dev/null 2>&1 || die "git is required"
HAVE_REX=0
command -v rex >/dev/null 2>&1 && HAVE_REX=1

# The config file Rex reads: what `rex config check` reports, else Rex's own rules.
INIT=
if [ "$HAVE_REX" = 1 ]; then
  INIT=$(rex config check 2>/dev/null | sed -n 's/^path: //p' | head -n 1) || INIT=
fi
if [ -z "$INIT" ]; then
  if [ -n "${REX_CONFIG:-}" ]; then
    INIT=$REX_CONFIG
  else
    INIT=${XDG_CONFIG_HOME:-$HOME/.config}/rex/init.lua
  fi
fi
CONFIG_DIR=$(dirname "$INIT")
DEST=$CONFIG_DIR/rex-obsidian

check_config() {
  [ "$HAVE_REX" = 1 ] || return 0
  rex config check "$INIT" >/dev/null 2>&1
}

# The setup block wraps require in pcall, so a plugin that fails to load still passes
# check_config. Confirm its actions are registered.
plugin_loaded() {
  [ "$HAVE_REX" = 1 ] || return 0
  rex config check "$INIT" --json 2>/dev/null | grep -q '"obsidian_setup"'
}

# Lines outside our block that load the plugin, ignoring comments.
hand_requires() {
  [ -f "$INIT" ] || return 0
  awk -v b="$BEGIN_MARK" -v e="$END_MARK" '
    index($0, b) == 1 { inblock = 1; next }
    index($0, e) == 1 { inblock = 0; next }
    inblock || /^[[:space:]]*--/ { next }
    /require[[:space:]]*\(?[[:space:]]*["'\''][^"'\'']*rex-obsidian["'\'']/ ||
    /pcall[[:space:]]*\([[:space:]]*require[[:space:]]*,[[:space:]]*["'\''][^"'\'']*rex-obsidian["'\'']/ ||
    /sudovinh\/rex-obsidian/ { print NR ": " $0 }
  ' "$INIT"
}

say "Rex config: $INIT"

if [ -f "$INIT" ] && ! check_config; then
  die "$INIT has errors already; fix them first (rex config check)"
fi

HAND=$(hand_requires)
HAS_BLOCK=0
[ -f "$INIT" ] && grep -qF -e "$BEGIN_MARK" "$INIT" && HAS_BLOCK=1
if [ -n "$HAND" ]; then
  case $HAND in
    *sudovinh/rex-obsidian*) die "init.lua loads rex-obsidian with a plugin manager (Amber or lazy.rex); update it there instead" ;;
  esac
  if ! printf '%s\n' "$HAND" | grep -qE "[\"']rex-obsidian[\"']"; then
    say "init.lua already loads rex-obsidian from another folder:"
    say "$HAND"
    die "update that clone with git pull instead"
  fi
fi

# Pick the newest release tag. Releases are what Amber and the changelog track; main can
# hold unreleased work.
# Release candidates (v1.2.0-rc1) are skipped.
latest_tag() { # DIR
  git -C "$1" tag -l 'v*' --sort=-v:refname | grep -v -- - | head -n 1 || true
}

OLD_HEAD=
CLONED=0
if [ -d "$DEST/.git" ]; then
  origin=$(git -C "$DEST" remote get-url origin 2>/dev/null || true)
  case $origin in
    "$REPO" | "$REPO.git" | *github.com[:/]sudovinh/rex-obsidian | *github.com[:/]sudovinh/rex-obsidian.git) ;;
    *) die "$DEST is a clone of '$origin', not rex-obsidian; move it and run again" ;;
  esac
  [ -z "$(git -C "$DEST" status --porcelain)" ] || die "$DEST has local changes; commit or discard them first"
  OLD_HEAD=$(git -C "$DEST" rev-parse HEAD)
  say "Updating $DEST"
  git -C "$DEST" fetch --quiet --tags origin
  if git -C "$DEST" symbolic-ref -q HEAD >/dev/null; then
    # A hand-made clone on a branch keeps following it.
    git -C "$DEST" pull --quiet --ff-only
  else
    tag=$(latest_tag "$DEST")
    [ -n "$tag" ] || die "no release tags found in $REPO"
    git -C "$DEST" -c advice.detachedHead=false checkout --quiet "$tag"
  fi
elif [ -e "$DEST" ]; then
  die "$DEST exists and is not a rex-obsidian clone; move it and run again"
else
  mkdir -p "$CONFIG_DIR"
  say "Cloning $REPO into $DEST"
  # Clone and check out the release beside DEST, then move it into place, so an
  # interrupted run never leaves a clone on main that later runs would keep following.
  tmp=$DEST.installing.$$
  rm -rf "$tmp"
  git clone --quiet "$REPO" "$tmp" || {
    rm -rf "$tmp"
    die "could not clone $REPO"
  }
  tag=$(latest_tag "$tmp")
  if [ -n "$tag" ]; then
    git -C "$tmp" -c advice.detachedHead=false checkout --quiet "$tag"
  fi
  mv "$tmp" "$DEST"
  CLONED=1
fi
say "rex-obsidian at $(git -C "$DEST" describe --tags --always)"

BACKUP=
CREATED=0
LOADS=1
if [ "$HAS_BLOCK" = 1 ] || [ -n "$HAND" ]; then
  say "init.lua already loads rex-obsidian; leaving it as is"
elif ask "Add rex-obsidian to $INIT?"; then
  if [ -f "$INIT" ]; then
    BACKUP=$INIT.bak.$(date +%Y%m%d%H%M%S)
    cp -p "$INIT" "$BACKUP"
    say "Backed up init.lua to $BACKUP"
    # Start on a new line if the file doesn't end with one.
    [ -z "$(tail -c 1 "$INIT")" ] || printf '\n' >>"$INIT"
  else
    CREATED=1
  fi
  cat >>"$INIT" <<EOF
$BEGIN_MARK (added by install.sh; uninstall.sh removes it)
do
  local ok, obsidian = pcall(require, "rex-obsidian")
  if ok then
    obsidian.setup({})
  else
    rex.log("error", "rex-obsidian: " .. tostring(obsidian))
  end
end
$END_MARK
EOF
  say "Added the setup block to $INIT"
else
  LOADS=0
  say "Skipped init.lua. Add the setup block from the README by hand."
fi

if ! check_config || { [ "$LOADS" = 1 ] && ! plugin_loaded; }; then
  rex config check "$INIT" >&2 || true
  if [ -n "$BACKUP" ]; then
    cp -p "$BACKUP" "$INIT"
    say "Restored $INIT from $BACKUP" >&2
  elif [ "$CREATED" = 1 ]; then
    rm -f "$INIT"
  fi
  if [ "$CLONED" = 1 ]; then
    rm -rf "$DEST"
  elif [ -n "$OLD_HEAD" ]; then
    git -C "$DEST" reset --quiet --hard "$OLD_HEAD"
    say "Put $DEST back at $OLD_HEAD" >&2
  fi
  die "rex config check failed or rex-obsidian did not load after installing; nothing was kept"
fi

if [ "$HAVE_REX" = 0 ]; then
  say "rex not found on PATH; run 'rex config reload' once it is."
elif [ "$RELOAD" = 1 ]; then
  rex config reload
else
  say "Run 'rex config reload' to load it."
fi

say "Done. Next: run 'Obsidian: Set Up…' from the Rex palette."
}

main "$@"
