---
name: buzzsprout-soundbites
description: Create, inspect, or delete a Buzzsprout soundbite (short video clip) from processed episode audio.
---

# Soundbites

Create a short video clip from processed episode audio. Artwork is `episode` or `podcast`, with no custom image. The API does not return a rendered video file. When `creating_video` turns `false`, rendering has stopped, but it may have failed: the API doesn't report the result. Ask the user to check the soundbite in Buzzsprout.

## When to use

- Kick off a square/portrait/landscape clip from a time range.
- Poll GET until `creating_video` is false, then have the user check the clip in Buzzsprout.

`POST` returns `202 Accepted`. GET before a soundbite exists returns `404`. Audio not processed → `422` / `unprocessable`.

## Endpoints

- `POST /api/:podcast_id/episodes/:episode_id/soundbite`
- `GET /api/:podcast_id/episodes/:episode_id/soundbite`
- `DELETE /api/:podcast_id/episodes/:episode_id/soundbite` → `204`

`start_time` and `duration` are numbers of seconds (decimals allowed). Don't send `HH:MM:SS`: the API reports `"00:01:00"` as 0, and the clip renders inconsistently. `aspect_ratio` must be `square`, `portrait`, or `landscape`. Other values are accepted (202) and then fail. Defaults: `start_time` 0, `duration` 30, `aspect_ratio` `square`, podcast artwork (anything other than `"episode"`). Optional styling: `background_color`, `text_color`, `wave_color`, `text_line_1`, `text_line_2`.

## Auth headers

```text
Authorization: Token token=YOUR_API_TOKEN
User-Agent: BuzzsproutCLI/0.1.1
Accept: application/json
Content-Type: application/json; charset=utf-8
```

## Example requests

```bash
curl -sS -X POST "https://www.buzzsprout.com/api/PODCAST_ID/episodes/EPISODE_ID/soundbite" \
  -H "Authorization: Token token=YOUR_API_TOKEN" \
  -H "User-Agent: BuzzsproutCLI/0.1.1" \
  -H "Content-Type: application/json; charset=utf-8" \
  -H "Accept: application/json" \
  -d '{"start_time":10,"duration":15,"aspect_ratio":"square","artwork":"episode"}'
```

## CLI

```bash
buzzsprout soundbites create 10 788881 --start-time 10 --duration 15 --aspect-ratio square --artwork episode
buzzsprout soundbites show 10 788881
buzzsprout soundbites delete 10 788881
```
