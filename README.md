# Bloodclack

Mechanical keyboard sounds for your Mac, written in [Blood](https://blood-lang.org).

**Status: there is no app yet.** The sound engine works, and a local test page plays it. The page has four blind pairs, each a recording against the engine. After you pick, you can type and change the material, tone, force and pitch live.

To build the page, install the Blood compiler that `package.blood` pins, `ffmpeg` and `wasm-ld` (from `lld` or a Rust toolchain). Run `scripts/blind-test.sh`, then open `build/blind-test/index.html`. The recordings and their licences are listed in [recordings/SOURCES.md](recordings/SOURCES.md).

## The idea

Bloodclack cuts openly licensed recordings into single key presses, and Blood reshapes each press as you type. Soften the plastic, darken the tone or press harder, and the sound changes with it. A switch is then a recording and a few numbers, so you can share your settings as a line of text.

The first version calculated every sound from the parts of a switch. In a [blind test](docs/plan.md#first-experiment-the-blind-test), recordings won all three pairs, so the calculated sounds are gone.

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
