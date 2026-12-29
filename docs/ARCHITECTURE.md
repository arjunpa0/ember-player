# How Ember is built

## Five parts

Each part only knows the ones below it. `Package.swift` enforces this.

```mermaid
flowchart TD
    App[Ember<br>menu bar and player] --> AppleMusic
    App --> MacAudio
    MacAudio --> SurroundEngine
    MacAudio --> DTS[DTS<br>from FFmpeg]
    SurroundEngine --> SurroundCore
    AppleMusic --> SurroundCore
```

**SurroundCore** holds rules and nothing else. It only uses Foundation, so all of it can be tested
without a device.

| File | |
| --- | --- |
| `Speaker` | Speaker positions, and layouts such as stereo and 5.1 |
| `MixMatrix` | Where a channel goes when its speaker doesn't exist |
| `OutputDevice` | A device, and the ways it can play |
| `OutputPreferences` | What the listener chose, per device |
| `SteadySign` | A yes or no that ignores short changes |
| `BorrowedOutput` | Remembers the Mac's real output while the silent one stands in for it |
| `Music` | A song, and the place in it |
| `SpeakerMeter` | How loud each speaker is, and which ones a song doesn't use |

**SurroundEngine** works on samples. Everything here is a `SoundSource`, or plays one.

| File | |
| --- | --- |
| `SoundSource` | Anything that makes sound |
| `LiveBuffer` | Music arrives by one clock and leaves by another; this evens it out |
| `RecordedSound` | A file: decoded ahead of time by a thread of its own, played from any place |
| `SurroundSpreader` | Simulated surround for stereo songs |
| `Mixer` | Channels to speakers, turning speakers off, Boost, and a limiter |
| `SpeakerTest` | The test sound |
| `ChannelStorage` | Memory for samples |

**MacAudio** is all of the app's Core Audio.

| File | |
| --- | --- |
| `DeviceList` | The connected outputs |
| `AppCapture`, `AudioApp` | Listens to another app |
| `SilentOutputRoute` | Borrows the Mac's output, and gives it back |
| `SoundFileReader` | Opens a file with the decoder that fits |
| `DTSPackets`, `DTSFileDecoder` | Find the packets in a DTS file, and decode them with FFmpeg |
| `AudioFileDecoder` | Reads sound files with macOS's own decoders |
| `ChannelMap` | Which speaker each channel of a file is for |
| `SpeakerOutput`, `AudioGraph` | Plays on a device: in 3D, on two speakers, or on many |
| `CoreAudio/` | Small helpers for Core Audio's C functions |

**AppleMusic** sends Apple events to the Music app (`MusicRemote`, `AppleEvent`), hears when the song
changes (`MusicTrackObserver`), and reads its Dolby Atmos setting (`MusicSettings`).

**Ember** is the app. It has no window: `MenuBarItem` shows the player below its icon in the menu bar.

| Folder | |
| --- | --- |
| `Player/` | `Player` connects everything. `OutputPicker` knows where to play, `MusicFollower` what is playing, `Playlist` the listener's own files, `PlayerStatus` what to say about it |
| `Views/` | One file for each part of the player |
| `Design/` | Colors, text styles and icons |
| `Demo/` | A made-up Mac and Music app, for tests and pictures. Not in the finished app |

## What happens when Music plays

`MusicFollower` asks Music twice a second what it is doing, and `Player.followMusic` acts on it:

1. `Player` asks `SurroundRoute` for the silent output. Without one, it goes on in stereo.
2. `MusicApp.listen` starts the capture. The first time, macOS asks for permission here.
3. Only when that worked does it become the Mac's output. So the Mac is never silent while a
   question is on the screen.
4. The sound goes through `SurroundSpreader` and `Mixer` to the chosen device.

When Music has been paused for five seconds, everything is given back, so other apps are heard again.

When another app plays for a second (`SoundDevices.isOtherAppPlaying`), `Player` makes way: it gives the
output back and goes on in stereo. Three quiet seconds later, real surround returns. `SteadySign` keeps
alert sounds from switching anything.

The Play button does steps 1 to 4 first and then tells Music to play, so Music isn't heard by itself
for a moment. The Pause button only pauses Music.

## Two sources

The listener chooses the `source`: the Music app or their own files. Nothing else changes it, except files that
are opened with Ember or dropped on it. Until the first choice, Ember doesn't touch Music. With files chosen,
it neither opens Music nor asks it anything. The source that isn't chosen is paused, and keeps its place.

`Playlist` reads the chosen folder again each time Ember opens, so new songs show up. It looks up the length and the
channels only of songs that are on the screen.

## What happens when a file plays

1. `Player` pauses Music and gives the Mac's output back. Files don't need the silent output: their
   channels come straight from the decoder.
2. `Playlist` opens the file. One that can't be played is marked in the list, and skipped unless the listener
   clicked it.
3. `ChannelMap` puts every channel on its speaker, as stereo, 5.1 or 7.1. Channels for speakers above the
   listener go to the nearest ones.
4. The sound goes through `Mixer` to the chosen device, and through `SurroundSpreader` if it is stereo.

macOS can't decode DTS, so [`Sources/DTS`](../Sources/DTS) has FFmpeg's decoder for it. `SoundFileReader`
looks for DTS first: inside a WAV file it claims to be ordinary stereo, and would be loud noise. DTS files have
no table of contents, so `DTSPackets` goes through the file once to know its length and where to jump.

## Services

`Player` never touches the Mac or Music directly. It uses a few small protocols in
[`Services.swift`](../Sources/Ember/Player/Services.swift). `LiveServices.swift` connects
them to the real thing, and `DemoServices.swift` to a made-up one. That is how the tests can unplug
your headphones.

## Threads

- The app runs on the main thread.
- Audio threads call `render` and `write` in SurroundEngine. That code must never wait or ask for
  memory, or the sound crackles. It shares values with the main thread through atomics.
- Each file has a decoding thread. It fills a buffer that the audio thread empties, and ends with the file.
- Questions to Music run in the background, because Music can take a while to answer.

## Rules worth keeping

- **Be honest.** Spread stereo is "Simulated", never "surround".
- **Never surprise the ears.** Headphones that disconnect pause the music. Boost is held back when a
  loud speaker comes on.
- **Always give the Mac's output back,** also after a crash.

## Where to change what

| To… | Look at |
| --- | --- |
| Change a color or text style | `Design/Theme.swift` |
| Move a speaker in the player | `place` in `Views/SpeakerRing.swift` |
| Change how stereo is spread | `SurroundSpreader.swift` |
| Support another speaker layout | `Speaker.swift`, `MixMatrix.swift` |
| Play another kind of file | A new `FileDecoder`, used in `SoundFileReader` |
| Listen to another app | `AudioApp`, and a new `MusicApp` in `LiveServices.swift` |

## Pictures of the player

This draws every state of the player into a folder:

```bash
swift run Ember --pictures pictures
```
