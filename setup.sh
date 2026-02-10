#!/bin/bash
# setup.sh — Configure Claude Code to use the context-bar status line
#
# Usage:
#   bash setup.sh
#   bash setup.sh --jira-url https://mycompany.atlassian.net/browse --jira-keys PROJ,TEAM

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
SETTINGS_FILE="$HOME/.claude/settings.json"

# Parse arguments
JIRA_BASE_URL=""
JIRA_PROJECT_KEYS=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --jira-url) JIRA_BASE_URL="$2"; shift 2 ;;
        --jira-keys) JIRA_PROJECT_KEYS="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

# Check dependencies
command -v jq &>/dev/null || { echo "Error: jq is required. Install with: brew install jq"; exit 1; }

# Build the status line command
CMD="bash ${SCRIPT_DIR}/scripts/context-bar.sh"
if [[ -n "$JIRA_BASE_URL" && -n "$JIRA_PROJECT_KEYS" ]]; then
    CMD="JIRA_BASE_URL=${JIRA_BASE_URL} JIRA_PROJECT_KEYS=${JIRA_PROJECT_KEYS} ${CMD}"
fi

# Create settings file if it doesn't exist
mkdir -p "$(dirname "$SETTINGS_FILE")"
if [[ ! -f "$SETTINGS_FILE" ]]; then
    echo '{}' > "$SETTINGS_FILE"
fi

# Update settings with jq
jq --arg cmd "$CMD" '.statusLine = {"type": "command", "command": $cmd}' "$SETTINGS_FILE" > "${SETTINGS_FILE}.tmp" \
    && mv "${SETTINGS_FILE}.tmp" "$SETTINGS_FILE"

echo "Done! Status line configured in $SETTINGS_FILE"
echo "Command: $CMD"
echo ""
echo "Restart Claude Code to see the changes."

# Optional: glab setup hint
if ! command -v glab &>/dev/null; then
    echo ""
    echo "Tip: Install glab for GitLab MR status in the status line:"
    echo "  brew install glab"
    echo "  glab auth login --hostname your-gitlab.com"
fi
