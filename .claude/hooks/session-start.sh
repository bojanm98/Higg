#!/bin/bash
# Install video-intelligence skill dependencies in remote (web) sessions.
set -euo pipefail

if [ "${CLAUDE_CODE_REMOTE:-}" != "true" ]; then
  exit 0
fi

# cffi first: the container's Debian-packaged cryptography is missing its
# _cffi_backend, which breaks google-genai's import chain without this.
python3 -m pip install --quiet cffi google-genai >&2

# Make the skill available at the standard user path as well.
mkdir -p "$HOME/.claude/skills"
if [ ! -e "$HOME/.claude/skills/video-intelligence" ]; then
  cp -r "$CLAUDE_PROJECT_DIR/.claude/skills/video-intelligence" "$HOME/.claude/skills/video-intelligence"
fi
