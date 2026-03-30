#!/usr/bin/env bash
set -euo pipefail

# instagram-hikerapi: Account analytics via HikerAPI
# Usage: analyze.sh --username <username> [options]

readonly BASE_URL="https://api.instagrapi.com"
readonly SCRIPT_NAME="$(basename "$0")"
readonly DEFAULT_LIMIT=10
readonly DEFAULT_SORT="views"
readonly DEFAULT_DELAY="0.15"

# --- helpers ---

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME <command> [options]

Account Analytics:
  --username <name>       Analyze Instagram account
    --profile-only        Only show profile info (no reels)
    --sort <views|engagement>  Sort reels (default: views)
    --limit <N>           Number of reels to show (default: 10)
    --days <N>            Only reels from last N days
    --delay <sec>         Delay between API calls (default: 0.15)

Media Analytics:
  --comments <media_id>   Get comments for a media
  --likers <media_id>     Get likers for a media

User Data:
  --followers <user_id>   Get followers (use --limit for count)
  --following <user_id>   Get following (use --limit for count)
  --stories <user_id>     Get user stories
  --highlights <user_id>  Get user highlights

Other:
  --balance               Check API balance
  --help                  Show this help

Environment:
  HIKERAPI_KEY            API key (or ~/.config/hikerapi/api-key)

Examples:
  $SCRIPT_NAME --username natgeo
  $SCRIPT_NAME --username natgeo --sort engagement --limit 20
  $SCRIPT_NAME --username natgeo --days 7
  $SCRIPT_NAME --comments 3012345678901234567
  $SCRIPT_NAME --followers 12345678 --limit 50
  $SCRIPT_NAME --balance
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

# timestamp N days ago (unix)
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

# --- commands ---

cmd_balance() {
    local data
    data=$(api_get "/sys/balance")
    echo "=== HikerAPI Balance ==="
    echo "$data" | jq -r '
        "Credits remaining: \(.balance // "N/A")",
        "Plan: \(.plan // "N/A")"
    '
}

cmd_profile() {
    local username="$1"
    local data
    data=$(api_get "/v2/user/by/username" --data-urlencode "username=$username")

    local user_id
    user_id=$(echo "$data" | jq -r '.pk // .pk_id // .id // empty')

    echo "=== Profile: @${username} ==="
    echo "$data" | jq -r '
        "User ID:        \(.pk // .pk_id // .id // "N/A")",
        "Full name:      \(.full_name // "N/A")",
        "Bio:            \(.biography // "N/A")",
        "Followers:      \(.follower_count // "N/A")",
        "Following:      \(.following_count // "N/A")",
        "Posts:          \(.media_count // "N/A")",
        "Verified:       \(.is_verified // false)",
        "Private:        \(.is_private // false)",
        "Category:       \(.category // "N/A")",
        "External URL:   \(.external_url // "N/A")"
    '

    # engagement rate estimate
    local followers posts
    followers=$(echo "$data" | jq -r '.follower_count // 0')
    posts=$(echo "$data" | jq -r '.media_count // 0')
    if [[ "$followers" -gt 0 && "$posts" -gt 0 ]]; then
        echo "---"
        echo "Note: Engagement rate requires media analysis (use full mode without --profile-only)"
    fi

    echo "$user_id"
}

