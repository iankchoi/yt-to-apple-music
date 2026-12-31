# Lucy

Paste a YouTube link, pick a cover, and add the song to Apple Music.

![Lucy with a link, song details and a cover filled in](docs/images/lucy.png)

**[Download Lucy](https://github.com/iankchoi/yt-to-apple-music/releases/latest)**

You need a Mac with an Apple chip (M1 or later) and macOS 14 or later. To check, click the Apple menu, then **About This Mac**.

You don't need an account, and there's nothing else to install.

## Install Lucy

1. Click **Download Lucy** above, then click the file ending in **.dmg**.
2. Open the file from your Downloads folder.
3. Drag **Lucy** onto the **Applications** folder.

## Open it the first time

**Your Mac will block Lucy the first time. This is expected.** Apple charges developers a yearly fee to have their apps checked, and Lucy is a free project that hasn't paid for that. You only need to do this once for each version of Lucy you download.

1. Open **Lucy** from your Applications folder. A message says **“Lucy” Not Opened**. Click **Done**, not the blue **Move to Trash** button.

   <img src="docs/images/blocked.png" width="260" alt="The message “Lucy” Not Opened, with the Done button marked">

2. Click the Apple menu, then **System Settings**.
3. Click **Privacy & Security** in the sidebar, then scroll down to **Security**.
4. Next to **“Lucy” was blocked to protect your Mac**, click **Open Anyway**.

   <img src="docs/images/open-anyway.png" width="480" alt="The Security section, with the Open Anyway button marked">

5. Click **Open Anyway** again, then use Touch ID or enter your Mac password.

From now on, this version of Lucy opens normally.

Only do this for a copy of Lucy you downloaded from this page. Apple hasn't checked the app, so you're choosing to trust it. All of its code is here if you'd like to look first.

## Add a song

1. Copy a YouTube link and paste it into Lucy.
2. A cover search opens by itself. Move your pointer over a picture you like and click **Use as cover**. To use your own picture, click **Cancel**, then **Choose File**.
3. Check the song and artist, then type an album.
4. Click **Add to Apple Music**.

The first time, your Mac asks if Lucy can control Music. Click **Allow**. Lucy needs this to add songs to your library.

Lucy also keeps each finished song in your **Music** folder, inside **Lucy**.

## If something isn't working

**I don't see Open Anyway.** Try opening Lucy again, then go straight back to **Privacy & Security**. The button only appears for a while after Lucy is blocked. On a work or school Mac, it may be turned off.

**I clicked Move to Trash.** Download Lucy again and start over.

**I clicked Don't Allow for Music.** Go to **System Settings > Privacy & Security > Automation** and turn on **Music** under Lucy.

**Google asks if I'm a robot.** This happens sometimes. Answer the question, or click **Switch to Bing**.

**A song won't download.** Check that the video plays in your browser. Private and age-restricted videos won't work. If it plays, try again later, because YouTube changes sometimes break downloads for a short time.

## Remove Lucy

Drag Lucy from Applications to the Trash. Keep the **Lucy** folder inside your **Music** folder, because Apple Music may be playing songs from it.

Lucy also leaves a small downloader behind. To remove it, open Finder, click **Go > Go to Folder** at the top of the screen, paste `~/Library/Application Support/Lucy`, press Return, and drag that folder to the Trash.

## Please use it responsibly

Only download audio you have the right to use. Downloading may be against YouTube's terms.

## For developers

Lucy is written in Swift and builds with Apple's Command Line Tools. Xcode isn't needed.

```bash
scripts/test.sh        # run the tests
scripts/build-app.sh   # make build/Lucy.app
scripts/build-dmg.sh   # make the disk image
```

Lucy includes [yt-dlp](https://github.com/yt-dlp/yt-dlp), [Deno](https://github.com/denoland/deno), [FFmpeg](https://ffmpeg.org) and [LAME](https://lame.sourceforge.io). Their licences are in [packaging](packaging/NOTICES.txt).
