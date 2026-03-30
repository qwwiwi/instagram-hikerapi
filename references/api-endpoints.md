---
name: HikerAPI Endpoints Reference
description: Complete endpoint documentation for HikerAPI Instagram API
---

# HikerAPI — Endpoint Reference

Base URL: `https://api.hikerapi.com` (with Cloudflare)
Alt URL: `https://api.instagrapi.com` (no Cloudflare, better for scripts)

Auth: `x-access-key: API_KEY` header or `?access_key=API_KEY` query param

## User Endpoints

### GET /v2/user/by/username

Get user profile by username.

**Params:** `username` (required)

```
GET /v2/user/by/username?username=natgeo
```

**Response:**
```json
{
  "pk": 787132,
  "pk_id": "787132",
  "username": "natgeo",
  "full_name": "National Geographic",
  "biography": "Experience the world...",
  "follower_count": 283000000,
  "following_count": 150,
  "media_count": 28500,
  "is_verified": true,
  "is_private": false,
  "category": "Media/News Company",
  "external_url": "https://natgeo.com",
  "profile_pic_url": "https://..."
}
```

### GET /v2/user/by/id

Get user profile by numeric ID.

**Params:** `id` (required)

```
GET /v2/user/by/id?id=787132
```

Response: same as `/v2/user/by/username`

### GET /v2/user/clips

Get user's reels (clips). Returns ~12 per page.

**Params:** `user_id` (required), `page_id` (optional, for pagination)

```
GET /v2/user/clips?user_id=787132
GET /v2/user/clips?user_id=787132&page_id=NEXT_PAGE_TOKEN
```

**Response:**
```json
{
  "items": [
    {
      "media": {
        "pk": 3012345678901234567,
        "code": "ABC123xyz",
        "media_type": 2,
        "taken_at": 1711800000,
        "caption": {
          "text": "Amazing wildlife footage..."
        },
        "play_count": 5200000,
        "view_count": 5200000,
        "like_count": 320000,
        "comment_count": 4500,
        "user": {
          "username": "natgeo",
          "pk": 787132
        },
        "video_url": "https://...",
        "image_versions2": {
          "candidates": [{"url": "https://...", "width": 1080, "height": 1920}]
        }
      }
    }
  ],
  "paging_info": {
    "max_id": "NEXT_PAGE_TOKEN",
    "more_available": true
  }
}
```

### GET /gql/user/clips

Alternative reels endpoint via GraphQL. Similar response structure.

**Params:** `user_id` (required), `page_id` (optional)

### GET /v1/user/medias/chunk

Get all user media (posts, reels, carousels). Paginated.

**Params:** `user_id` (required), `page_id` (optional)

```
GET /v1/user/medias/chunk?user_id=787132
```

### GET /v2/user/stories

Get active stories.

**Params:** `user_id` (required)

```
GET /v2/user/stories?user_id=787132
```

**Response:**
```json
{
  "items": [
    {
      "pk": 3234567890123456789,
      "media_type": 2,
      "taken_at": 1711850000,
      "video_url": "https://...",
      "image_versions2": {"candidates": [{"url": "https://..."}]}
    }
  ]
}
```

### GET /v2/user/followers

Get user's followers. Paginated.

**Params:** `user_id` (required), `count` (optional, default 50), `page_id` (optional)

```
GET /v2/user/followers?user_id=787132&count=50
```

**Response:**
```json
{
  "users": [
    {
      "pk": 12345,
      "username": "follower1",
      "full_name": "Follower Name",
      "follower_count": 500,
      "is_verified": false
    }
  ],
  "next_max_id": "NEXT_PAGE_TOKEN"
}
```

### GET /v2/user/following

Get user's following. Same structure as followers.

**Params:** `user_id` (required), `count` (optional), `page_id` (optional)

### GET /v1/user/highlights

Get highlight reels.

**Params:** `user_id` (required)

```
GET /v1/user/highlights?user_id=787132
```

**Response:**
```json
{
  "tray": [
    {
      "id": "highlight:12345",
      "title": "Travel 2024",
      "media_count": 15,
      "cover_media": {"cropped_image_version": {"url": "https://..."}}
    }
  ]
}
```

## Media Endpoints

### GET /v2/media/info/by/code

Get media info by shortcode (the part after instagram.com/p/ or /reel/).

**Params:** `code` (required)

```
GET /v2/media/info/by/code?code=ABC123xyz
```

**Response:**
```json
{
  "pk": 3012345678901234567,
  "code": "ABC123xyz",
  "media_type": 2,
  "taken_at": 1711800000,
  "caption": {"text": "Amazing footage..."},
  "play_count": 5200000,
  "like_count": 320000,
  "comment_count": 4500,
  "user": {"username": "natgeo", "pk": 787132},
  "video_url": "https://...",
  "image_versions2": {"candidates": [{"url": "https://..."}]}
}
```