cmd_reels() {
    local user_id="$1"
    local sort_by="$2"
    local limit="$3"
    local days="$4"
    local delay="$5"

    echo ""
    echo "=== Reels (fetching...) ==="

    local all_reels="[]"
    local page_id=""
    local page=0
    local needed=$((limit * 2))  # fetch extra for filtering

    while true; do
        local url_params="user_id=${user_id}"
        if [[ -n "$page_id" ]]; then
            url_params="${url_params}&page_id=${page_id}"
        fi

        local data
        data=$(api_get "/v2/user/clips?${url_params}")
        sleep "$delay"

        local items
        items=$(echo "$data" | jq -r '.items // .response.items // []')
        local count
        count=$(echo "$items" | jq 'length')

        if [[ "$count" -eq 0 ]]; then
            break
        fi

        # extract reel data
        local reels_batch
        reels_batch=$(echo "$items" | jq '[.[] | {
            code: (.media.code // .code // ""),
            caption: (.media.caption.text // .caption.text // "N/A"),
            play_count: (.media.play_count // .play_count // 0),
            view_count: (.media.view_count // .view_count // 0),
            like_count: (.media.like_count // .like_count // 0),
            comment_count: (.media.comment_count // .comment_count // 0),
            taken_at: (.media.taken_at // .taken_at // 0),
            pk: (.media.pk // .pk // ""),
            media_type: (.media.media_type // .media_type // 0)
        }]')

        all_reels=$(echo "$all_reels $reels_batch" | jq -s 'add')

        local total
        total=$(echo "$all_reels" | jq 'length')
        page=$((page + 1))

        # get next page
        page_id=$(echo "$data" | jq -r '.paging_info.max_id // .next_max_id // .page_info.end_cursor // empty' 2>/dev/null || true)

        if [[ -z "$page_id" || "$page_id" == "null" || "$total" -ge "$needed" ]]; then
            break
        fi

        # safety: max 10 pages
        if [[ "$page" -ge 10 ]]; then
            break
        fi
    done

    local total
    total=$(echo "$all_reels" | jq 'length')
    echo "Fetched $total reels total"

    # filter by days if set
    if [[ "$days" -gt 0 ]]; then
        local cutoff
        cutoff=$(days_ago_ts "$days")
        all_reels=$(echo "$all_reels" | jq --argjson cutoff "$cutoff" '[.[] | select(.taken_at >= $cutoff)]')
        local filtered
        filtered=$(echo "$all_reels" | jq 'length')
        echo "After filtering (last ${days} days): $filtered reels"
    fi

    # sort
    local sort_key
    case "$sort_by" in
        views)
            sort_key=".play_count // .view_count"
            ;;
        engagement)
            sort_key="((.like_count + .comment_count) * 1.0 / ([.play_count, 1] | max))"
            ;;
        *)
            sort_key=".play_count"
            ;;
    esac

    # sort and limit
    local sorted
    sorted=$(echo "$all_reels" | jq --arg limit "$limit" "sort_by(-($sort_key)) | .[:(\$limit | tonumber)]")

    # calculate avg engagement
    local avg_engagement
    avg_engagement=$(echo "$all_reels" | jq '
        if length == 0 then 0
        else
            (map(.like_count + .comment_count) | add) / length
        end
    ')

    local avg_views
    avg_views=$(echo "$all_reels" | jq '
        if length == 0 then 0
        else
            (map(.play_count // .view_count // 0) | add) / length
        end | floor
    ')

    echo ""
    echo "Avg views: $(format_number "$avg_views") | Avg engagement: $(format_number "$(printf '%.0f' "$avg_engagement")")"
    echo ""

    # table header
    printf "%-4s %-14s %-10s %-10s %-10s %-8s %-50s\n" \
        "#" "CODE" "VIEWS" "LIKES" "COMMENTS" "ER%" "CAPTION"
    printf "%s\n" "$(printf '%.0s-' {1..110})"

    # table rows
    echo "$sorted" | jq -r --arg sort "$sort_by" '
        to_entries[] |
        .key as $i |
        .value |
        ($i + 1) as $num |
        (.play_count // .view_count // 1) as $views |
        (if $views > 0 then ((.like_count + .comment_count) * 100.0 / $views) else 0 end) as $er |
        (.caption // "N/A" | gsub("\n"; " ") | .[:47] + (if (. | length) > 47 then "..." else "" end)) as $cap |
        "\($num)\t\(.code)\t\($views)\t\(.like_count)\t\(.comment_count)\t\($er | . * 10 | round / 10)\t\($cap)"
    ' | while IFS=$'\t' read -r num code views likes comments er caption; do
        printf "%-4s %-14s %-10s %-10s %-10s %-8s %-50s\n" \
            "$num" "$code" "$(format_number "$views")" "$(format_number "$likes")" "$(format_number "$comments")" "$er" "$caption"
    done
}

cmd_comments() {
    local media_id="$1"
    local data
    data=$(api_get "/v2/media/comments?media_id=${media_id}")

    echo "=== Comments for media ${media_id} ==="
    echo "$data" | jq -r '
        (.comments // .items // [])[:20] |
        .[] |
        "@\(.user.username // "unknown"): \(.text // "N/A")"
    '
}

cmd_likers() {
    local media_id="$1"
    local data
    data=$(api_get "/v2/media/likers?media_id=${media_id}")

    echo "=== Likers for media ${media_id} ==="
    echo "$data" | jq -r '
        (.users // [])[:50] |
        .[] |
        "@\(.username // "unknown") (\(.full_name // ""))"
    '
}

cmd_followers() {
    local user_id="$1"
    local limit="$2"
    local data
    data=$(api_get "/v2/user/followers?user_id=${user_id}&count=${limit}")

    echo "=== Followers of user ${user_id} (first ${limit}) ==="
    echo "$data" | jq -r '
        (.users // []) |
        .[] |
        "@\(.username // "unknown") | \(.full_name // "") | Followers: \(.follower_count // "?")"
    '
}

cmd_following() {
    local user_id="$1"
    local limit="$2"
    local data
    data=$(api_get "/v2/user/following?user_id=${user_id}&count=${limit}")

    echo "=== Following of user ${user_id} (first ${limit}) ==="
    echo "$data" | jq -r '
        (.users // []) |
        .[] |
        "@\(.username // "unknown") | \(.full_name // "")"
    '
}

cmd_stories() {
    local user_id="$1"
    local data
    data=$(api_get "/v2/user/stories?user_id=${user_id}")

    echo "=== Stories for user ${user_id} ==="
    echo "$data" | jq -r '
        (.items // []) |
        if length == 0 then "No active stories"
        else
            .[] |
            "[\(.taken_at // 0 | todate)] type=\(.media_type // "?") pk=\(.pk // "?")"
        end
    '
}

cmd_highlights() {
    local user_id="$1"
    local data
    data=$(api_get "/v1/user/highlights?user_id=${user_id}")

    echo "=== Highlights for user ${user_id} ==="
    echo "$data" | jq -r '
        (.items // .tray // []) |
        if length == 0 then "No highlights"
        else
            .[] |
            "[\(.id // "?")] \(.title // "Untitled") — \(.media_count // "?") items"
        end
    '
}

# --- main ---

main() {
    check_deps

    [[ $# -eq 0 ]] && usage

    # parse --help before loading API key
    for arg in "$@"; do
        [[ "$arg" == "--help" || "$arg" == "-h" ]] && usage
    done

    API_KEY=$(load_api_key)

    local username="" profile_only=false sort_by="$DEFAULT_SORT"
    local limit="$DEFAULT_LIMIT" days=0 delay="$DEFAULT_DELAY"
    local cmd=""
    local cmd_arg=""

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --username|-u)   username="$2"; cmd="analyze"; shift ;;
            --profile-only)  profile_only=true ;;
            --sort|-s)       sort_by="$2"; shift ;;
            --limit|-l)      limit="$2"; shift ;;
            --days|-d)       days="$2"; shift ;;
            --delay)         delay="$2"; shift ;;
            --comments)      cmd="comments"; cmd_arg="$2"; shift ;;
            --likers)        cmd="likers"; cmd_arg="$2"; shift ;;
            --followers)     cmd="followers"; cmd_arg="$2"; shift ;;
            --following)     cmd="following"; cmd_arg="$2"; shift ;;
            --stories)       cmd="stories"; cmd_arg="$2"; shift ;;
            --highlights)    cmd="highlights"; cmd_arg="$2"; shift ;;
            --balance)       cmd="balance" ;;
            *) die "Unknown option: $1" ;;
        esac
        shift
    done

    case "$cmd" in
        balance)
            cmd_balance
            ;;
        comments)
            [[ -z "$cmd_arg" ]] && die "media_id required"
            cmd_comments "$cmd_arg"
            ;;
        likers)
            [[ -z "$cmd_arg" ]] && die "media_id required"
            cmd_likers "$cmd_arg"
            ;;
        followers)
            [[ -z "$cmd_arg" ]] && die "user_id required"
            cmd_followers "$cmd_arg" "$limit"
            ;;
        following)
            [[ -z "$cmd_arg" ]] && die "user_id required"
            cmd_following "$cmd_arg" "$limit"
            ;;
        stories)
            [[ -z "$cmd_arg" ]] && die "user_id required"
            cmd_stories "$cmd_arg"
            ;;
        highlights)
            [[ -z "$cmd_arg" ]] && die "user_id required"
            cmd_highlights "$cmd_arg"
            ;;
        analyze)
            [[ -z "$username" ]] && die "username required"
            local output
            output=$(cmd_profile "$username")
            local user_id
            user_id=$(echo "$output" | tail -1)
            echo "$output" | sed '$d'

            if [[ "$profile_only" == "false" && -n "$user_id" && "$user_id" != "null" ]]; then
                cmd_reels "$user_id" "$sort_by" "$limit" "$days" "$delay"
            fi
            ;;
        *)
            die "No command specified. Use --help for usage."
            ;;
    esac
}

main "$@"
