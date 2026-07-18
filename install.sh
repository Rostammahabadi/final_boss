#!/usr/bin/env bash
# final-boss skill installer
#
# Installs the final-boss skill for Claude Code, Codex CLI, and Hermes Agent.
#
# Usage:
#   ./install.sh              # auto-detect installed harnesses and install to each
#   ./install.sh claude       # install only for Claude Code   (~/.claude/skills/)
#   ./install.sh codex        # install only for Codex CLI     (~/.codex/skills/)
#   ./install.sh hermes       # install only for Hermes Agent  (~/.hermes/skills/)
#   ./install.sh all          # install for all three (creates dirs if missing)
set -euo pipefail

SKILL_NAME="final-boss"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="$SCRIPT_DIR/skills/$SKILL_NAME/SKILL.md"

if [[ ! -f "$SRC" ]]; then
  echo "error: $SRC not found — run this script from a clone of the repo" >&2
  exit 1
fi

install_to() {
  local harness="$1" base="$2" strip_fork="$3"
  local dest_dir="$base/skills/$SKILL_NAME"
  mkdir -p "$dest_dir"
  if [[ "$strip_fork" == "yes" ]]; then
    # `context: fork` is Claude Code-specific frontmatter; drop it elsewhere
    sed '/^context: fork$/d' "$SRC" > "$dest_dir/SKILL.md"
  else
    cp "$SRC" "$dest_dir/SKILL.md"
  fi
  echo "installed for $harness -> $dest_dir/SKILL.md"
}

target="${1:-auto}"
installed=0

want() {
  local harness="$1" base="$2"
  case "$target" in
    all|"$harness") return 0 ;;
    auto) [[ -d "$base" ]] ;;
    *) return 1 ;;
  esac
}

case "$target" in
  auto|all|claude|codex|hermes) ;;
  *) echo "usage: $0 [claude|codex|hermes|all]" >&2; exit 1 ;;
esac

if want claude "$HOME/.claude"; then
  install_to "Claude Code" "$HOME/.claude" no
  installed=$((installed + 1))
fi
if want codex "$HOME/.codex"; then
  install_to "Codex CLI" "$HOME/.codex" yes
  installed=$((installed + 1))
fi
if want hermes "$HOME/.hermes"; then
  install_to "Hermes Agent" "$HOME/.hermes" yes
  installed=$((installed + 1))
fi

if [[ "$installed" -eq 0 ]]; then
  echo "No supported harness found (~/.claude, ~/.codex, ~/.hermes)." >&2
  echo "Run '$0 all' to install for all three anyway, or '$0 <harness>' for one." >&2
  exit 1
fi

echo "Done. Invoke with /final-boss (Claude Code) or ask your agent to run the final-boss skill."
