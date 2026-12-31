<div align="center">

<img src="docs/media/icon.png" width="128" alt="Bloodclack icon: a drop of blood on a black keycap">

# Bloodclack

**Mechanical keyboard sounds for your Mac. Every switch leaves its own bloodstain.**

Free, open source, and written in [Blood](https://blood-lang.org).

<img src="docs/media/demo.webp" width="860" alt="The Bloodclack window while someone types: a black key sinks, blood flies out, and the wave beats with each press">

[Watch it with sound](docs/media/demo.mp4)

</div>

Bloodclack plays a mechanical switch each time you press a key, in any app. The sounds are cut from openly licensed recordings of real keyboards. You can then darken them, hit harder, change the pitch or soften the plastic, and hear the change on the next key.

**It is early.** There are five switches and no signed download yet, so you [build it yourself](#install).

## Blood types

<img src="docs/media/stains.png" alt="Five bloodstains: Creamy L−, Thock O−, Click C+, Tactile T− and Linear L+">

Nobody drew these. Bloodclack measures the recorded presses and grows each stain from what it hears, as if the sound were one drop that hits a surface:

- Low tones hang from the bottom as thick lobes. High tones stand on top as thin needles.
- The left half is the key going down. The right half is the key coming up.
- Dark sounds make dark blood. Bright sounds make bright blood.

The letter is the kind of switch: **L**inear, **T**actile or **C**licky. It is **O** when the person who made the recording did not name one. The sign is + when the middle of the sound's energy lies above 1,500 Hz, and − when it lies below.

Turn a dial and the stain changes too. Enough tone turns an O− into an O+.

## What it does

- Five switches, with separate sounds for key down and key up, and small differences between presses
- Dials for tone, force and pitch, and a softer plastic
- Stereo, so keys on the left sound from the left
- Mouse clicks, softer than a key, if you want them
- A shortcut that switches the sound from any app
- A menu bar panel for the switch, the volume and the mouse
- Sharing: your sound is a line of text, such as `bloodclack thock soft tone-30 force+60`

<img src="docs/media/panel.png" width="330" alt="The menu bar panel with five switches, a volume tube and two toggles">

## Install

You need a Mac with Apple silicon, Xcode's command line tools, `ffmpeg`, and the [Blood](https://blood-lang.org) compiler in the version that [`package.blood`](package.blood) pins.

```sh
git clone https://github.com/amitray007/bloodclack.git
cd bloodclack
sh scripts/app.sh
```

This builds the app and puts it in `/Applications`, where it replaces an older copy. Open it and allow Input Monitoring when it asks. To update, quit Bloodclack and run the script again.

macOS can forget the permission after a new build, because the app has no paid Apple signature. If the app stays silent although it is switched on in the list, remove it there with the minus button and add it again.

It is built and tested on one Mac: a MacBook Pro (M1 Pro) with macOS 27.3. If it fails on yours, please [open an issue](https://github.com/amitray007/bloodclack/issues).

Bluetooth headphones add a delay that no app can remove. Use speakers or wired headphones to judge the timing.

## Privacy

macOS asks for Input Monitoring before any app can notice your keys, so you should know what this one does with them.

- A key becomes "down or up" and a left-right position. Then it is gone.
- Bloodclack never stores what you type, and it has no network code.
- The one key it saves is the shortcut you pick.
- It reads the clipboard only when you click Paste.
- macOS hides password fields from it, so those stay silent.

All the code that sees what you type in other apps is in one file you can read: [`bridge/bridge.m`](bridge/bridge.m).

## How it works

The first version had no recordings. It calculated each sound from the spring, stem, case and plate. In a blind test, the recordings won all three pairs, so the calculated sounds are gone. The [plan](docs/plan.md) keeps the tests and their results.

Now Blood cuts each recording into single presses, reshapes 16 downs and 16 ups for your settings, and hands them to a small Objective-C bridge. When you press a key, the bridge has nothing left to calculate. Once macOS hands over the key, the sound leaves the built-in speakers of the Mac above about 7 ms later. The first press after 20 quiet seconds takes about 57 ms, because the output has to start. See [how that was measured](docs/research.md#open-questions).

| Folder | What is in it |
|---|---|
| [`engine/`](engine) | Cuts, reshapes and measures presses. No macOS, file or network calls. |
| [`paint/`](paint) | Paints the blood: shapes that melt into each other, with light and shadow. |
| [`app/`](app) | The window and the menu bar panel. |
| [`bridge/`](bridge) | The only native code: keys, mouse, sound output and the menu bar. |
| [`library/`](library) | The switches and where they came from. |
| [`design/`](design) | The screens as an [Elyx](https://elyx.design) project. |

To check a change, run `blood check && blood lint && blood test`. To see every state of the window without opening it, run `sh scripts/shots.sh`.

## Contributing

The most useful thing you can send is a recording of your own switch. [This form](https://github.com/amitray007/bloodclack/issues/new?template=recording.yml) asks for the switch, the keyboard, the microphone and the licence. About 12 switches are planned for the first release.

## Credits

The recordings are by zrrion, aliyahb, el_boss and eclectic-kitty on Freesound, who released them under CC0. [`recordings/SOURCES.md`](recordings/SOURCES.md) links to each one.

The code is under the [MIT licence](LICENSE).
