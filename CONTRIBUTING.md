# Contributing to Ember

Thank you for wanting to help. You don't need to write code: a clear report about one song that sounds wrong is just as useful.

## Report a problem or suggest something

- **Something is broken, or a song sounds wrong:** [open an issue](https://github.com/arjunpa0/ember-player/issues/new/choose) and fill in the form.
- **You have an idea:** use the idea form there.
- **You have a question:** ask in [Discussions](https://github.com/arjunpa0/ember-player/discussions). [Troubleshooting](docs/TROUBLESHOOTING.md) may already have the answer.

Please search first, in case someone has already asked.

## Change the code

For anything larger than a small fix, open an issue before you start, so we can agree on it.

You need a Mac with macOS 15 or later, and Xcode 26 or later.

1. Fork the repository and make a branch from `main`. Work on playing your own files happens on the [`local-files` branch](https://github.com/arjunpa0/ember-player/tree/local-files), so start from there for that.
2. Run the tests. They need no speakers, no permissions and no Music app:

   ```bash
   ./test.sh
   ```

3. Try the player with made-up music, without any sound:

   ```bash
   swift run Ember --demo
   ```

4. To hear it for real, build the app into `dist/`:

   ```bash
   ./build.sh
   ```

   Real 5.1 also needs the surround output from the [installer](https://github.com/arjunpa0/ember-player/releases/latest). macOS may ask for permissions again after each build.

[How Ember is built](docs/ARCHITECTURE.md) explains the parts, and where to change what.

## What a good change looks like

- **It does one thing.** Two fixes are two pull requests.
- **It is honest about the sound.** Stereo spread over more speakers is "Simulated", never "surround".
- **It never surprises the ears.** No sudden loudness, and the Mac's own output always comes back.
- **It has a test,** if it changes how Ember behaves.
- **It reads like the code around it.** Plain Swift, short comments that say why, and no new packages unless we agreed on one.
- **It keeps the docs true.** Update the README and `docs/` if they no longer match.

In the pull request, say what changed, why, and how you checked it. Mention the speakers or headphones you listened on. For a change to how it looks, add a picture from before and after.

## License

Ember is under the [MIT license](LICENSE), and your contribution will be too. Only send work that you may share this way, and no music you don't own.
