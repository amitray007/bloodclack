# Bloodclack

Mechanical keyboard sounds for your Mac, written in [Blood](https://blood-lang.org).

**Status: there is no app yet.** The first experiment is a blind listening test: three switch styles, each in a calculated and a recorded version, matched in loudness.

To build the test page, install the Blood compiler that `package.blood` pins and `ffmpeg`, then run `scripts/blind-test.sh` and open `build/blind-test/index.html`. The recordings and their licences are listed in [recordings/SOURCES.md](recordings/SOURCES.md).

## The idea

Most keyboard sound apps play recordings. Bloodclack will try to calculate each sound from the parts of a switch: spring, stem, case and plate. Change a part and the sound changes with it. A switch is then only a few numbers, so you can share yours as a line of text.

Calculated sounds may turn out worse than recordings. If they do, Bloodclack will use openly licensed recordings and let Blood reshape them live. The [listening test](docs/plan.md#first-experiment-the-blind-test) decides.

## Planned for the first release

- About 12 switches and an editor for your own
- Separate sounds for key down and key up
- Mouse clicks
- Stereo placement, so keys on the left sound from the left
- Tone and pitch control, with small differences between presses
- A key on screen that moves as you type
- A menu bar app with an on/off shortcut

## Privacy

macOS asks for Input Monitoring permission before any app can notice your keys. Bloodclack will not store what you type, collect analytics or use the internet.

## Contributing

Ideas and switch recordings you made yourself are welcome in the issues. Say which switch, keyboard and microphone you used, and which licence you choose.

## Licence

[MIT](LICENSE)
