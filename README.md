<p align="center">
  <img src="docs/icon.png" width="200" alt="Ember's icon: a black record with an orange dot">
</p>

<h1 align="center">Ember</h1>

<p align="center"><strong>Hear the layers of your Apple Music songs, speaker by speaker</strong></p>

Ember is a small Mac app that plays the Music app through a room of speakers you can switch on and off one by one, on any headphones or speakers.

## What it does

- **Real 5.1 surround.** Songs with a Dolby Atmos mix arrive from Music as six separate channels.
- **A speaker for every channel.** Click one to turn it off, and hear only the voices, or only the echoes. Each one glows as loudly as it plays.
- **3D sound on headphones.** The speakers are placed around your head, with head tracking if your headphones have it.
- **Simulated surround for stereo songs.** They are spread over all speakers, and labelled "Simulated".
- **Boost** for quiet speakers, which holds itself back before it gets too loud.
- **Connected to Music by itself.** Open the app, and whatever Music plays is heard through it.
- **Music's controls in the window:** play, pause, skip, seek, and the song's picture.

## What it can't do

- It plays 5.1, not full Dolby Atmos: the sound that reaches it has no height channels.
- Speakers are not instruments. If a voice was mixed into the left and right speakers too, turning
  off the center won't remove it.
- On two speakers, or headphones, surround is always a simulation of a room.

The label beside the song always tells you which kind of sound you hear. Click it for the details.

## Install

You need a Mac with macOS 15 or later and the Music app.

1. Download the `.dmg` file from the [latest release](https://github.com/arjunpa0/ember-player/releases/latest) and open it.
2. Drag **Ember** onto **Applications**, and open it from there.
3. macOS will say that it can't check the app, because it isn't registered with Apple. To open it anyway, go to
   **System Settings › Privacy & Security**, scroll down, and click **Open Anyway** next to Ember.

If you would rather not do that, [build it yourself](#build-it-yourself).

### For real surround: a silent output

Music only sends 5.1 to an output with 5.1 speakers. The "Ember" output is a silent one that
stands in for them. Without it everything still works, in stereo.

1. Open **Surround Output (optional).pkg** from the download, and follow the steps. macOS asks for **Open Anyway**
   here too. All sound on your Mac stops for a moment at the end.
2. In Music, set **Settings › Playback › Dolby Atmos** to **Automatic**.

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

The app makes no network connections. After you build it again, macOS may ask again.

### Build it yourself

You need [Xcode 26](https://apps.apple.com/app/xcode/id497799835) or later.

1. Download the project:
   ```bash
   git clone https://github.com/arjunpa0/ember-player.git
   ```
   ```bash
   cd ember-player
   ```
2. Build the app, then open it:
   ```bash
   ./build.sh
   ```
   ```bash
   open "dist/Ember.app"
   ```
3. For real surround, build the silent output's installer, then open it:
   ```bash
   Driver/build.sh
   ```
   ```bash
   open "dist/Ember Driver.pkg"
   ```

`./dmg.sh` makes the download itself, for Apple silicon and Intel.

### Uninstall

Quit Ember and move `Ember.app` to the Trash. If you installed the silent output, remove it too. This asks
for your password, and all sound stops for a moment at the end:

```bash
sudo rm -rf /Library/Audio/Plug-Ins/HAL/Ember.driver
```
```bash
sudo pkgutil --forget local.ember.driver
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
| [`Ember`](Sources/Ember) | The app: the player and its window |

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains how they fit together, and where to change what.

## Develop

Run the tests. They need no speakers, no permissions and no Music app:

```bash
./test.sh
```

Open the window on made-up music, without any sound:

```bash
swift run Ember --demo
```

## Licence

[MIT](LICENSE). The silent output in [`Driver/`](Driver) is built from
[BlackHole](https://github.com/ExistentialAudio/BlackHole) by Existential Audio, a separate program under the
GPL-3.0. If you have BlackHole 16ch itself, the app can use that instead.

Apple Music and Dolby Atmos are trademarks of their owners. This project isn't connected to Apple or Dolby.
