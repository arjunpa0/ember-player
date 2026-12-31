# Troubleshooting

This page is for Ember 1.0. If nothing here helps, [open an issue](https://github.com/arjunpa0/ember-player/issues/new/choose).

## macOS won't open the installer

Ember isn't registered with Apple, so macOS can't check it. Only continue if you downloaded it from [this repository](https://github.com/arjunpa0/ember-player/releases/latest). Go to **System Settings › Privacy & Security**, scroll down, and click **Open Anyway**.

## I can't find Ember

It has no Dock icon. Look in the menu bar at the top of the screen. If the menu bar is full, macOS can hide icons: quit another app that has one, then open Ember again from Applications.

## I hear nothing

1. Check that a song is playing in Music, and that its volume and your Mac's are up.
2. Click the output button in Ember, and check that **Play on** shows the right speakers.
3. Go to **System Settings › Privacy & Security › Screen & System Audio Recording**, and allow Ember. It listens to Music, but records and saves nothing.
4. Quit Ember and open it again.

## The song or its picture is missing

Go to **System Settings › Privacy & Security › Automation**, and allow Ember to control Music.

## A Dolby Atmos song plays in stereo

1. In Music, set **Settings › Playback › Dolby Atmos** to **Automatic**. With "Always On", Music can send a mix for headphones instead of 5.1.
2. In Ember's output settings, turn on **Real surround**. If it isn't there, run the installer again and keep the surround output selected.
3. Close other apps that play sound. While one plays, Ember changes to stereo so that you hear both. Surround returns a few seconds after it stops.
4. Check that the song really has Dolby Atmos: Music shows a badge on the album, and [Spatial Audio Finder](https://bendodson.com/projects/spatial-audio-finder/) can look it up.

## Other apps are silent while music plays

While a song plays in real surround, Music's silent surround output is your Mac's output. When another app starts to play, your own output comes back and the song goes on in stereo. To avoid the switch, turn off **Real surround**.

## My Mac's output is still "Ember"

It normally comes back a few seconds after you pause, and when you quit. After a crash, open Ember again, or choose your speakers in **System Settings › Sound**.

## Turning a speaker off changes nothing

If its edge is dashed, the song sends nothing to it right now. Otherwise the same sound may be in other speakers too: double-click one to hear exactly what it plays.

## A speaker alone is very quiet

That is how the song is mixed. Use **Boost**.

## It asks for permission again

macOS can do this after an update, because Ember isn't registered with Apple. Allow it again.
