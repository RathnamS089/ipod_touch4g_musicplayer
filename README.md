# Music

A modern music player for the **iPod touch 4th gen** on **iOS 6.1.6** (jailbroken), built with Theos from Linux.

It plays the iPod's own music library, the one iMazing syncs, so you keep stock firmware and normal syncing. It has its own audio engine with true gapless playback, a 10-band EQ, lock screen controls and resume. The interface is a clean, white, Apple Music-style library with a full-screen Now Playing, and turning the iPod sideways opens a real 3D **Cover Flow**.

![Library](mockups/1-library.png) ![Now Playing](mockups/3-now-playing.png)

![Cover Flow](mockups/5-cover-flow.png)

```
AVAssetReader (decoder thread) ──► lock-free ring buffer (32-bit float PCM, ~4 s)
                                     │
                                     ▼
                     AUGraph: render callback ─► NBandEQ (10 bands) ─► RemoteIO ─► DAC
```

## Tech stack

- **Language:** Objective-C with ARC, plus C for the real-time audio path.
- **Build:** Theos on Linux, the L1ghtmann clang/ld64 iOS toolchain, Theos' iOS 10.3 SDK targeting iOS 6.0, armv7 only. Fakesigned with `ldid` (SHA-1), packaged as a `.deb`.
- **Library:** MediaPlayer's `MPMediaQuery`, the same database iMazing and iTunes sync into.
- **Audio:** AVFoundation's `AVAssetReader` decodes to 32-bit float PCM, a lock-free ring buffer feeds an AudioToolbox `AUGraph` (Apple's `NBandEQ` → `RemoteIO`). That's what makes it gapless.
- **UI:** UIKit (`UITableView`, `UICollectionView`), Core Animation (`CATransform3D` for Cover Flow, `CADisplayLink` for its spring), Core Graphics for the vector icons and artwork, Accelerate (vImage) for the blurred Now Playing background.
- **Videos:** `MPMoviePlayerViewController` for full-screen playback, `AVAssetImageGenerator` for thumbnails.
- **Lock screen and remote:** `MPNowPlayingInfoCenter` and UIKit remote-control events.

No third-party libraries. Everything is in the iOS 6 SDK.

## What's in here

| Path | What it does |
|---|---|
| `Sources/Audio/PLAudioEngine.m` | Decoder thread, ring buffer, AUGraph and EQ. Gapless: when one song runs out, the next is decoded straight into the same PCM stream. |
| `Sources/Audio/PLRingBuffer.h` | Single-producer/single-consumer lock-free ring (the render thread never takes a lock). |
| `Sources/PLPlayer.m` | Queue, shuffle, repeat, resume, lock screen info, remote/headphone controls, audio session, EQ presets. |
| `Sources/UI/PLRootViewController.m` | Root screen: library navigation, the mini player, Now Playing sliding up over it, and Cover Flow when you rotate. |
| `Sources/UI/PLCoverFlowView.m` | Cover Flow: Core Animation 3D transforms, momentum and spring snapping, reused layers. |
| `Sources/UI/PLArtwork.m` | Artwork pipeline: renders and caches rounded, round, blurred and Cover Flow (with reflection) versions in the background. |
| `Sources/UI/PLNowPlayingViewController.m`, `PLScrubber.m` | Now Playing and its scrubber. |
| `Sources/UI/PLLibraryViewController.m`, `PLAlbumsViewController.m`, `PLAlbumViewController.m`, `PLListViewController.m` | Library, album grid, album page, artist/song/playlist lists. |
| `Sources/UI/PLEQViewController.m` | Equalizer sheet. |
| `Sources/UI/PLVideosViewController.m` | Music videos: list with frame thumbnails, full-screen playback. |
| `Sources/UI/PLTheme.m`, `PLCells.m`, `PLLibrary.m` | Colours, fonts, vector icons, springs, table cells, library queries. |
| `tools/to-m4v.sh` | Converts videos to iPod-friendly .m4v with ffmpeg. |
| `Resources/` | `Info.plist` (background audio on) and icons. |
| `mockups/` | Rendered mockups of the screens (not device screenshots) and the script that draws them. |

