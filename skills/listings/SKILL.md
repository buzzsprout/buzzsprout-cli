---
name: buzzsprout-listings
description: Inspect Buzzsprout directory listing status and submit remaining one-click directories. Submit requires admin or owner.
---

# Listings

Directory listings for a podcast. The API has **no directory search** — `GET` every listing, then match client-side. Inspect `status`, or submit remaining one-click directories in one request.

## When to use

- See Apple / Spotify / etc. listing state (`listed`, `submitted`, `unlisted`, `failed`).
- Print one directory’s `url` or `status`.
- Submit all remaining one-click directories (admin/owner only).

Pandora is omitted. Unlisted directories that have never been submitted have `id: null`.

Statuses:

- `listed`: Buzzsprout has the show's link in that directory (`url`).
- `submitted`: the feed was sent, or is being sent, and Buzzsprout is waiting for a link.
- `failed`: still no link 7 days after submission. Buzzsprout doesn't record why. The directory may have rejected the show, or it may still list it later. Don't resubmit; suggest contacting Buzzsprout support.
- `unlisted`: never submitted.

Overcast, Castro, Castbox, and Goodpods follow Apple Podcasts, and TrueFans follows Podcast Index: their rows change when that directory's does. YouTube can't be submitted through the API; the podcaster sets it up on the Directories page in Buzzsprout.

`submit_all` submits **every** remaining one-click directory. It can't pick directories, so `buzzsprout listings submit-all` rejects extra arguments such as `Spotify`. It includes Amazon Music and iHeartRadio, and submitting to them means accepting their terms. Confirm with the user that they want all of them and agree to those terms before running it; to submit just one, send them to the Directories page.

## Endpoints

- `GET /api/:podcast_id/listings`
- `POST /api/:podcast_id/listings/submit_all` → `202 Accepted`

Submit requires a verified email and a podcast with a published episode, artwork, description, author, and category — otherwise `422` / `code: "ineligible"`. Editors → `403` / `forbidden`.

## Auth headers

```text
Authorization: Token token=YOUR_API_TOKEN
User-Agent: BuzzsproutCLI/0.1.1
Accept: application/json
```

## Example requests

```bash
curl -sS -X POST "https://www.buzzsprout.com/api/PODCAST_ID/listings/submit_all" \
  -H "Authorization: Token token=YOUR_API_TOKEN" \
  -H "User-Agent: BuzzsproutCLI/0.1.1" \
  -H "Accept: application/json"
```

## CLI

```bash
buzzsprout listings
buzzsprout listings Apple url
buzzsprout listings apple status
buzzsprout listings Spotify
buzzsprout listings submit-all
```

Directory match is case-insensitive against `directory` and `name`. Exact `directory` wins, then exact `name`, then a unique prefix/substring. Zero matches or several matches are errors (no guessing). `url` / `status` as the last argument print that field only.
