---
name: instagram-hikerapi
description: |
  Instagram analytics, search, download and competitor monitoring via HikerAPI.
  Use this skill when: analyzing Instagram accounts (followers, engagement, top reels),
  searching for reels/accounts/hashtags, downloading media (video/photo),
  monitoring competitors via watchlist, or any Instagram data task.
  Triggers: "instagram analytics", "analyze instagram", "instagram reels",
  "download reel", "instagram watchlist", "competitor monitoring",
  "hikerapi", "instagram search", "hashtag analytics", "instagram profile".
---

# Instagram HikerAPI Skill

Instagram analytics, search, download and competitor monitoring powered by [HikerAPI](https://hikerapi.com).

HikerAPI is a SaaS platform that provides safe access to Instagram data through its own account pool — no risk of banning your personal account.

## Setup

1. Get an API key at [hikerapi.com](https://hikerapi.com)
2. Set the key via environment variable or config file:

```bash
# Option A: environment variable
export HIKERAPI_KEY="your-api-key"

# Option B: config file
mkdir -p ~/.config/hikerapi
echo "your-api-key" > ~/.config/hikerapi/api-key
```

## Scripts

### analyze.sh — Account Analytics

Fetch profile info and top reels for any Instagram account.

```bash
# Full profile + top 10 reels by views
bash scripts/analyze.sh --username natgeo

# Only profile info
bash scripts/analyze.sh --username natgeo --profile-only

# Top reels sorted by engagement
bash scripts/analyze.sh --username natgeo --sort engagement --limit 20

# Reels from last 7 days
bash scripts/analyze.sh --username natgeo --days 7

# Get comments for a specific media
bash scripts/analyze.sh --comments MEDIA_ID

# Get likers for a specific media
bash scripts/analyze.sh --likers MEDIA_ID

# Get followers of an account
bash scripts/analyze.sh --followers USER_ID --limit 50

# Get following of an account
bash scripts/analyze.sh --following USER_ID --limit 50

# Get stories
bash scripts/analyze.sh --stories USER_ID

# Get highlights
bash scripts/analyze.sh --highlights USER_ID

# Check API balance
bash scripts/analyze.sh --balance
```

### download.sh — Media Download

Download videos and photos from Instagram.

```bash
# Download video by media_pk
bash scripts/download.sh --video MEDIA_PK

# Download photo by media_pk
bash scripts/download.sh --photo MEDIA_PK

# Download by Instagram URL (auto-detects type)
bash scripts/download.sh --url "https://www.instagram.com/reel/ABC123/"

# Specify output directory
bash scripts/download.sh --video MEDIA_PK --output ~/Downloads/ig/
```

### watchlist.sh — Competitor Monitoring

Track competitors and discover trending reels.

```bash
# Add account to watchlist
bash scripts/watchlist.sh add natgeo

# Remove account
bash scripts/watchlist.sh remove natgeo

# List all watched accounts
bash scripts/watchlist.sh list

# Scan all accounts: new reels in last 3 days
bash scripts/watchlist.sh scan --days 3

# Scan with minimum views filter
bash scripts/watchlist.sh scan --days 7 --min-views 100000

# Scan specific account only
bash scripts/watchlist.sh scan --username natgeo --days 7

# Export scan results to CSV
bash scripts/watchlist.sh scan --days 7 --csv > report.csv
```

## API Endpoints Reference

See [references/api-endpoints.md](references/api-endpoints.md) for the full endpoint documentation with request/response examples.

## Key Endpoints

| Endpoint | Description |
|----------|-------------|
| `/v2/user/by/username` | Profile by username |
| `/v2/user/clips` | User's reels (paginated) |
| `/v1/user/medias/chunk` | All user posts |
| `/v2/media/comments` | Comments on a post |
| `/v2/media/likers` | Likers of a post |
| `/v2/fbsearch/topsearch` | Global search |
| `/v2/fbsearch/reels` | Search reels |
| `/v2/hashtag/medias/top` | Top posts by hashtag |
| `/v1/media/download/video` | Download video |
| `/sys/balance` | API balance |

## Dependencies

- `curl` — HTTP requests
- `jq` — JSON parsing
- `python3` — date calculations (optional, fallback to `date`)

## Rate Limits

Depends on your HikerAPI plan. Standard plan: 8 requests/second.
Scripts include built-in rate limiting (configurable via `--delay` flag).
