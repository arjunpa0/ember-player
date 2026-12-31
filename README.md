<p align="center">
  <img src="docs/icon.png" width="200" alt="Ember's icon: the grooves of a record, drawn as an e with an orange line">
</p>

<h1 align="center">Ember</h1>

<p align="center"><strong>Hear how Dolby Atmos songs are mixed, speaker by speaker</strong></p>

Hear how a song is built. Ember takes the six channels in Apple Music's Dolby Atmos songs and places them around you, on headphones, two speakers or a full surround system. Solo any channel, focus on the voices or the echoes, and always see whether you're hearing real 5.1, stereo or a simulation. Free and open source for Mac.

<p align="center">
  <a href="https://github.com/arjunpa0/ember-player/releases/download/v1.0.1/Ember-1.0.1.pkg"><img src="docs/download.png" width="280" alt="Download Ember for Mac"></a>
</p>
<p align="center">
  <a href="https://github.com/arjunpa0/ember-player/releases/latest"><img src="https://img.shields.io/github/v/release/arjunpa0/ember-player?style=flat-square&label=version&labelColor=3a3a3c&color=6e6e73" alt="Latest version"></a>
  <a href="https://github.com/arjunpa0/ember-player/releases"><img src="https://img.shields.io/github/downloads/arjunpa0/ember-player/total?style=flat-square&label=downloads&labelColor=3a3a3c&color=D34107" alt="Number of downloads"></a>
</p>
<p align="center">For macOS 15 or later. Your Mac will ask you to allow it once: <a href="#install">see how</a>.</p>

<p align="center">
  <a href="https://youtu.be/UMn0KoOi5s4"><img src="docs/video.jpg" width="720" alt="Watch the Ember video on YouTube (48 seconds)"></a>
</p>
<p align="center"><a href="https://youtu.be/UMn0KoOi5s4">Watch the video</a> (48 seconds, best with headphones)</p>

## What it does

- **Real 5.1 surround.** Songs with a Dolby Atmos mix arrive from Music as six separate channels.
- **A speaker for every channel.** Click one to turn it off, or double-click it to hear it alone. Each one glows as loudly as it plays.
- **Voices or Echoes** in one click: only the center, or only the surround speakers.
- **3D sound on headphones.** The speakers are placed around your head, with head tracking if your headphones have it.
- **Stereo songs stay stereo,** with only the left and right speakers. Or let Ember spread them over all speakers, labelled "Simulated".
- **Boost** for quiet speakers, which holds itself back before it gets too loud.
- **Connected to Music by itself.** Open the app, and whatever Music plays is heard through it.
- **In the menu bar.** Click Ember's icon at the top of the screen to open the player, and anywhere else to close it. The tag beside it says what you hear: "5.1", "Stereo" or "Simulated". The arrow in the corner makes the player small. It can open by itself when you log in.
- **Music's controls:** play, pause, skip, seek, and the song's picture.

## What it can't do

- It plays 5.1, not full Dolby Atmos: the sound that reaches it has no height channels.
- Speakers are not instruments. If a voice was mixed into the left and right speakers too, turning
  off the center won't remove it.
- On two speakers, or headphones, surround is always a simulation of a room.

The label beside the song always tells you which kind of sound you hear. Click it for the details.

## What's next

**Your own files** · *in progress*

Ember is learning to play the surround music you already have. Choose a folder, and your songs become a playlist: Dolby Digital, DTS, FLAC and more, in 5.1, 7.1 or stereo. Turn a speaker off, hear one alone, or listen to only the echoes, just as with Apple Music.

It isn't in the download yet. Follow the progress, or build it yourself, on the [`local-files` branch](https://github.com/arjunpa0/ember-player/tree/local-files).

**Ember for Windows** · *planned*

Ember is only for Mac today. A Windows version is planned, starting with your own surround files.

Have a song that doesn't sound right, or an idea for what should come next? [Tell me on GitHub](https://github.com/arjunpa0/ember-player/issues).

## Install

You need a Mac with macOS 15 or later and the Music app.

1. [Download Ember](https://github.com/arjunpa0/ember-player/releases/download/v1.0.1/Ember-1.0.1.pkg) and open the file. Older versions are under [Releases](https://github.com/arjunpa0/ember-player/releases).
2. macOS will say that it can't check the file, because it isn't registered with Apple. To open it anyway, go to
   **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**.
3. Follow the steps. All sound on your Mac stops for a moment at the end.
4. Open **Ember** from your Applications folder. It has no Dock icon: look for its icon in the menu bar.
5. In Music, set **Settings › Playback › Dolby Atmos** to **Automatic**, for songs in real surround.

Need a song to start with? [Spatial Audio Finder](https://bendodson.com/projects/spatial-audio-finder/) shows which songs by an artist are in Spatial Audio.

### The surround output

Music only sends 5.1 to an output with 5.1 speakers. The installer adds a silent one, called "Ember", that
stands in for them. To leave it out, click **Customize** in the installer; everything still works, in stereo.

While music plays in real surround, that is your Mac's output, so other apps would be
silent. When one starts to play, your own output comes back and the song goes on in stereo; surround returns
a few seconds after the other app stops. Your output also comes back a few seconds after you pause, and when
you quit. If the app ever crashes, it comes back the next time you
open the app, or when you pick it in the Mac's Sound settings.

### Permissions

macOS asks for these the first time you open the app and play music:

| Permission | Why |
| --- | --- |
| System audio recording | To hear the Music app. Nothing is recorded or saved. |
| Control of Music | To show the song, and to play, pause, skip and seek. |

The app makes no network connections. After an update, macOS may ask again.

### Uninstall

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

## Docs

- [Using Ember](docs/GUIDE.md): every control in the player
- [Troubleshooting](docs/TROUBLESHOOTING.md): no sound, only stereo, or a missing permission
- [How Ember is built](docs/ARCHITECTURE.md): the parts, and where to change what

## Contribute

Reports, ideas and code are all welcome. [CONTRIBUTING.md](CONTRIBUTING.md) shows how to start.

## Develop

Run the tests. They need no speakers, no permissions and no Music app:

```bash
./test.sh
```

Open the player on made-up music, without any sound:

```bash
swift run Ember --demo
```

## Thanks

**Harris Jayaraj**

Ember began with his songs. There is so much going on in them: voices, echoes, rhythms and small details that are easy to miss when everything arrives together. Wanting to hear each of those layers, and where it sits around you, is what led to this app. They were also the songs I kept coming back to while building it. Thank you for the music.

**Ben Dodson, for Spatial Audio Finder**

Building Ember meant finding songs that are really mixed for surround, and Apple Music doesn't make them easy to search for. [Spatial Audio Finder](https://bendodson.com/projects/spatial-audio-finder/) solved that for me. Thank you for making it and sharing it with everyone.

### Find songs to try

I recommend [Spatial Audio Finder](https://bendodson.com/projects/spatial-audio-finder/) to anyone using Ember. Enter an artist's name, choose the artist, and it shows which of their songs on Apple Music are in Spatial Audio, including Dolby Atmos. Start with an artist you know well: it's easiest to notice something new in a song you've heard a hundred times.

*Harris Jayaraj and Ben Dodson aren't connected to this project.*

## License

[MIT](LICENSE). The silent output in [`Driver/`](Driver) is built from
[BlackHole](https://github.com/ExistentialAudio/BlackHole) by Existential Audio, a separate program under the
GPL-3.0. If you have BlackHole 16ch itself, the app can use that instead.

Apple Music and Dolby Atmos are trademarks of their owners. This project isn't connected to Apple or Dolby.
