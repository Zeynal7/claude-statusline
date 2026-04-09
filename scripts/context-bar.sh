#!/bin/bash

# Color theme: gray, orange, blue, teal, green, lavender, rose, gold, slate, cyan
# Preview colors with: bash scripts/color-preview.sh
COLOR="blue"

# Color codes
C_RESET='\033[0m'
C_GRAY='\033[38;5;245m'  # explicit gray for default text
C_BAR_EMPTY='\033[38;5;238m'
case "$COLOR" in
    orange)   C_ACCENT='\033[38;5;173m' ;;
    blue)     C_ACCENT='\033[38;5;74m' ;;
    teal)     C_ACCENT='\033[38;5;66m' ;;
    green)    C_ACCENT='\033[38;5;71m' ;;
    lavender) C_ACCENT='\033[38;5;139m' ;;
    rose)     C_ACCENT='\033[38;5;132m' ;;
    gold)     C_ACCENT='\033[38;5;136m' ;;
    slate)    C_ACCENT='\033[38;5;60m' ;;
    cyan)     C_ACCENT='\033[38;5;37m' ;;
    *)        C_ACCENT="$C_GRAY" ;;  # gray: all same color
esac

input=$(cat)

# Extract model, directory, and cwd
model=$(echo "$input" | jq -r '.model.display_name // .model.id // "?"')
cwd=$(echo "$input" | jq -r '.cwd // empty')
dir=$(basename "$cwd" 2>/dev/null || echo "?")

# Get git branch, uncommitted file count, and sync status
branch=""
git_status=""
if [[ -n "$cwd" && -d "$cwd" ]]; then
    branch=$(git -C "$cwd" branch --show-current 2>/dev/null)
    if [[ -n "$branch" ]]; then
        # Count uncommitted files
        file_count=$(git -C "$cwd" --no-optional-locks status --porcelain -uall 2>/dev/null | wc -l | tr -d ' ')

        # Check sync status with upstream
        sync_status=""
        upstream=$(git -C "$cwd" rev-parse --abbrev-ref @{upstream} 2>/dev/null)
        if [[ -n "$upstream" ]]; then
            # Get last fetch time
            fetch_head="$cwd/.git/FETCH_HEAD"
            fetch_ago=""
            if [[ -f "$fetch_head" ]]; then
                fetch_time=$(stat -f %m "$fetch_head" 2>/dev/null || stat -c %Y "$fetch_head" 2>/dev/null)
                if [[ -n "$fetch_time" ]]; then
                    now=$(date +%s)
                    diff=$((now - fetch_time))
                    if [[ $diff -lt 60 ]]; then
                        fetch_ago="<1m ago"
                    elif [[ $diff -lt 3600 ]]; then
                        fetch_ago="$((diff / 60))m ago"
                    elif [[ $diff -lt 86400 ]]; then
                        fetch_ago="$((diff / 3600))h ago"
                    else
                        fetch_ago="$((diff / 86400))d ago"
                    fi
                fi
            fi

            counts=$(git -C "$cwd" rev-list --left-right --count HEAD...@{upstream} 2>/dev/null)
            ahead=$(echo "$counts" | cut -f1)
            behind=$(echo "$counts" | cut -f2)
            if [[ "$ahead" -eq 0 && "$behind" -eq 0 ]]; then
                if [[ -n "$fetch_ago" ]]; then
                    sync_status="synced ${fetch_ago}"
                else
                    sync_status="synced"
                fi
            elif [[ "$ahead" -gt 0 && "$behind" -eq 0 ]]; then
                sync_status="${ahead} ahead"
            elif [[ "$ahead" -eq 0 && "$behind" -gt 0 ]]; then
                sync_status="${behind} behind"
            else
                sync_status="${ahead} ahead, ${behind} behind"
            fi
        else
            sync_status="local"
        fi

        # Build git status string (compact)
        if [[ "$file_count" -eq 0 ]]; then
            git_status="(clean, ${sync_status})"
        elif [[ "$file_count" -eq 1 ]]; then
            single_file=$(git -C "$cwd" --no-optional-locks status --porcelain -uall 2>/dev/null | head -1 | sed 's/^...//')
            git_status="(${single_file}, ${sync_status})"
        else
            git_status="(${file_count} changed, ${sync_status})"
        fi
    fi
fi

# Get transcript path for context calculation and last message feature
transcript_path=$(echo "$input" | jq -r '.transcript_path // empty')

# Get context window size from JSON (accurate), but calculate tokens from transcript
# (more accurate than total_input_tokens which excludes system prompt/tools/memory)
# See: github.com/anthropics/claude-code/issues/13652
max_context=$(echo "$input" | jq -r '.context_window.context_window_size // 200000')
max_k=$((max_context / 1000))

