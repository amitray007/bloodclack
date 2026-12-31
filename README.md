# Bloodclack

Mechanical keyboard sounds for your Mac, written in [Blood](https://blood-lang.org).

**Status: early.** There is a first Mac app with five switches. It has no signed download yet, so you build it yourself.

You need the Blood compiler that `package.blood` pins, `ffmpeg` and Xcode's command line tools. Run `scripts/app.sh`. It builds `dist/Bloodclack.app` and installs it in `/Applications`, where it replaces an older copy. macOS asks for Input Monitoring permission, and asks again after each rebuild. The recordings and their licences are listed in [recordings/SOURCES.md](recordings/SOURCES.md).

Bluetooth headphones add their own delay, which an app cannot remove. Use speakers or wired headphones to judge the timing.

## The idea

Bloodclack cuts openly licensed recordings into single key presses, and Blood reshapes each press as you type. Soften the plastic, darken the tone or press harder, and the sound changes with it. A switch is then a recording and a few numbers, so you can share your settings as a line of text.

The first version calculated every sound from the parts of a switch. In a [blind test](docs/plan.md#first-experiment-the-blind-test), recordings won all three pairs, so the calculated sounds are gone.

## What works

- Five switches: creamy, thock, click, tactile and linear
- Separate sounds for key down and key up, with small differences between presses
- Soft plastic, tone, force and pitch, changed live
- Stereo placement, so keys on the left sound from the left
- Mouse clicks, softer than a key, if you turn them on
- A shortcut that switches the sound from any app
- A bloodstain and a blood type for each switch, grown from its own recording
- A key on screen that moves as you type
- A menu bar panel with the switches, the volume, the sound and the mouse clicks
- Sharing a sound as a line of text, such as `bloodclack thock soft tone-30`

## Planned for the first release

- About 12 switches

## Privacy

macOS asks for Input Monitoring permission before any app can notice your keys. Bloodclack does not store what you type, collect analytics or use the internet. All the code that sees a key or a mouse button is in [bridge/bridge.m](bridge/bridge.m): it keeps only "down or up" and a left-right position. The one key it saves is the shortcut you pick. It reads the clipboard only when you click Paste. Password fields that block key access stay silent.

## Contributing

Ideas and switch recordings you made yourself are welcome in the issues. Say which switch, keyboard and microphone you used, and which licence you choose.

## Licence

[MIT](LICENSE)
