<div align="center">

<img src="docs/media/icon.png" width="128" alt="Bloodclack icon: a drop of blood on a black keycap">

# Bloodclack

**Mechanical keyboard sounds for your Mac. Every switch leaves its own bloodstain.**

Free, open source, and written in [Blood](https://blood-lang.org).

<img src="docs/media/demo.webp" width="860" alt="The Bloodclack window while someone types: a black key sinks, blood flies out, and the wave beats with each press">

[Watch it with sound](docs/media/demo.mp4)

</div>

Press a key in any app and hear a mechanical switch. The sounds are recordings of real keyboards. Make them darker, harder, lower or softer, and the next key plays your version.

## Blood types

<img src="docs/media/stains.png" alt="Five bloodstains: Creamy L−, Thock O−, Click C+, Tactile T− and Linear L+">

Nobody drew these. Each stain grows from its recording, as if the sound were a drop hitting a surface:

- **Shape:** low tones hang as thick lobes, high tones stand up as thin needles. The left half is key down, the right half is key up.
- **Colour:** dark sounds make dark blood, bright sounds make bright blood.
- **Type:** **L**inear, **T**actile or **C**licky, and **O** when nobody named the switch. **+** is bright, **−** is dark.

Turn a dial and the stain changes. Enough tone turns Thock from O− to O+.

## What you get

<img align="right" src="docs/media/panel.png" width="300" alt="The menu bar panel, with a list that sends the key sounds to wireless earbuds or to the Mac's speakers">

- Five switches, with small differences between presses
- Dials for tone, force and pitch, and a softer plastic
- Stereo: keys on the left sound from the left
- **Pick where the keys play.** Wireless earphones make them late, so send the keys to your Mac's speakers and keep your music in your ears.
- Mouse clicks, if you want them
- A shortcut that turns the sound on and off
- Sharing: your sound is a line of text, such as `bloodclack thock soft tone-30`

<br clear="both">

## Install

This is a fun project, so building it yourself is the better way in. An app that asks to see your keys should be one you can check.

### Build it

You need a Mac with Apple silicon, Xcode's command line tools, `ffmpeg`, and the [Blood](https://blood-lang.org) version named in [`package.blood`](package.blood).

```sh
git clone https://github.com/amitray007/bloodclack.git
cd bloodclack
sh scripts/app.sh
```

This puts Bloodclack in `/Applications`. Open it and allow Input Monitoring. To update, quit the app, pull, and run the script again.

### Or just try it

1. Get the `.dmg` from the [latest release](https://github.com/amitray007/bloodclack/releases/latest) and drag Bloodclack to Applications. It needs Apple silicon and macOS 15 or later.
2. Open it. macOS blocks it, because Apple has not checked this app. Click **Done**.
3. Go to System Settings > Privacy & Security, scroll down, and click **Open Anyway**.
4. Allow Input Monitoring.

**No sound after an update?** Remove Bloodclack from the Input Monitoring list with the minus button, then add it again.

So far it is tested on one Mac, an M1 Pro with macOS 27.3. [Tell me](https://github.com/amitray007/bloodclack/issues) if yours has trouble.

## Privacy

Input Monitoring lets an app see every key, so here is what this one does:

- It turns a key into "down or up" and a left-right position, plays it, and forgets it.
- It never stores or sends what you type. The only key it saves is your shortcut, and it has no network code.
- You can check. All the code that sees what you type in other apps is in [`bridge/bridge.m`](bridge/bridge.m).

## Help out

**Record your switch.** That is the most useful thing you can send, and [this form](https://github.com/amitray007/bloodclack/issues/new?template=recording.yml) asks for all it needs.

For code, run `blood check && blood lint && blood test` before you open a pull request. The [plan](docs/plan.md) has the design and the blind tests behind it, and the [research](docs/research.md) has the measurements.

## Credits

Recordings by zrrion, aliyahb, el_boss and eclectic-kitty on Freesound, all CC0 ([sources](recordings/SOURCES.md)). Code under the [MIT licence](LICENSE).
