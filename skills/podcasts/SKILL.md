---
name: buzzsprout-podcasts
description: List, show, and update Buzzsprout podcasts. Use for show metadata, RSS URL, categories, default podcast id, or GET /api/podcasts.
---

# Podcasts

List, inspect, and update podcasts available to the authenticated user. Any member can list and show. Updates require **admin or owner**.

## When to use

- Discover the numeric podcast id (needed by almost every other endpoint).
- Read or change title, description, categories, language, timezone, artwork URL.

## Endpoints

These routes do **not** put a podcast id before `podcasts`.

- `GET /api/podcasts`
- `GET /api/podcasts/:id`
- `PATCH /api/podcasts/:id` (also `PUT`)

## Auth headers

```text
Authorization: Token token=YOUR_API_TOKEN
User-Agent: BuzzsproutCLI/0.1.1
Accept: application/json
Content-Type: application/json; charset=utf-8   # writes only
```

## Example requests

```bash
curl -sS "https://www.buzzsprout.com/api/podcasts" \
  -H "Authorization: Token token=YOUR_API_TOKEN" \
  -H "User-Agent: BuzzsproutCLI/0.1.1" \
  -H "Accept: application/json"

curl -sS -X PATCH "https://www.buzzsprout.com/api/podcasts/PODCAST_ID" \
  -H "Authorization: Token token=YOUR_API_TOKEN" \
  -H "User-Agent: BuzzsproutCLI/0.1.1" \
  -H "Content-Type: application/json; charset=utf-8" \
  -H "Accept: application/json" \
  -d '{"title":"Life Empowerment","category":"Arts :: Books"}'
```

Writable fields: `title`, `description`, `keywords`, `author`, `explicit`, `language`, `timezone`, `website_address`, `contact_email`, `category`, `category2`, `category3`, `artwork_url`. Write a category as `"Main :: Sub"`. Send `null` or `""` to clear `category2` or `category3`. `rss_url` and `website_url` are read-only. The API ignores any other field without an error (for example `artwork`), so the CLI warns about ignored fields and refuses an update with none it accepts. New artwork is processed after the update returns, so the response can still show the old `artwork_url`.

Changing `timezone` doesn't move past download dates; only later downloads use the new time zone.

## CLI

```bash
buzzsprout podcasts
buzzsprout podcasts show 10
buzzsprout podcasts update 10 --title "Life Empowerment"
buzzsprout podcasts update 10 --artwork-url https://example.com/cover.jpg
buzzsprout podcast use 10
```
