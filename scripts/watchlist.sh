#!/usr/bin/env bash
set -euo pipefail

# instagram-hikerapi: Competitor watchlist and monitoring
# Usage: watchlist.sh <add|remove|list|scan> [options]

readonly BASE_URL="https://api.instagrapi.com"
readonly SCRIPT_NAME="$(basename "$0")"
readonly WATCHLIST_DIR="$HOME/.config/hikerapi"
readonly WATCHLIST_FILE="${WATCHLIST_DIR}/watchlist.json"
readonly DEFAULT_DAYS=3
readonly DEFAULT_DELAY="0.2"

# --- helpers ---

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME <command> [options]

Commands:
  add <username>          Add account to watchlist
  remove <username>       Remove account from watchlist
  list                    Show all watched accounts
  scan                    Scan watchlist for new/trending reels

Scan Options:
  --days <N>              Reels from last N days (default: 3)
  --min-views <N>         Minimum views filter (default: 0)
  --username <name>       Scan only this account
  --limit <N>             Max reels per account (default: 20)
  --delay <sec>           Delay between API calls (default: 0.2)
  --csv                   Output in CSV format
  --help                  Show this help

Environment:
  HIKERAPI_KEY            API key (or ~/.config/hikerapi/api-key)

Watchlist file: ${WATCHLIST_FILE}

Examples:
  $SCRIPT_NAME add natgeo
  $SCRIPT_NAME add bbcnews
  $SCRIPT_NAME list
  $SCRIPT_NAME scan --days 7
  $SCRIPT_NAME scan --days 3 --min-views 100000
  $SCRIPT_NAME scan --username natgeo --days 7
  $SCRIPT_NAME scan --days 7 --csv > report.csv
  $SCRIPT_NAME remove natgeo
EOF
    exit 0
}

die() { echo "ERROR: $*" >&2; exit 1; }

check_deps() {
    command -v curl >/dev/null 2>&1 || die "curl is required but not installed"
    command -v jq >/dev/null 2>&1 || die "jq is required but not installed (brew install jq / apt install jq)"
}

load_api_key() {
    if [[ -n "${HIKERAPI_KEY:-}" ]]; then
        echo "$HIKERAPI_KEY"
        return
    fi
    local key_file="$HOME/.config/hikerapi/api-key"
    if [[ -f "$key_file" ]]; then
        cat "$key_file" | tr -d '[:space:]'
        return
    fi
    die "API key not found. Set HIKERAPI_KEY env var or create ~/.config/hikerapi/api-key"
}

api_get() {
    local endpoint="$1"
    shift
    local url="${BASE_URL}${endpoint}"
    local response
    response=$(curl -s -w "\n%{http_code}" \
        -H "x-access-key: ${API_KEY}" \
        "$url" "$@" 2>/dev/null) || die "curl failed for $url"

    local http_code body
    http_code=$(echo "$response" | tail -1)
    body=$(echo "$response" | sed '$d')

    if [[ "$http_code" -ge 400 ]]; then
        die "API error $http_code: $body"
    fi
    echo "$body"
}

days_ago_ts() {
    local days="$1"
    if command -v python3 >/dev/null 2>&1; then
        python3 -c "import time; print(int(time.time() - $days * 86400))"
    elif [[ "$(uname)" == "Darwin" ]]; then
        date -v-"${days}d" +%s
    else
        date -d "$days days ago" +%s
    fi
}

format_number() {
    local n="$1"
    if [[ "$n" -ge 1000000 ]]; then
        printf "%.1fM" "$(echo "$n / 1000000" | bc -l)"
    elif [[ "$n" -ge 1000 ]]; then
        printf "%.1fK" "$(echo "$n / 1000" | bc -l)"
    else
        echo "$n"
    fi
}

ensure_watchlist() {
    mkdir -p "$WATCHLIST_DIR"
    if [[ ! -f "$WATCHLIST_FILE" ]]; then
        echo '{"accounts":[]}' > "$WATCHLIST_FILE"
    fi
}