# Calculate context bar from transcript
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
    context_length=$(jq -s '
        map(select(.message.usage and .isSidechain != true and .isApiErrorMessage != true)) |
        last |
        if . then
            (.message.usage.input_tokens // 0) +
            (.message.usage.cache_read_input_tokens // 0) +
            (.message.usage.cache_creation_input_tokens // 0)
        else 0 end
    ' < "$transcript_path")

    # 20k baseline: includes system prompt (~3k), tools (~15k), memory (~300),
    # plus ~2k for git status, env block, XML framing, and other dynamic context
    baseline=20000
    bar_width=6

    if [[ "$context_length" -gt 0 ]]; then
        pct=$((context_length * 100 / max_context))
        pct_prefix=""
    else
        # At conversation start, ~20k baseline is already loaded
        pct=$((baseline * 100 / max_context))
        pct_prefix="~"
    fi

    [[ $pct -gt 100 ]] && pct=100

    bar=""
    for ((i=0; i<bar_width; i++)); do
        bar_start=$((i * 100 / bar_width))
        progress=$((pct - bar_start))
        threshold=$((100 / bar_width))
        if [[ $progress -ge $((threshold * 3 / 4)) ]]; then
            bar+="${C_ACCENT}█${C_RESET}"
        elif [[ $progress -ge $((threshold / 4)) ]]; then
            bar+="${C_ACCENT}▄${C_RESET}"
        else
            bar+="${C_BAR_EMPTY}░${C_RESET}"
        fi
    done

    ctx="${bar} ${C_GRAY}${pct_prefix}${pct}%/${max_k}k"
else
    # Transcript not available yet - show baseline estimate
    baseline=20000
    bar_width=6
    pct=$((baseline * 100 / max_context))
    [[ $pct -gt 100 ]] && pct=100

    bar=""
    for ((i=0; i<bar_width; i++)); do
        bar_start=$((i * 100 / bar_width))
        progress=$((pct - bar_start))
        threshold=$((100 / bar_width))
        if [[ $progress -ge $((threshold * 3 / 4)) ]]; then
            bar+="${C_ACCENT}█${C_RESET}"
        elif [[ $progress -ge $((threshold / 4)) ]]; then
            bar+="${C_ACCENT}▄${C_RESET}"
        else
            bar+="${C_BAR_EMPTY}░${C_RESET}"
        fi
    done

    ctx="${bar} ${C_GRAY}~${pct}%/${max_k}k"
fi

# Extract Jira ticket from branch name (e.g., task/PROJ-1435-description -> PROJ-1435)
# Configure via env vars: JIRA_BASE_URL and JIRA_PROJECT_KEYS (comma-separated)
JIRA_BASE_URL="${JIRA_BASE_URL:-}"
JIRA_PROJECT_KEYS="${JIRA_PROJECT_KEYS:-}"
jira_ticket=""
jira_url=""
if [[ -n "$branch" && -n "$JIRA_BASE_URL" && -n "$JIRA_PROJECT_KEYS" ]]; then
    # Build regex pattern from project keys (e.g., "ABBI,DCT" -> "(ABBI|DCT)-[0-9]+")
    jira_pattern="($(echo "$JIRA_PROJECT_KEYS" | tr ',' '|'))-[0-9]+"
    if [[ "$branch" =~ $jira_pattern ]]; then
        jira_ticket="${BASH_REMATCH[0]}"
        jira_url="${JIRA_BASE_URL%/}/${jira_ticket}"
    fi
fi

# Truncate helper (preserves meaning with ellipsis)
_trunc() {
    local str="$1" max="$2"
    if [[ ${#str} -gt $max ]]; then
        printf '%s…' "${str:0:$((max-1))}"
    else
        printf '%s' "$str"
    fi
}

# Calculate available space for dir + branch to prevent line wrap
term_w=$(tput cols 2>/dev/null || echo 120)
# Fixed overhead: model + separators + git_status + context bar (approx)
ctx_plain="xxxxxx ${pct_prefix:-}${pct}%/${max_k}k"
fixed_len=$(( ${#model} + 3 + 2 + 3 + ${#git_status} + 3 + ${#ctx_plain} + 2 ))
[[ -n "$branch" ]] || fixed_len=$(( ${#model} + 3 + 2 + 3 + ${#ctx_plain} + 2 ))
avail=$(( term_w - fixed_len ))
[[ $avail -lt 10 ]] && avail=10

if [[ -n "$branch" ]]; then
    # Dir gets fixed small cap, branch gets the rest
    dir_max=12
    [[ ${#dir} -lt $dir_max ]] && dir_max=${#dir}
    branch_max=$(( avail - dir_max ))
    [[ $branch_max -lt 50 ]] && branch_max=50
else
    dir_max=$avail
fi

dir_display=$(_trunc "$dir" "$dir_max")
branch_display=$(_trunc "$branch" "${branch_max:-40}")

# Build output: Model | Dir | Branch (uncommitted) | Context
output="${C_ACCENT}${model}${C_GRAY} | 📁${dir_display}"
[[ -n "$branch" ]] && output+=" | 🔀${branch_display} ${git_status}"
output+=" | ${ctx}${C_RESET}"

printf '%b\n' "$output"

# Helper: create clickable terminal hyperlink (OSC 8)
hyperlink() { printf '\033]8;;%s\033\\%s\033]8;;\033\\' "$1" "$2"; }

# Get MR status via glab (cached for 30s to avoid slowdowns)
mr_display=""
if [[ -n "$branch" ]] && command -v glab &>/dev/null; then
    # Check if branch is pushed to remote
    branch_pushed=false
    git -C "$cwd" rev-parse --verify "refs/remotes/origin/${branch}" &>/dev/null && branch_pushed=true

    if ! $branch_pushed; then
        mr_display="not pushed"
    else
        cache_dir="/tmp/claude-statusline-cache"
        mkdir -p "$cache_dir"
        cache_file="${cache_dir}/mr-$(echo "$branch" | tr '/' '-')"
        cache_ttl=30

        use_cache=false
        if [[ -f "$cache_file" ]]; then
            cache_age=$(( $(date +%s) - $(stat -f %m "$cache_file" 2>/dev/null || stat -c %Y "$cache_file" 2>/dev/null) ))
            [[ $cache_age -lt $cache_ttl ]] && use_cache=true
        fi

        # Get repo web URL from git remote
        repo_url=$(git -C "$cwd" remote get-url origin 2>/dev/null | sed 's/\.git$//' | sed 's|^git@\([^:]*\):|https://\1/|')

        if $use_cache; then
            mr_display=$(cat "$cache_file")
        else
            # Get project path for API calls (URL-encoded)
            project_path=$(echo "$repo_url" | sed 's|https://[^/]*/||' | jq -sRr @uri)

            mr_json=$(glab mr list --source-branch "$branch" -F json 2>/dev/null)
            if [[ -n "$mr_json" && "$mr_json" != "[]" ]]; then
                mr_state=$(echo "$mr_json" | jq -r '.[0].state // empty')
                mr_iid=$(echo "$mr_json" | jq -r '.[0].iid // empty')
                mr_approvals=$(echo "$mr_json" | jq -r '.[0].upvotes // 0')
                mr_draft=$(echo "$mr_json" | jq -r '.[0].draft // false')
                mr_link="${repo_url}/-/merge_requests/${mr_iid}"
                label="!${mr_iid}"
                if [[ "$mr_draft" == "true" ]]; then
                    label+=" draft"
                elif [[ "$mr_state" == "merged" ]]; then
                    label+=" merged"
                elif [[ "$mr_approvals" -gt 0 ]]; then
                    label+=" approved(${mr_approvals})"
                else
                    label+=" open"
                fi
                # Get unresolved discussions count
                unresolved=$(glab api "projects/${project_path}/merge_requests/${mr_iid}/discussions" 2>/dev/null \
                    | jq '[.[] | select(.notes[0].resolvable == true and .notes[0].resolved == false)] | length' 2>/dev/null)
                if [[ -n "$unresolved" && "$unresolved" -gt 0 ]]; then
                    label+=" | ${unresolved} unresolved"
                fi
                mr_display="$(hyperlink "$mr_link" "$label")"
            else
                encoded_branch=$(printf '%s' "$branch" | jq -sRr @uri)
                create_link="${repo_url}/-/merge_requests/new?merge_request%5Bsource_branch%5D=${encoded_branch}"
                mr_display="$(hyperlink "$create_link" "no MR · create")"
            fi
            echo "$mr_display" > "$cache_file"
        fi
    fi
fi

# Print Jira URL and MR status on its own line
if [[ -n "$jira_url" || -n "$mr_display" ]]; then
    info_line=""
    [[ -n "$jira_url" ]] && info_line+="🎫 ${jira_url}"
    if [[ -n "$mr_display" ]]; then
        [[ -n "$info_line" ]] && info_line+=" | "
        info_line+="🔗 ${mr_display}"
    fi
    printf '%b\n' "${C_GRAY}${info_line}${C_RESET}"
fi

# Get user's last message (text only, not tool results, skip unhelpful messages)
if [[ -n "$transcript_path" && -f "$transcript_path" ]]; then
    # Calculate visible length (without ANSI codes) - 10 chars for bar + content
    plain_output="${model} | 📁${dir}"
    [[ -n "$branch" ]] && plain_output+=" | 🔀${branch} ${git_status}"
    plain_output+=" | xxxxxxxxxx ${pct}%/${max_k}k"
    max_len=${#plain_output}
    last_user_msg=$(jq -rs '
        # Messages to skip (not useful as context)
        def is_unhelpful:
            startswith("[Request interrupted") or
            startswith("[Request cancelled") or
            . == "";

        [.[] | select(.type == "user") |
         select(.message.content | type == "string" or
                (type == "array" and any(.[]; .type == "text")))] |
        reverse |
        map(.message.content |
            if type == "string" then .
            else [.[] | select(.type == "text") | .text] | join(" ") end |
            gsub("\n"; " ") | gsub("  +"; " ")) |
        map(select(is_unhelpful | not)) |
        first // ""
    ' < "$transcript_path" 2>/dev/null)

    if [[ -n "$last_user_msg" ]]; then
        if [[ ${#last_user_msg} -gt $max_len ]]; then
            echo "💬 ${last_user_msg:0:$((max_len - 3))}..."
        else
            echo "💬 ${last_user_msg}"
        fi
    fi
fi
