# Claude Code Status Line

A rich status line for [Claude Code](https://claude.ai/claude-code) that shows useful context at a glance.

![status line preview](assets/preview.png)

## What it shows

**Line 1** — Core info with context bar:
```
Opus 4.6 | 📁my-project | 🔀feat/PROJ-123-new-feature (2 files uncommitted, synced 3m ago) | ▄▄░░░░░░░░ 12% of 200k tokens
```

**Line 2** — Jira + GitLab MR status (optional):
```
🎫 https://mycompany.atlassian.net/browse/PROJ-123 | 🔗 !456 open | 2 unresolved
```

**Line 3** — Last user message:
```
💬 Add the filtering feature to the stock list screen
```

### Features

- **Model name** — Current Claude model
- **Directory** — Working directory name
- **Git branch** — Current branch with uncommitted file count
- **Sync status** — Ahead/behind remote, last fetch time
- **Context bar** — Visual token usage with percentage
- **Jira ticket URL** — Extracted from branch name (optional, configurable)
- **GitLab MR status** — Open/draft/merged/approved + unresolved comments (optional, requires `glab`)
  - Not pushed → shows `not pushed`
  - Pushed, no MR → clickable `no MR · create` link
  - Has MR → clickable status with unresolved thread count
- **Last message** — Your most recent message for quick context

## Setup

### Quick start

```bash
git clone https://github.com/Zeynal7/claude-statusline.git
cd claude-statusline
bash setup.sh
```

### With Jira integration

```bash
bash setup.sh --jira-url https://mycompany.atlassian.net/browse --jira-keys PROJ,TEAM
```

### With GitLab MR status

Install and authenticate `glab`:

```bash
brew install glab
glab auth login --hostname your-gitlab.com
```

MR status will appear automatically when `glab` is available.

### Manual setup

Add to `~/.claude/settings.json`:

```json
{
  "statusLine": {
    "type": "command",
    "command": "JIRA_BASE_URL=https://mycompany.atlassian.net/browse JIRA_PROJECT_KEYS=PROJ,TEAM bash /path/to/claude-statusline/scripts/context-bar.sh"
  }
}
```

## Configuration

| Env Variable | Description | Example |
|---|---|---|
| `JIRA_BASE_URL` | Jira browse URL (omit to disable) | `https://mycompany.atlassian.net/browse` |
| `JIRA_PROJECT_KEYS` | Comma-separated Jira project keys | `PROJ,TEAM,BUG` |

### Color themes

Edit the `COLOR` variable at the top of `scripts/context-bar.sh`:

```bash
COLOR="blue"  # Options: gray, orange, blue, teal, green, lavender, rose, gold, slate, cyan
```

## Dependencies

- `jq` — JSON processing (required)
- `git` — Branch and sync info (required)
- `glab` — GitLab MR status (optional)

## License

MIT