# --- commands ---

cmd_add() {
    local username="$1"
    ensure_watchlist

    # check if already exists
    local exists
    exists=$(jq -r --arg u "$username" '.accounts[] | select(.username == $u) | .username' "$WATCHLIST_FILE")
    if [[ -n "$exists" ]]; then
        echo "Account @${username} is already in watchlist"
        return
    fi

    # resolve user_id
    echo "Resolving @${username}..."
    local data
    data=$(api_get "/v2/user/by/username" --data-urlencode "username=$username")

    local user_id full_name followers
    user_id=$(echo "$data" | jq -r '.pk // .pk_id // .id // empty')
    full_name=$(echo "$data" | jq -r '.full_name // ""')
    followers=$(echo "$data" | jq -r '.follower_count // 0')

    if [[ -z "$user_id" || "$user_id" == "null" ]]; then
        die "Could not resolve user_id for @${username}"
    fi

    local now
    now=$(date -u +"%Y-%m-%dT%H:%M:%SZ")

    # add to watchlist
    local tmp
    tmp=$(mktemp)
    jq --arg u "$username" --arg id "$user_id" --arg name "$full_name" \
       --argjson followers "$followers" --arg added "$now" \
       '.accounts += [{
            username: $u,
            user_id: $id,
            full_name: $name,
            followers: $followers,
            added_at: $added
        }]' "$WATCHLIST_FILE" > "$tmp"
    mv "$tmp" "$WATCHLIST_FILE"

    echo "Added @${username} (id: ${user_id}, followers: ${followers}) to watchlist"
}

cmd_remove() {
    local username="$1"
    ensure_watchlist

    local exists
    exists=$(jq -r --arg u "$username" '.accounts[] | select(.username == $u) | .username' "$WATCHLIST_FILE")
    if [[ -z "$exists" ]]; then
        echo "Account @${username} is not in watchlist"
        return
    fi

    local tmp
    tmp=$(mktemp)
    jq --arg u "$username" '.accounts = [.accounts[] | select(.username != $u)]' "$WATCHLIST_FILE" > "$tmp"
    mv "$tmp" "$WATCHLIST_FILE"

    echo "Removed @${username} from watchlist"
}

cmd_list() {
    ensure_watchlist

    local count
    count=$(jq '.accounts | length' "$WATCHLIST_FILE")

    echo "=== Watchlist (${count} accounts) ==="

    if [[ "$count" -eq 0 ]]; then
        echo "No accounts in watchlist. Use: $SCRIPT_NAME add <username>"
        return
    fi

    printf "%-20s %-14s %-12s %-24s\n" "USERNAME" "USER_ID" "FOLLOWERS" "ADDED"
    printf "%s\n" "$(printf '%.0s-' {1..75})"

    jq -r '.accounts[] | "\(.username)\t\(.user_id)\t\(.followers)\t\(.added_at)"' "$WATCHLIST_FILE" |
    while IFS=$'\t' read -r username user_id followers added; do
        printf "%-20s %-14s %-12s %-24s\n" "@${username}" "$user_id" "$(format_number "$followers")" "$added"
    done
}

