# Research

Checked on 30 December 2026. Prices and features change, so check again before quoting them.

## Keeby

[Keeby](https://getkeeby.com) is a paid keyboard sound app for Mac and Windows. Its [App Store page](https://apps.apple.com/us/app/keeby/id6760791739?mt=12) lists:

- 52 sounds: recorded switches, plus gamepads, toggles, gadgets and arcade buttons
- Stereo placement for each key, wider or narrower on headphones
- A pad for tone (thock to clack) and pitch (deep to sharp)
- Mouse clicks, Enter sounds, and separate volumes
- A notch visualizer, a combo counter and typing totals
- A claimed response time under 3 ms

Its site says "Real recordings, not synthesized."

## What people say

There are few public reviews, so this is a hint and not proof.

- Creamy switches get named as favourites.
- One reviewer likes that every click sounds unique.
- One reviewer went back to Klack because it felt more premium, and liked its scroll sound.
- Bluetooth headphones add a delay that an app cannot remove. [Thock](https://thockapp.com/docs/1.23.0/faq) says so in its FAQ.

## Other apps

A [comparison by the makers of Keyslam](https://keyslam.com/compare/) covers 18 Mac apps. According to that page, three of them change the sound with typing force by reading the MacBook motion sensor.

Calculated key sounds already exist. [Clakka](https://github.com/maty-millien/Clakka) uses a physical model in Rust, [Clackzz](https://github.com/anthonyvimercati/Clackzz) synthesizes its sounds, and [Thockyard](https://github.com/nirajkhetre/thockyard) has 31 synthesized switches. Listen to all three before building.

## Blood

- We found no keyboard sound app in the [Blood Directory](https://blood.directory) or on GitHub.
- Blood has an [audio package](https://github.com/anomalyco/blood/tree/dev/pkg/audio) with filters, modal resonators and stereo tools.
- Blood is pre-alpha and promises no compatibility before 1.0. Pin the compiler version.
- We found no menu bar support in Blood's Mac window code. [BloodStats](https://github.com/kaushik-3009/bloodstats) uses an Objective-C bridge for it.

## Open questions

- Which recordings can we use, and under which licence?
- How long is the full delay from key press to sound? On built-in speakers the sound path takes about 21 ms: 1.3 ms on average until the sound thread takes a press (400 presses, worst 8.8 ms), plus 20 ms of buffer and latency that macOS reports for the device. The first press after 20 idle seconds takes about 50 ms more, because the output has to start. Portronics Twins S13 earbuds over Bluetooth report 336 ms. Measured on 31 December 2026 on a MacBook Pro (M1 Pro) with macOS 27.3. The time macOS needs to deliver a key is not in these numbers, and no microphone has checked them. An earlier version said 7 ms, because it left out the 14 ms that macOS reports for the speakers' audio stream.
- Does macOS keep the Input Monitoring permission after an update when the app has no paid Apple signature?
