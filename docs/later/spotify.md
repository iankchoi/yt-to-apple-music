# Later: Spotify support in Lucy

Status: saved for later. Not part of the first version.

## The idea

Let people choose where a song goes: Apple Music or Spotify.

## What Spotify allows (checked December 2026)

- Apps can't upload audio to Spotify or add local files to a playlist. The Web API accepts only Spotify's own tracks and episodes.
- The Spotify desktop app can play files from a folder on the Mac.

So Lucy can save the finished mp3 where Spotify will find it, but can't add it to a playlist.

## How it would work

One-time setup, done by the user in Spotify:

1. Open Settings, scroll to Library, and turn on Show Local Files.
2. Click Add a source and choose Lucy's Spotify folder.

For each song, the link, details and cover steps stay the same. Lucy then saves the mp3 to that folder, and it should appear under Local Files.

To play it on a phone, the user adds it to a playlist on the Mac, then downloads that playlist on the phone. Both devices need the same account and the same Wi-Fi.

## Design

- A small Apple Music / Spotify switch beside the main button. Lucy remembers the last choice.
- The button says "Save for Spotify", not "Add to Spotify", because Lucy can't finish the job itself.
- Show the setup steps the first time someone picks Spotify.

## Check before building

- Do new files appear without restarting Spotify?
- Do the cover, song, artist and album show correctly?
- How reliable is phone syncing? Spotify users report problems, and some say it needs Premium.

## Sources

- https://support.spotify.com/me-en/article/local-files/
- https://developer.spotify.com/documentation/web-api/concepts/playlists
- https://community.spotify.com/t5/iOS-iPhone-iPad/Local-Files-Syncing/m-p/5228631/highlight/true