cmd_scan() {
    local days="$1"
    local min_views="$2"
    local filter_username="$3"
    local limit="$4"
    local delay="$5"
    local csv_mode="$6"

    ensure_watchlist

    local accounts
    if [[ -n "$filter_username" ]]; then
        accounts=$(jq -r --arg u "$filter_username" '[.accounts[] | select(.username == $u)]' "$WATCHLIST_FILE")
        local count
        count=$(echo "$accounts" | jq 'length')
        if [[ "$count" -eq 0 ]]; then
            die "@${filter_username} is not in watchlist. Add it first: $SCRIPT_NAME add ${filter_username}"
        fi
    else
        accounts=$(jq -r '.accounts' "$WATCHLIST_FILE")
    fi

    local total_accounts
    total_accounts=$(echo "$accounts" | jq 'length')

    if [[ "$total_accounts" -eq 0 ]]; then
        die "No accounts to scan. Use: $SCRIPT_NAME add <username>"
    fi

    local cutoff
    cutoff=$(days_ago_ts "$days")

    if [[ "$csv_mode" == "true" ]]; then
        echo "username,code,views,likes,comments,er%,taken_at,caption"
    else
        echo "=== Scanning ${total_accounts} account(s) — last ${days} days ==="
        echo ""
    fi

    local all_reels="[]"

    for i in $(seq 0 $((total_accounts - 1))); do
        local username user_id
        username=$(echo "$accounts" | jq -r ".[$i].username")
        user_id=$(echo "$accounts" | jq -r ".[$i].user_id")

        if [[ "$csv_mode" != "true" ]]; then
            echo "Scanning @${username} (${user_id})..."
        fi

        # fetch reels
        local page_id=""
        local page=0
        local user_reels_count=0

        while true; do
            local url_params="user_id=${user_id}"
            if [[ -n "$page_id" ]]; then
                url_params="${url_params}&page_id=${page_id}"
            fi

            local data
            data=$(api_get "/v2/user/clips?${url_params}" 2>/dev/null) || {
                echo "  Warning: failed to fetch reels for @${username}" >&2
                break
            }
            sleep "$delay"

            local items
            items=$(echo "$data" | jq -r '.items // .response.items // []')
            local count
            count=$(echo "$items" | jq 'length')

            if [[ "$count" -eq 0 ]]; then
                break
            fi

            # extract and filter by date
            local batch
            batch=$(echo "$items" | jq --argjson cutoff "$cutoff" --arg user "$username" '[
                .[] |
                (.media // .) as $m |
                {
                    username: $user,
                    code: ($m.code // ""),
                    play_count: ($m.play_count // $m.view_count // 0),
                    like_count: ($m.like_count // 0),
                    comment_count: ($m.comment_count // 0),
                    taken_at: ($m.taken_at // 0),
                    caption: ($m.caption.text // "N/A")
                } |
                select(.taken_at >= $cutoff)
            ]')

            local filtered_count
            filtered_count=$(echo "$batch" | jq 'length')

            all_reels=$(echo "$all_reels $batch" | jq -s 'add')
            user_reels_count=$((user_reels_count + filtered_count))

            # stop if we have enough reels for this user
            if [[ "$user_reels_count" -ge "$limit" ]]; then
                break
            fi

            # if oldest reel in batch is before cutoff, stop paginating
            local oldest
            oldest=$(echo "$items" | jq '[.[] | (.media.taken_at // .taken_at // 0)] | min')
            if [[ "$oldest" -lt "$cutoff" ]]; then
                break
            fi

            page_id=$(echo "$data" | jq -r '.paging_info.max_id // .next_max_id // empty' 2>/dev/null || true)
            if [[ -z "$page_id" || "$page_id" == "null" ]]; then
                break
            fi

            page=$((page + 1))
            if [[ "$page" -ge 5 ]]; then
                break
            fi
        done
    done

    # apply min_views filter
    if [[ "$min_views" -gt 0 ]]; then
        all_reels=$(echo "$all_reels" | jq --argjson mv "$min_views" '[.[] | select(.play_count >= $mv)]')
    fi

    # sort by views desc
    all_reels=$(echo "$all_reels" | jq 'sort_by(-.play_count)')

    local total_reels
    total_reels=$(echo "$all_reels" | jq 'length')

    if [[ "$csv_mode" == "true" ]]; then
        echo "$all_reels" | jq -r '.[] |
            (.play_count // 1) as $views |
            (if $views > 0 then ((.like_count + .comment_count) * 100.0 / $views) else 0 end) as $er |
            (.caption // "N/A" | gsub("\n"; " ") | gsub(","; ";") | .[:80]) as $cap |
            "\(.username),\(.code),\(.play_count),\(.like_count),\(.comment_count),\($er | . * 10 | round / 10),\(.taken_at | todate),\($cap)"
        '
        return
    fi

    echo ""
    echo "=== Results: ${total_reels} reels found ==="
    echo ""

    if [[ "$total_reels" -eq 0 ]]; then
        echo "No reels found matching criteria."
        return
    fi

    printf "%-16s %-14s %-10s %-10s %-10s %-7s %-12s %-40s\n" \
        "ACCOUNT" "CODE" "VIEWS" "LIKES" "COMMENTS" "ER%" "DATE" "CAPTION"
    printf "%s\n" "$(printf '%.0s-' {1..125})"

    echo "$all_reels" | jq -r '.[] |
        (.play_count // 1) as $views |
        (if $views > 0 then ((.like_count + .comment_count) * 100.0 / $views) else 0 end) as $er |
        (.caption // "N/A" | gsub("\n"; " ") | .[:37] + (if (. | length) > 37 then "..." else "" end)) as $cap |
        "\(.username)\t\(.code)\t\(.play_count)\t\(.like_count)\t\(.comment_count)\t\($er | . * 10 | round / 10)\t\(.taken_at | todate | .[:10])\t\($cap)"
    ' | while IFS=$'\t' read -r username code views likes comments er date caption; do
        printf "%-16s %-14s %-10s %-10s %-10s %-7s %-12s %-40s\n" \
            "@${username}" "$code" "$(format_number "$views")" "$(format_number "$likes")" \
            "$(format_number "$comments")" "$er" "$date" "$caption"
    done

    # summary
    echo ""
    echo "--- Summary ---"
    echo "$all_reels" | jq -r --arg days "$days" '
        group_by(.username) |
        .[] |
        (.[0].username) as $user |
        (length) as $count |
        (map(.play_count) | add) as $total_views |
        (map(.play_count) | add / length | floor) as $avg_views |
        (map(.like_count + .comment_count) | add / length | floor) as $avg_eng |
        "@\($user): \($count) reels, total views: \($total_views), avg views: \($avg_views), avg engagement: \($avg_eng)"
    '
}

# --- main ---

main() {
    check_deps

    [[ $# -eq 0 ]] && usage

    local command="$1"
    shift

    case "$command" in
        --help|-h) usage ;;
        add|remove|list|scan) ;;
        *) die "Unknown command: $command. Use: add, remove, list, scan" ;;
    esac

    # list doesn't need API key
    if [[ "$command" == "list" ]]; then
        cmd_list
        return
    fi

    API_KEY=$(load_api_key)

    case "$command" in
        add)
            [[ $# -eq 0 ]] && die "Username required. Usage: $SCRIPT_NAME add <username>"
            cmd_add "$1"
            ;;
        remove)
            [[ $# -eq 0 ]] && die "Username required. Usage: $SCRIPT_NAME remove <username>"
            cmd_remove "$1"
            ;;
        scan)
            local days="$DEFAULT_DAYS" min_views=0 filter_username="" limit=20 delay="$DEFAULT_DELAY" csv_mode="false"
            while [[ $# -gt 0 ]]; do
                case "$1" in
                    --days|-d)       days="$2"; shift ;;
                    --min-views)     min_views="$2"; shift ;;
                    --username|-u)   filter_username="$2"; shift ;;
                    --limit|-l)      limit="$2"; shift ;;
                    --delay)         delay="$2"; shift ;;
                    --csv)           csv_mode="true" ;;
                    *) die "Unknown scan option: $1" ;;
                esac
                shift
            done
            cmd_scan "$days" "$min_views" "$filter_username" "$limit" "$delay" "$csv_mode"
            ;;
    esac
}

main "$@"
