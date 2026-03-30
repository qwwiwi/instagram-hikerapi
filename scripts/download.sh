#!/usr/bin/env bash
set -euo pipefail

# instagram-hikerapi: Download media via HikerAPI
# Usage: download.sh --video <media_pk> | --photo <media_pk> | --url <instagram_url>

readonly BASE_URL="https://api.instagrapi.com"
readonly SCRIPT_NAME="$(basename "$0")"
readonly DEFAULT_OUTPUT="."

# --- helpers ---

usage() {
    cat <<EOF
Usage: $SCRIPT_NAME <command> [options]

Commands:
  --video <media_pk>     Download video by media_pk
  --photo <media_pk>     Download photo by media_pk
  --url <url>            Download by Instagram URL (auto-detects type)
  --info <shortcode>     Get media info by shortcode (no download)

Options:
  --output <dir>         Output directory (default: current dir)
  --help                 Show this help

Environment:
  HIKERAPI_KEY           API key (or ~/.config/hikerapi/api-key)

Examples:
  $SCRIPT_NAME --video 3012345678901234567
  $SCRIPT_NAME --photo 3012345678901234567
  $SCRIPT_NAME --url "https://www.instagram.com/reel/ABC123/"
  $SCRIPT_NAME --url "https://www.instagram.com/p/XYZ789/" --output ~/Downloads/
  $SCRIPT_NAME --info ABC123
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

download_file() {
    local url="$1"
    local output_dir="$2"
    local filename="$3"

    mkdir -p "$output_dir"
    local output_path="${output_dir}/${filename}"

    echo "Downloading: $filename"
    echo "URL: $url"

    curl -s -L -o "$output_path" "$url" || die "Download failed"

    local size
    size=$(wc -c < "$output_path" | tr -d ' ')
    if [[ "$size" -eq 0 ]]; then
        rm -f "$output_path"
        die "Downloaded file is empty"
    fi

    echo "Saved: $output_path ($(numfmt --to=iec "$size" 2>/dev/null || echo "${size} bytes"))"
}

# --- commands ---

cmd_download_video() {
    local media_pk="$1"
    local output_dir="$2"

    echo "=== Downloading video (pk: ${media_pk}) ==="
    local data
    data=$(api_get "/v1/media/download/video?media_pk=${media_pk}")

    local video_url
    video_url=$(echo "$data" | jq -r '.url // .video_url // empty')

    if [[ -z "$video_url" || "$video_url" == "null" ]]; then
        # response might be direct URL string
        video_url=$(echo "$data" | jq -r '. // empty' 2>/dev/null || echo "$data")
    fi

    if [[ -z "$video_url" || "$video_url" == "null" ]]; then
        die "Could not extract video URL from response"
    fi

    download_file "$video_url" "$output_dir" "video_${media_pk}.mp4"
}

cmd_download_photo() {
    local media_pk="$1"
    local output_dir="$2"

    echo "=== Downloading photo (pk: ${media_pk}) ==="
    local data
    data=$(api_get "/v1/media/download/photo?media_pk=${media_pk}")

    local photo_url
    photo_url=$(echo "$data" | jq -r '.url // .thumbnail_url // empty')

    if [[ -z "$photo_url" || "$photo_url" == "null" ]]; then
        photo_url=$(echo "$data" | jq -r '. // empty' 2>/dev/null || echo "$data")
    fi

    if [[ -z "$photo_url" || "$photo_url" == "null" ]]; then
        die "Could not extract photo URL from response"
    fi

    download_file "$photo_url" "$output_dir" "photo_${media_pk}.jpg"
}

cmd_download_url() {
    local ig_url="$1"
    local output_dir="$2"

    echo "=== Resolving URL: ${ig_url} ==="

    # get media info by URL
    local data
    data=$(api_get "/v2/media/info/by/url" --data-urlencode "url=$ig_url")

    local media_pk media_type code
    media_pk=$(echo "$data" | jq -r '.pk // empty')
    media_type=$(echo "$data" | jq -r '.media_type // 0')
    code=$(echo "$data" | jq -r '.code // "unknown"')

    if [[ -z "$media_pk" || "$media_pk" == "null" ]]; then
        die "Could not resolve media from URL"
    fi

    echo "Resolved: code=$code pk=$media_pk type=$media_type"

    # media_type: 1=photo, 2=video, 8=album
    case "$media_type" in
        2)
            cmd_download_video "$media_pk" "$output_dir"
            ;;
        1)
            cmd_download_photo "$media_pk" "$output_dir"
            ;;
        8)
            echo "Album detected. Downloading first item..."
            # try video first, fallback to photo
            local video_url
            video_url=$(echo "$data" | jq -r '.video_url // empty')
            if [[ -n "$video_url" && "$video_url" != "null" ]]; then
                download_file "$video_url" "$output_dir" "album_${code}_video.mp4"
            else
                cmd_download_photo "$media_pk" "$output_dir"
            fi
            ;;
        *)
            echo "Unknown media type ($media_type), trying video download..."
            cmd_download_video "$media_pk" "$output_dir"
            ;;
    esac
}

cmd_info() {
    local shortcode="$1"

    echo "=== Media info: ${shortcode} ==="
    local data
    data=$(api_get "/v2/media/info/by/code?code=${shortcode}")

    echo "$data" | jq '{
        pk: .pk,
        code: .code,
        media_type: .media_type,
        taken_at: (.taken_at | todate),
        caption: (.caption.text // "N/A" | .[:200]),
        like_count: .like_count,
        comment_count: .comment_count,
        play_count: .play_count,
        view_count: .view_count,
        user: .user.username,
        video_url: (.video_url // "N/A"),
        thumbnail_url: (.thumbnail_url // .image_versions2.candidates[0].url // "N/A")
    }'
}

# --- main ---

main() {
    check_deps

    [[ $# -eq 0 ]] && usage

    for arg in "$@"; do
        [[ "$arg" == "--help" || "$arg" == "-h" ]] && usage
    done

    API_KEY=$(load_api_key)

    local cmd="" cmd_arg="" output_dir="$DEFAULT_OUTPUT"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --video|-v)   cmd="video"; cmd_arg="$2"; shift ;;
            --photo|-p)   cmd="photo"; cmd_arg="$2"; shift ;;
            --url|-u)     cmd="url"; cmd_arg="$2"; shift ;;
            --info|-i)    cmd="info"; cmd_arg="$2"; shift ;;
            --output|-o)  output_dir="$2"; shift ;;
            *) die "Unknown option: $1" ;;
        esac
        shift
    done

    case "$cmd" in
        video)
            [[ -z "$cmd_arg" ]] && die "media_pk required"
            cmd_download_video "$cmd_arg" "$output_dir"
            ;;
        photo)
            [[ -z "$cmd_arg" ]] && die "media_pk required"
            cmd_download_photo "$cmd_arg" "$output_dir"
            ;;
        url)
            [[ -z "$cmd_arg" ]] && die "URL required"
            cmd_download_url "$cmd_arg" "$output_dir"
            ;;
        info)
            [[ -z "$cmd_arg" ]] && die "shortcode required"
            cmd_info "$cmd_arg"
            ;;
        *)
            die "No command specified. Use --help for usage."
            ;;
    esac
}

main "$@"
