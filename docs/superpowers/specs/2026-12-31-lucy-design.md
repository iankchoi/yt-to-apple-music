# Lucy: design

Status: approved by Ian on 2026-12-31.

Items marked **(Claude's call)** were proposed by Claude and approved with the design.

## What it is and why

Lucy is a Mac app that turns a YouTube link into a properly labelled song in Apple Music. It is mainly for unreleased songs, live versions and covers that aren't on streaming services.

It replaces the current local web page. The job stays the same: download the audio, convert it to mp3, add the song details and cover, and add it to Apple Music. Two things get better:

- Filling in the details takes less work.
- Someone non-technical, like Ian's sister, can install it without Terminal or Python.

## Goals

- One window that feels like an Apple app.
- Paste a link and get the song and artist filled in.
- Find a cover, including fanmade ones, without leaving the app.
- Download, drag to Applications, open. Nothing else to install.

## Not in the first version

- Spotify (saved in `docs/later/spotify.md`)
- Playlists or several songs at once
- Accounts or sign-in
- Paid Apple verification
- Automatic updates of Lucy itself (its downloader does update)

## It has failed if

- Someone has to open Terminal.
- It fills in something wrong without making it easy to see and fix.
- An error wipes what the user typed.
- It says a song was added when it wasn't.

## The window

Layout A from the mockup: large cover on the left, details on the right, with the background softly tinted by the cover. Standard Mac controls and icons, light and dark mode, and full keyboard use. The icon is the record sliding out of its sleeve on coral red.

    +-----------------------------------------------+
    |                                               |
    |  +-------------+   ( Paste a YouTube link  )  |
    |  |             |                              |
    |  |    cover    |   Song    ...                |
    |  |             |   Artist  ...                |
    |  +-------------+   Album   ...                |
    |  [Find Cover] [Choose File]                   |
    |                    [ Add to Apple Music ]     |
    +-----------------------------------------------+

## How each part works

**Link.** Accepts the same YouTube addresses as today. Lucy reads the video title and fills in song and artist. For a link inside a playlist, only that video is used.

**Song.** Comes from the video title. Clutter such as "Unreleased", "NEW LEAK" and "HQ" is removed; "Live", "Cover", "Remix" and "feat." are kept. Always editable. There are no song suggestions while typing.

**Artist.** Comes from the video title, with spelling checked against Apple's public artist list. Typing shows suggestions from that list. If Lucy isn't sure, it says "Check the song and artist" beside the fields.

**Album.** Typed by the user, as now.

**Cover.** Cover search opens by itself once a link has been read, and can be closed. It shows a live Google image search for the artist and song. Hovering over an image shows "Use as cover"; dragging also works. Lucy tries for the largest version and falls back to the preview. Bing and DuckDuckGo are available as backups. A picture file can be chosen or dropped in. Images that aren't square get a simple crop step.

**Add to Apple Music.** Available once the link, song, artist, album and cover are filled in, as now. It shows progress and can't be clicked twice. When finished it shows "Added to Apple Music" and "Add Another", which clears the form.

**Files.** Finished mp3s are kept in `Music/Lucy`, named "Artist - Song". A repeated name gets a number, so nothing is overwritten. They must be kept because Music may play from that file, depending on the user's settings. **(Claude's call)**

## When something goes wrong

Everything typed and chosen stays in place, and the message says what to do next.

| Problem | What Lucy does |
|---|---|
| Not a YouTube link | Says so under the link field |
| Private, removed or age-restricted video | Says the video can't be downloaded |
| No internet | Says to check the connection |
| Download fails for another reason | Updates the downloader, tries once more, then shows the error |
| Lucy isn't allowed to control Music | Explains the setting, with a button to open it |
| Song downloaded but Music refused it | Says where the mp3 is and offers to try only that step again |
| Cover can't be fetched | Says to choose another |

## Approaches considered

| Approach | Trade-off | Result |
|---|---|---|
| Native Mac app in SwiftUI | Interface written from scratch, but feels right and supports the cover search panel | **Picked by Ian** |
| Python in an app window | Reuses more code, but cover search needs a separate window and it feels less like a Mac app | Not picked |
| Electron | Bundles a whole browser for one form | Ruled out |

The original plan kept the Python code behind the scenes. That changed when sharing became a goal: the roughly 130 lines are rebuilt in Swift so nobody needs Python.

## Technical notes

- Included inside the app: `yt-dlp` (download), `deno` (`yt-dlp` needs it for full YouTube support) and `ffmpeg` (convert to mp3, write details and cover).
- `yt-dlp` runs from a copy in Lucy's Application Support folder so it can update from its official releases. It checks at most once a day. **(Claude's call)**
- Songs are added to Music through AppleScript, as now.
- User text is passed to tools as separate arguments, never built into shell commands.
- Needs macOS 14 or later. **(Claude's call)**
- First version is for Apple silicon Macs only. Supporting Intel too makes the download much larger. Ian's sister has an M-chip Mac.
- Licence notices for the included tools ship with the app.
- No tracking. Lucy contacts YouTube, the chosen image search and image sites, Apple's artist search and GitHub.
- Title reading, file naming and error handling get automated tests. The whole flow is checked with real links and Apple Music.

## Sharing

- Published on the existing GitHub repo as a disk image: open it and drag Lucy to Applications.
- Free option: not verified by Apple, so each person approves it once in System Settings. Paid verification can be added later without rebuilding the app.
- The README leads with download steps and pictures. Draft: `docs/readme-draft.md`. It replaces the current README when the first download is live.
- Before the first release, install the downloaded file on a Mac as a new user would, and match the README to the exact words macOS shows.
- Nothing is published until Ian says so. A public page means publicly sharing a YouTube downloader, which carries legal and YouTube terms risks.

## The old version

The Python files and `start.command` are removed once Lucy does everything they do. They stay in git history. Existing songs in `downloads/` are not touched. **(Claude's call)**

## Known risks

- Google could change its page and break "Use as cover". Backup searches and picture files still work.
- YouTube changes can break downloads until `yt-dlp` catches up.
- Dragging a cover from the search panel was built into the test app but has not been verified.
