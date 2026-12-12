# ENCORE

**A miniature concert for your Mac.** Four friends rehearse in a rainy garage. Give them a song and they find the pulse, trade looks, miss the occasional fill and, if the music gets big enough, open the room.

[![The Green Room Quartet: bass, drums, keys and guitar, before the first note](Evidence/Still/Green-Room.png)](Evidence/Film/Last-Light.mp4)

## First night

Apple Silicon · macOS 14.4 or later · Metal. From the repository root with Apple Command Line Tools installed:

```sh
./run --demo
```

Or double-click the locally built `dist/ENCORE.app` and press **Space**. No account, server, microphone or audio capture permission required. Start with the director's camera (**0**) and the window out of companion mode.

**Watch the bear at 8 seconds.** The band pulls up short at 20.775. The *second* build breaks through at 33.4. Press **R** around 42 seconds for a different angle, or let the last chord ring out and watch the garage come back. Try **⇧⌘D** for the quieter world. Both tracks are original; the app listens to the mixed waveform, not cue sheets.

[![Two ways out of the garage: the arena and the midnight rooftops](Evidence/Still/Worlds.png)](Evidence/Film/After-Rain.mp4)

**Offline films** · [Last Light, 61 s](Evidence/Film/Last-Light.mp4) · [Thread the Needle, 25 s](Evidence/Film/Thread-the-Needle.mp4) · [After Rain, 46 s](Evidence/Film/After-Rain.mp4) · [Side study, silent ¼ speed](Evidence/Film/At-the-Kit.mp4). These are deterministic Metal renders, not screen recordings or evidence of live sync. Open the MP4s locally if GitHub offers only a download.

**Does the drummer actually listen?** Try the [12-second listening test](Evidence/Film/Listening-Test.mp4). Six copies of the same bear hear six different signals. The gold frame tells you which one you're hearing. Watch what happens to the room when the drum stem disappears.

## Play your own music

- **Local:** drop an unprotected audio file into the room or use **⌘O**. Try PCM WAV if a codec won't open. ENCORE plays the file and looks a few seconds ahead for windups.
- **Live, experimental:** start audio you may analyze, press **⌘L**, then select the player. The player keeps making the sound. ENCORE never plays back the tap. Click **Listening** or press **⌘.** to stop. Browser output can include other tabs. System audio can include calls and alerts.
- **Test without a service:** **⌘L → Test With a Separate Player…** offers an opt-in check using the bundled song and macOS `afplay`. This can play sound and request system audio access. The real permission and tap path has **not** been verified; see [privacy, recovery and the manual check](docs/capture.md). No Spotify or YouTube integration or compatibility claim.

## From the front row

Move the pointer into the window or press **H** to restore controls. **⌘,** opens Show Options, including volume, gentle lighting, reduced motion, always-on-top and transparent companion modes. Use **Esc** to leave full screen or companion.

| Key | Action |
| --- | --- |
| Space · ⌘. | Play/pause local audio · stop any source |
| ⌘D · ⇧⌘D | Last Light · After Rain |
| C · F | Companion · full screen |
| K · 0 | Toggle wide lock · restore director |
| 1–8 | Wide, drums, bass, guitar, keys, rail, side, over shoulder |
| R | Replay a recent local passage after at least 3 s; continue at the old playhead |
| D · [ / ] | Diagnostics · shift motion by 10 ms (positive leads audio; ±500 ms) |

For the cable-level tracking shot, turn on **Show Options → Experiments → One-take camera**, then restart Last Light with **⌘D**. Leave reduced motion, companion and camera lock off for this shot. The other six experiments default on. Restart a source after changing experiments. A positive offset cannot reveal an unknown future hit on a live source.

![From left: the kit, bass and guitar during Last Light](Evidence/Still/Details.png)

## Build and explore

```sh
scripts/build
open dist/ENCORE.app
ditto -c -k --keepParent dist/ENCORE.app dist/ENCORE-macOS-arm64.zip
```

`scripts/build debug` selects an unoptimized build. The release compiles C11 and Swift in Swift 5 mode, bundles both WAVs, the icon, meshes and Metal source, then ad-hoc signs and verifies the app. This is a local build, not notarized or configured for distribution. `ENCORE_SIGN_IDENTITY` selects an installed signing identity. Rebuild locally rather than disabling macOS protections. The app and ZIP are build outputs, not committed binaries.

- **Signal:** AVAudioEngine or an explicit Core Audio process tap → mono PCM → Accelerate spectral analysis → pulse, hit and part evidence. Live data passes through a bounded C ring. No network services, saved listening history or raw tap recordings.
- **Performance:** `Sources/Performance` turns time-stamped evidence into limb assignments, actions, venue transitions, camera cuts and short-lived musical memory. Replay seeks the local file, not a captured stream.
- **Stage:** AppKit hosts a custom instanced Metal renderer. `Sources/Stage` poses the musicians and set; `Resources/Velvet.metal` shades the materials, shadows, lights and crowd. [Rebuild the editable Blender scene](docs/testing.md#workshop) or see the [Cycles study](Evidence/Still/Blender.jpg).
- **Credits and rights:** Original characters, geometry, art, scores, synthesis and code for this project. No third-party model, sample pack or pretrained weights ship. Apple frameworks and system symbols are used on macOS; Blender, Python packages and FFmpeg are optional development tools, not redistributed. No separate redistribution license is granted here. Use music you have permission to play and analyze.

[Test report and limitations](docs/testing.md) · [Analyzer measurements](docs/analysis.md) · [Scores and fixture generation](docs/music.md) · [Build log](PROGRESS.md)