## The interface

- **Library**: Playlists, Artists, Albums and Songs, plus a Recently Played grid. Big bold titles that shrink into the nav bar as you scroll.
- **Album pages**: large art with a soft shadow, Play and Shuffle buttons, track list with an animated bar icon on the song that's playing.
- **Mini player** along the bottom, with a progress line. Tap it or swipe up for Now Playing.
- **Now Playing**: a blurred, darkened copy of the album art fills the background, the art shrinks with a spring when you pause, and a scrubber that slows down for fine seeking when you drag your finger up away from it (half speed, then quarter speed). Drag down to close.
- **Cover Flow**: turn the iPod sideways. Covers are real 3D layers with perspective and reflections. Flick and they glide on momentum, then settle on a cover with a critically damped spring, the same feel as the original. Tap the centre cover and it flips over to its track list; tap a song to play it. Turn back to portrait to return.
- **Equalizer** sheet with presets, a live response curve, 10 vertical sliders and a preamp.
- **Music Videos**: every music video synced to the iPod, with a frame from each video as its thumbnail. Tap one and the music pauses and the video plays full screen, in either orientation, with the standard iOS controls. Headphone and lock-screen buttons leave the music alone while it's up.

![Music Videos](mockups/7-music-videos.png)

Everything is drawn in code (icons are vector paths, no image assets), uses only iOS 6 APIs, and works at the iPod's Retina 640x960.

### Keeping Cover Flow smooth on the A4

The A4 has 256 MB of RAM and an old GPU, so Cover Flow is built to do as little as possible per frame:
- Each cover's bitmap, with its reflection already baked in, is rendered once on a background queue at the exact pixel size shown, then cached (about 14 MB, emptied on a memory warning and when you leave Cover Flow).
- Only about 15 layers ever exist. Layers that slide off one side are reused for covers coming in on the other.
- No masks, shadows or `shouldRasterize` on the moving layers, so the GPU only composites flat textures.
- Animation runs on `CADisplayLink` with a closed-form spring, so there's no per-frame allocation.

## Playback

- **Gapless** for ALAC, WAV and AIFF. AAC and MP3 play fine, but may keep a few ms of encoder padding between tracks.
- Decodes everything to 32-bit float at 44.1 kHz. 16-bit/44.1 ALAC passes through without loss, and hi-res files get resampled to 44.1 kHz.
- **10-band EQ** (31 Hz to 16 kHz, ±12 dB) with automatic headroom so boosts don't clip, a preamp, and presets.
- **Lock screen and headphone remote**: play/pause, next, previous, artwork on the lock screen. It pauses when headphones are unplugged.
- **Resume**: it remembers the queue, song and position, and comes back paused at the exact spot.

## Music videos: use .m4v

**.m4v is the format to use.** The iPod touch 4G decodes H.264 in hardware up to 720p at 30 fps (Main profile, level 3.1) with AAC audio. Anything outside that either won't play or stutters. `.mov` and `.mp4` files with H.264 inside play too, but converting everything to .m4v keeps it predictable.

`tools/to-m4v.sh` converts any video ffmpeg can read (batch-friendly, keeps the originals):

```bash
bash tools/to-m4v.sh clip.mov other.mp4          # writes clip.m4v, other.m4v next to them
bash tools/to-m4v.sh -o ~/ipod-videos ~/Videos/* # or into one folder
```

It scales down to fit 1280x720, caps the frame rate at 30, and encodes H.264 Main 3.1 with AAC stereo at 160 kbps. Then add the .m4v files in iMazing (or iTunes) and set their kind to **Music Video**, so they show up under Music Videos in the app rather than in Apple's Videos app.

## Download (no build needed)

