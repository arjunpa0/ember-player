<div align="center">

<img src="docs/icon.png" width="140" alt="Ember's icon: the grooves of a record, drawn as an e with an orange line">

# Ember

**A song has many parts, but you only hear them all together.<br>Ember lets you hear them one speaker at a time.**

[Installation](#installation) • [Usage](#usage) • [FAQ](#faq) • [Permissions](#permissions) • [Roadmap](#roadmap) • [How it works](#how-it-works) • [Contributing](#contributing)

<img src="docs/demo.gif" width="800" alt="The Ember player with six glowing speakers around a record. They are clicked off one by one until only the center speaker plays, and then all come back.">

<a href="https://github.com/arjunpa0/ember-player/releases/download/v1.0.1/Ember-1.0.1.pkg"><img src="docs/download.png" width="280" alt="Download Ember for Mac"></a>

<a href="https://github.com/arjunpa0/ember-player/releases/latest"><img src="https://img.shields.io/github/v/release/arjunpa0/ember-player?style=flat-square&labelColor=3a3a3c&label=version&color=6e6e73" alt="Latest version"></a> <a href="https://github.com/arjunpa0/ember-player/releases"><img src="https://img.shields.io/github/downloads/arjunpa0/ember-player/total?style=flat-square&labelColor=3a3a3c&label=downloads&color=D34107" alt="Number of downloads"></a> <img src="https://img.shields.io/badge/macOS-15%2B-6e6e73?style=flat-square&labelColor=3a3a3c" alt="For macOS 15 or later"> <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-6e6e73?style=flat-square&labelColor=3a3a3c" alt="MIT license"></a>

[Watch the video with sound](https://youtu.be/UMn0KoOi5s4) (48 seconds, best with headphones)

</div>

Play a Dolby Atmos song in Apple Music and double-click a speaker. Everything else goes quiet, and you hear only what that speaker plays: often the singer, the echoes or the deep bass.

It's for anyone who loves music and wants to hear more in the songs they know. Most tools like this are made for professionals. Ember is simple, free and open source, and works with the headphones or speakers you already have.

## Installation

You need a Mac with macOS 15 or later and the Music app.

1. [Download Ember](https://github.com/arjunpa0/ember-player/releases/download/v1.0.1/Ember-1.0.1.pkg) and open the file.
2. Allow it once, as described below, and follow the steps. All sound on your Mac stops for a moment at the end.
3. Open **Ember** from your Applications folder. It has no Dock icon: look for its icon in the menu bar.
4. In Music, set **Settings › Playback › Dolby Atmos** to **Automatic**.

> [!IMPORTANT]
> macOS will say that it can't check the file, because it isn't registered with Apple. To open it anyway, go to **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**.

Older versions are under [Releases](https://github.com/arjunpa0/ember-player/releases).

## Usage

Play a Dolby Atmos song you know by heart, click Ember's icon, and try this:

| Do this | And you hear |
| --- | --- |
| Click **Voices** | Only the center, where most songs put the singer |
| Click **Echoes** | Only the surround speakers: echoes, choirs and wide sounds |
| Click a speaker | The song without it |
| Double-click a speaker | That speaker alone. Double-click it again to go back |
| Click **All** | The whole song |

> [!TIP]
> No song in mind? [Spatial Audio Finder](https://bendodson.com/projects/spatial-audio-finder/) shows which songs by an artist are in Spatial Audio.

[Using Ember](docs/GUIDE.md) explains every control.

## FAQ

<details>
<summary><strong>Do I need headphones or speakers made for Dolby Atmos?</strong></summary>

No. Any headphones or speakers that work with your Mac will do. Ember takes the six channels of the song and places them around you. On headphones and on two speakers, that room is simulated.

</details>

<details>
<summary><strong>Is this full Dolby Atmos?</strong></summary>

No. Ember plays the 5.1 version that Music sends: six channels, without the height channels.

</details>

<details>
<summary><strong>Can I remove the vocals, or hear just the drums?</strong></summary>

Not exactly. Speakers are not instruments. In many songs the lead voice is mostly in the center, but if it was mixed into the left and right speakers too, turning off the center won't remove it.

</details>

<details>
<summary><strong>Is it real surround on headphones?</strong></summary>

The six channels are real. The speakers around you are simulated, on headphones and on two speakers. The label beside the song always tells you which kind of sound you hear. Click it for the details.

</details>

<details>
<summary><strong>Why do I only hear stereo?</strong></summary>

The song may have no Dolby Atmos mix, or **Settings › Playback › Dolby Atmos** in Music may not be on **Automatic**. [Troubleshooting](docs/TROUBLESHOOTING.md) has the other causes.

</details>

<details>
<summary><strong>Why does it add an output called “Ember” to my Mac?</strong></summary>

Music only sends 5.1 to an output with 5.1 speakers. The installer adds a silent one, called "Ember", that
stands in for them. To leave it out, click **Customize** in the installer; everything still works, in stereo.

While music plays in real surround, that is your Mac's output, so other apps would be
silent. When one starts to play, your own output comes back and the song goes on in stereo; surround returns
a few seconds after the other app stops. Your output also comes back a few seconds after you pause, and when
you quit. If the app ever crashes, it comes back the next time you
open the app, or when you pick it in the Mac's Sound settings.

</details>

<details>
<summary><strong>How do I uninstall it?</strong></summary>

Quit Ember (right-click its icon in the menu bar) and move `Ember.app` to the Trash. Then remove the surround output. This asks
for your password, and all sound stops for a moment at the end:

```bash
sudo rm -rf /Library/Audio/Plug-Ins/HAL/Ember.driver
```
```bash
sudo pkgutil --forget local.ember.driver
```
```bash
sudo pkgutil --forget local.ember.app
```
```bash
sudo killall coreaudiod
```

</details>

Something else? See [Troubleshooting](docs/TROUBLESHOOTING.md), or [ask on GitHub](https://github.com/arjunpa0/ember-player/issues).

## Permissions

macOS asks for these the first time you open the app and play music:

| Permission | Why |
| --- | --- |
| System audio recording | To hear the Music app. Nothing is recorded or saved. |
| Control of Music | To show the song, and to play, pause, skip and seek. |

The app makes no network connections. After an update, macOS may ask again.

## Roadmap

- [x] Apple Music in real 5.1
- [x] Any speaker on its own
- [ ] **Your own files** (in progress): Dolby Digital, DTS, FLAC and more, in 5.1, 7.1 or stereo. Follow it on the [`local-files` branch](https://github.com/arjunpa0/ember-player/tree/local-files)
- [ ] **Ember for Windows** (planned), starting with your own surround files

Have an idea for what should come next? [Tell me on GitHub](https://github.com/arjunpa0/ember-player/issues).

## How it works

```mermaid
flowchart LR
    Music[Music app] -->|5.1, through the silent output| Capture
    Music -->|or stereo| Capture
    Capture --> Spreader[Spreader<br>stereo songs only]
    Spreader --> Mixer[Mixer<br>speakers on/off, Boost]
    Mixer --> H[Headphones, in 3D]
    Mixer --> S[Two speakers]
    Mixer --> R[Surround speakers]
```

The code is plain Swift without other packages, in five small parts:

| Folder | What it does |
| --- | --- |
| [`SurroundCore`](Sources/SurroundCore) | The rules: speakers, devices, and what goes where |
| [`SurroundEngine`](Sources/SurroundEngine) | Works on the sound: mixing, spreading, Boost |
| [`MacAudio`](Sources/MacAudio) | Talks to the Mac's sound devices |
| [`AppleMusic`](Sources/AppleMusic) | Talks to the Music app |
| [`Ember`](Sources/Ember) | The app: the player and its place in the menu bar |

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how they fit together, and where to change what.

## Contributing

Reports, ideas and code are all welcome. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to start.

```bash
swift run Ember --demo   # the player on made-up music, without any sound
./test.sh                # the tests: no speakers, permissions or Music app needed
```

## Thanks

**Harris Jayaraj**

Ember began with his songs. There is so much going on in them: voices, echoes, rhythms and small details that are easy to miss when everything arrives together. Wanting to hear each of those layers, and where it sits around you, is what led to this app. They were also the songs I kept coming back to while building it. Thank you for the music.

**Ben Dodson, for Spatial Audio Finder**

Building Ember meant finding songs that are really mixed for surround, and Apple Music doesn't make them easy to search for. [Spatial Audio Finder](https://bendodson.com/projects/spatial-audio-finder/) solved that for me. Thank you for making it and sharing it with everyone.

*Harris Jayaraj and Ben Dodson aren't connected to this project.*

## License

[MIT](LICENSE). The silent output in [`Driver/`](Driver) is built from
[BlackHole](https://github.com/ExistentialAudio/BlackHole) by Existential Audio, a separate program under the
GPL-3.0. If you have BlackHole 16ch itself, the app can use that instead.

Apple Music and Dolby Atmos are trademarks of their owners. This project isn't connected to Apple or Dolby.