### GET /v2/media/info/by/url

Get media info by full Instagram URL.

**Params:** `url` (required, URL-encoded)

```
GET /v2/media/info/by/url?url=https://www.instagram.com/reel/ABC123xyz/
```

Response: same as `/v2/media/info/by/code`

### GET /v2/media/comments

Get comments on a media. Returns ~15 per page.

**Params:** `media_id` (required), `page_id` (optional)

```
GET /v2/media/comments?media_id=3012345678901234567
```

**Response:**
```json
{
  "comments": [
    {
      "pk": 17890123456789,
      "text": "This is amazing!",
      "created_at": 1711801000,
      "user": {
        "pk": 54321,
        "username": "commenter1",
        "full_name": "Commenter Name"
      },
      "comment_like_count": 42
    }
  ],
  "next_min_id": "NEXT_PAGE_TOKEN"
}
```

### GET /v2/media/likers

Get users who liked a media.

**Params:** `media_id` (required)

```
GET /v2/media/likers?media_id=3012345678901234567
```

**Response:**
```json
{
  "users": [
    {
      "pk": 12345,
      "username": "liker1",
      "full_name": "Liker Name",
      "is_verified": false
    }
  ]
}
```

## Download Endpoints

### GET /v1/media/download/video

Download video by media_pk.

**Params:** `media_pk` (required)

```
GET /v1/media/download/video?media_pk=3012345678901234567
```

**Response:** JSON with download URL or direct redirect.

### GET /v1/media/download/photo

Download photo by media_pk.

**Params:** `media_pk` (required)

```
GET /v1/media/download/photo?media_pk=3012345678901234567
```

## Search Endpoints

### GET /v2/fbsearch/topsearch

Global search across users, hashtags, places.

**Params:** `query` (required)

```
GET /v2/fbsearch/topsearch?query=nature photography
```

**Response:**
```json
{
  "users": [
    {
      "user": {
        "pk": 787132,
        "username": "natgeo",
        "full_name": "National Geographic",
        "follower_count": 283000000,
        "is_verified": true
      }
    }
  ],
  "places": [...],
  "hashtags": [...]
}
```

### GET /v2/fbsearch/reels

Search reels by keyword.

**Params:** `query` (required)

```
GET /v2/fbsearch/reels?query=cooking tips
```

### GET /v2/fbsearch/accounts

Search accounts.

**Params:** `query` (required)

```
GET /v2/fbsearch/accounts?query=photography
```

### GET /v2/fbsearch/places

Search places/locations.

**Params:** `query` (required)

```
GET /v2/fbsearch/places?query=Paris
```

## Hashtag Endpoints

### GET /v2/hashtag/by/name

Get hashtag info.

**Params:** `name` (required)

```
GET /v2/hashtag/by/name?name=nature
```

**Response:**
```json
{
  "id": 17843752660049858,
  "name": "nature",
  "media_count": 750000000,
  "profile_pic_url": "https://..."
}
```

### GET /v2/hashtag/medias/top

Top posts by hashtag.

**Params:** `name` (required), `page_id` (optional)

```
GET /v2/hashtag/medias/top?name=nature
```

**Response:** Array of media objects sorted by popularity. Supports pagination via `page_id`.

### GET /v2/hashtag/medias/recent

Recent posts by hashtag.

**Params:** `name` (required), `page_id` (optional)

```
GET /v2/hashtag/medias/recent?name=nature
```

**Response:** Array of media objects sorted by recency. Includes `next_max_id` for pagination.

## System Endpoints

### GET /sys/balance

Check API balance and plan info.

```
GET /sys/balance
```

**Response:**
```json
{
  "balance": 9500,
  "plan": "Standard"
}
```

## Pagination

Most list endpoints use `page_id` for cursor-based pagination:

1. First request: no `page_id`
2. Response includes `paging_info.max_id` or `next_max_id` or `page_info.end_cursor`
3. Pass that value as `page_id` in next request
4. When `more_available` is `false` or no more `page_id`, stop

## Rate Limits

| Plan | Requests/sec |
|------|-------------|
| Free | 1 |
| Standard | 8 |
| Pro | 15 |
| Enterprise | Custom |

## Media Types

| Type | Value |
|------|-------|
| Photo | 1 |
| Video/Reel | 2 |
| Album/Carousel | 8 |

## Notes

- All timestamps are Unix epoch seconds
- `pk` (primary key) is a numeric ID used internally by Instagram
- `code` (shortcode) maps to `instagram.com/reel/{code}/` or `instagram.com/p/{code}/`
- `play_count` and `view_count` are often the same for reels
- Engagement Rate = (likes + comments) / views * 100