A prebuilt `.deb` is attached to each [GitHub release](https://github.com/RathnamS089/ipod_touch4g_musicplayer/releases/latest). Grab `dev.ipod.music_<version>_iphoneos-arm.deb`, do [3. Prepare the iPod](#3-prepare-the-ipod-one-time) once, then install it as in [4. Install](#4-install) under **By hand**. Only build it yourself if you want to change the code.

| Release | iOS | Arch | Signing | Device-tested |
|---|---|---|---|---|
| [v0.3.0](https://github.com/RathnamS089/ipod_touch4g_musicplayer/releases/tag/v0.3.0) | 6.0+ (made for 6.1.6) | armv7 | ldid fakesign, SHA-1 | Not yet |

## 1. Toolchain on Linux (one-time)

```bash
sudo apt install build-essential fakeroot rsync curl perl git libxml2 zip

export THEOS=~/theos
git clone --recursive https://github.com/theos/theos.git $THEOS

# iOS clang/ld64 toolchain for Linux (x86_64)
mkdir -p $THEOS/toolchain
curl -L https://github.com/L1ghtmann/llvm-project/releases/latest/download/iOSToolchain-x86_64.tar.xz \
  | tar -xJ -C $THEOS/toolchain

# iOS 10.3 SDK (Theos' patched SDK; we target iOS 6.0 with it)
curl -L https://github.com/theos/sdks/releases/latest/download/iPhoneOS10.3.sdk.tar.xz \
  | tar -xJ -C $THEOS/sdks

echo 'export THEOS=~/theos' >> ~/.bashrc
```

**On a Mac**, current Xcode can't build armv7, so run the steps above in an Ubuntu container instead (Docker Desktop or OrbStack). On Apple Silicon use `iOSToolchain-aarch64.tar.xz` in place of the x86_64 one, add `xz-utils` to the `apt install`, and share the repo into the container:

```bash
docker run -it --rm -v "$PWD":/src ubuntu:22.04 bash   # then run the steps above, and `cd /src` to build
```

Two SDK quirks are already handled in the `Makefile`:
- Theos' 9.3 SDK fails to link on Linux (it's missing `liblaunch`), so the project uses **10.3**.
- The 10.3 stubs leave out `memcpy` and `memset`, so the Makefile tells the linker to resolve those two at runtime (`-Wl,-U,_memcpy -Wl,-U,_memset`). On the iPod they come from libSystem as usual.

## 2. Build

```bash
cd ipod_touch4g_musicplayer
make                     # debug build
make package FINALPACKAGE=1   # release .deb in ./packages
```

The build targets `armv7`, iOS 6.0+, and fakesigns with `ldid -S -Hsha1`. iOS 6 predates SHA-256 code signatures.

## 3. Prepare the iPod (one-time)

1. Make sure it's on **iOS 6.1.6** and jailbroken with **p0sixspwn**.
2. In Cydia, install **OpenSSH** and **UIKit Tools** (for `uicache`).
3. **Change the default passwords right away.** Every jailbroken device ships with `alpine`:
   ```bash
   ssh root@<ipod-ip>     # password: alpine
   passwd                 # new root password
   passwd mobile          # new mobile password
   ```
4. iOS 6's OpenSSH is old, so a modern laptop has to allow its legacy algorithms. Add this to `~/.ssh/config`:
   ```
   Host ipod
       HostName <ipod-ip>
       User root
       HostKeyAlgorithms +ssh-rsa
       PubkeyAcceptedAlgorithms +ssh-rsa
       KexAlgorithms +diffie-hellman-group14-sha1,diffie-hellman-group1-sha1
   ```
   Optional: `ssh-copy-id ipod` so you don't type the password on every install.

## 4. Install

**With Theos** (builds, copies, installs and refreshes the home screen):
```bash
export THEOS_DEVICE_IP=ipod     # the Host alias above, or the IP
make package install FINALPACKAGE=1
```

**By hand**, with the `.deb` from the [latest release](https://github.com/RathnamS089/ipod_touch4g_musicplayer/releases/latest) or the one `make package` leaves in `packages/`:
```bash
scp -O packages/dev.ipod.music_0.3.0_iphoneos-arm.deb ipod:/tmp/
ssh ipod 'dpkg -i /tmp/dev.ipod.music_0.3.0_iphoneos-arm.deb && su mobile -c uicache'
```

`-O` makes `scp` use the old SCP protocol: newer OpenSSH clients default to SFTP, which iOS 6's OpenSSH may not offer.

It appears on the home screen as **Music**, next to Apple's own Music app (it has its own bundle id, `dev.ipod.music`, and lives in `/Applications/MusicPlayer.app`, so the two never clash). Sync music with iMazing as usual, and it shows up right away.

Uninstall: `ssh ipod 'dpkg -r dev.ipod.music && su mobile -c uicache'`

If you installed an earlier build under the old name, remove it first: `ssh ipod 'dpkg -r dev.needle.player'`.

## 5. Debugging

- **Logs:** install `syslogd to /var/log/syslog` from Cydia, then `ssh ipod 'tail -f /var/log/syslog | grep "\[Music\]"'`. The app logs with `[Music]`.
- **App closes instantly / `Killed: 9`:** the signature wasn't accepted. Install `ldid` from Cydia and re-sign on the device:
  `ssh ipod 'ldid -S /Applications/MusicPlayer.app/MusicPlayer'`
- **A song is missing:** songs with old FairPlay DRM, or ones not actually on the device, have no file URL and are skipped. Re-rip or re-buy them DRM-free.
- **No sound but the time moves:** check the mute switch isn't the problem (the app uses the Playback category, so it should ignore it), then check syslog for an `audio engine setup failed` line.

## What I could and couldn't check

- ✅ The whole project **compiles, links and packages** for armv7 / iOS 6.0 on Linux with no compiler warnings. The binary has `LC_VERSION_MIN_IPHONEOS 6.0`, `LC_MAIN` and a SHA-1 code signature, and every symbol it imports exists on iOS 6.
- ❌ It has **not run on a real iPod or a simulator**. Things most likely to need a tweak on the device:
  - **Cover Flow frame rate** on the A4. If it stutters, lower `kReach` (covers drawn each side) in `PLCoverFlowView.m` from 7 to 5.
  - **Cover Flow tilt direction**: side covers should face the centre. If they face outwards, flip the sign of the angle in `PLPoseFor`.
  - **Rotation**: Cover Flow opens as a landscape-only screen when the iPod turns. iOS 6 rotation can be fussy; if it doesn't appear or gets stuck sideways, the logic is in `PLRootViewController.m` (`orientationChanged`).
  - Reading album art (`MPMediaItemArtwork`) off the main thread. It's documented as safe, but if you see crashes in `PLArtwork.m`, move that one call to the main thread.
  - The NBandEQ unit accepting the float format (if setup fails, put an `AUConverter` before the EQ).
  - Remote-control events reaching the app on every path (lock screen, headphones, multitasking bar).
  - Layout on the real 480-point-tall screen, the look of the volume slider and the iOS 6 switch.
  - **Music videos**: that iOS 6 hands third-party apps the synced music videos and a playable file URL for them. Videos bought from iTunes with copy protection won't play (the app says so); your own MP4/M4V files should. Sync them as *Music Video* in iMazing or iTunes, or they show up in Apple's Videos app instead.
- The mockups in `mockups/` follow the same layout numbers as the code, and Cover Flow uses the same 3D math. But they are drawings, not screenshots: the font is **Inter** standing in for **Helvetica Neue** (which the app uses on the device), and the album covers are made up. Regenerate with `python3 mockups/render_mockups.py mockups` (needs Pillow, NumPy and the Inter font).

## Ideas to tinker with next

- **ReplayGain**: read gain tags with `AVAsset` metadata and apply it in the render callback.
- **Crossfeed** for headphones: a tiny biquad in the render callback, very Rockbox.
- **Folder browsing** of `/var/mobile/Media/` for FLAC files decoded with a bundled libFLAC, since AVFoundation doesn't do FLAC on iOS 6.
- **Themes**: swap the accent colour in `PLTheme.m`, or pick it from each album's art.
- **Battery-friendly decode**: bigger ring buffer and longer decoder sleeps while the screen is locked.
