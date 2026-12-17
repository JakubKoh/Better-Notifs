# Better Notifs

A small menu bar app for Apple silicon Macs. The notch drops down to show Claude alerts, a working companion, or the current track or video. Claude alerts briefly take priority and then return you to the player.

[Download the Apple silicon app](https://github.com/JakubKoh/Better-Notifs/raw/refs/heads/main/Better-Notifs-arm64.zip) · [Setup and tests](Getting%20Started.txt) · [MIT license](LICENSE)

<img src="Source/Animations/Goose.gif" alt="Animated goose" width="70"> <img src="Source/Animations/Duck.gif" alt="Walking duck" width="70"> <img src="Source/Animations/Frog.gif" alt="Animated frog" width="70">

## Getting started

Requires macOS 13 or later on Apple silicon. Live audio levels require macOS 14.2 or later. The download is locally signed and has not been notarized by Apple. If macOS blocks it, build from source below.

1. Unzip the app, move it to Applications and open it. Click **Preview** to try an alert. Pick a built-in sound or choose a local audio file.
2. **Working** defaults to **On hover** with the goose. Choose **Always** for continuous visibility while a task is running. Use the small play button to try a companion.
3. **Now Playing** defaults to **On hover** and remembers your choice. Choose **On hover** or **Always** for artwork, title, artist or channel, and audio levels that pick up colors from the artwork.
4. Use the green macOS window button for full screen. Closing settings keeps the app running. Click its Dock icon or select Open Better Notifs from the menu bar checkmark to reopen it.

Better Notifs plays the flop animation and shows “Claude retrying” once per retry sequence. It recognizes explicit retry events and repeated identical main-thread API requests without a response. If the turn ends with an API error, “Claude failed.” appears with the selected animal’s flop animation. Stopping a turn yourself clears the indicator. Choose Preview failure from the menu bar checkmark to try it.

For retry detection, Better Notifs checks up to 64 KB at the end of the active Claude Code session log on this Mac. On launch it also checks busy local CLI sessions to recover a retry already in progress. It uses the session ID and event metadata. No conversation text is saved or sent by Better Notifs. Retry detection depends on the local log format. The StopFailure hook handles final failures independently.

## Visibility

Open Visibility beside Preview. Give priority to Claude is on by default. When both would appear, Claude’s working status takes the place of the player until the task ends. Working still follows Off, On hover or Always. Claude alerts take priority either way. The three hide options start off.

- Hide Now Playing in full screen hides the player, including on hover.
- Hide notifications in full screen suppresses Claude banners. Your chosen sound still plays. Hidden banners do not replay when you return.
- Hide Now Playing in YouTube, Spotify or Music hides the player when its app or YouTube tab is in front. Switching to another tab or app restores your usual display mode.

Hover over the player to pause or resume. In Spotify and Apple Music, the side buttons go to the previous or next track. YouTube’s jump back or forward five seconds. The orange line shows video progress. Live streams without a known duration only show playback controls. Only the button row accepts clicks. The button under your pointer lights up. Track changes keep the player open.

YouTube controls need Better Notifs extension 1.3 or newer. When the extension version changes, reload Better Notifs on the browser’s extensions page, then refresh existing YouTube and Claude tabs. Tabs opened before the reload lose their connection until refreshed. If your browser loaded a temporary copy, use Set up browsers to load the current folder. No additional browser permissions are needed.

## Connections and privacy

- **Claude Code** — On launch, Better Notifs detects Claude Code, backs up your settings and adds local event hooks. Restart existing sessions. Disconnect removes these hooks and prevents automatic reconnection.
- **Claude Desktop** — grant Accessibility to detect response controls in the main window. English button labels and question detection are heuristics. Switching conversations or stopping a reply can affect alerts.
- **Claude web and YouTube** — On launch the app prepares a local native messaging helper for each supported browser it finds. Click **Set up browsers**, then **Open** by the browser you use. Enable Developer mode and drag the orange folder onto the extensions page. Reload your tabs. Repeat per browser and profile. A checkmark appears after the helper hears from the browser. Chrome, Arc, Dia, Edge, Brave, Chromium and Vivaldi are detected. Browser policies may restrict unpacked extensions. Safari and Firefox are unsupported.
- **Codex** — when Working is enabled, the app looks for task start and stop markers in recent local session files. It reads a bounded portion of changed files on this Mac. No chat text is saved by Better Notifs or uploaded. This is a working indicator only. Older sessions and changes to the log format may be missed.
- **Apple Music** — Open the Music app, then click Connect beside Apple Music and allow Automation. Better Notifs reads the title, artist and available cover art directly from Music. When multiple sources are active, playing media takes priority over paused media. The most recently active player wins a tie.
- **Live waveform** — The seven bars measure separate frequency bands from bass to treble and use the artwork’s colors. They settle when playback pauses. Live levels require system audio recording permission on macOS 14.2 or later. If an app or protected stream does not provide audio, the bars stay flat.
- **Spotify and browser audio** — Spotify connects automatically when already authorized. Otherwise click **Connect** and allow Spotify automation. Allow system audio recording for live levels. Audio samples stay in memory. Other tabs in the same browser may influence the meter. Artwork requests go to the corresponding image servers.

Playback takes priority over the Codex companion. If a YouTube tab was open during extension setup, reload it once. The overlay follows the pointer between displays and supports native full-screen Spaces. Exclusive or protected video modes may differ.

## Build from source

Install the Apple Command Line Tools with a recent macOS SDK and a stable Rust compiler. No Cargo packages are needed.

```sh
git clone https://github.com/JakubKoh/Better-Notifs.git
cd Better-Notifs
./Source/build.sh
open "Better Notifs.app"
```

The build runs the Rust tests and signs the app locally. Run `Source/Tests/media.sh` to verify the seven frequency bands, playback routing and Apple Music commands without opening a player. See [Getting Started](Getting%20Started.txt) for browser fixtures, native messaging tests, and an interactive full-screen test. Source changes can cause macOS to request permissions again.

## License

The code and companion GIFs are MIT licensed. See [animation credits and sources](Source/Animations/CREDITS.txt).
