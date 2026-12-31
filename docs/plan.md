# Plan

Bloodclack is a small open-source experiment, made for fun and to learn what Blood is good at. Nothing here is for sale.

## First experiment: the blind test

Three switch styles, each in a calculated and a recorded version:

| Style | What it should feel like |
|---|---|
| Creamy | Soft and smooth, little high-frequency noise |
| Deep thock | Low, short and full |
| Sharp click | Bright, with a clear click before the bottom-out |

The listener hears both versions without labels, matched in loudness, in random order. Record the choice for each pair.

| Result | Next step |
|---|---|
| Calculated sounds as good or better | Calculate every sound |
| Recordings sound better | Use licensed recordings; Blood changes material, tone and force live |

Sound comes before the window, the visualizer and every other feature. If neither version is satisfying, stop.

**Result, 30 December 2026:** the owner preferred the recording in all three pairs. Bloodclack uses licensed recordings, and Blood changes material, tone and force live.

## Second experiment: the engine against the recording

`scripts/blind-test.sh` builds a page with six blind pairs. Three play single presses cut from a recording against that recording. Three play the same presses reshaped by Blood. After Reveal, the page runs the engine live as you type.

| Result | Next step |
|---|---|
| Playback as good or better | Start the app |
| Playback loses | Improve the slicing first |
| A reshaped sound loses | Tune or drop that material |

## Releases

| First release | Later |
|---|---|
| About 12 switches and an editor | More switches from the community |
| Key down and key up sounds | Scroll and Enter sounds |
| Mouse clicks | A different switch for each key |
| Stereo placement | Typing totals, kept on the Mac |
| Tone and pitch pad | Combo counter |
| Small differences between presses | Notch visualizer |
| Moving key on screen | Mute during calls |
| Menu bar app with a shortcut | Head-tracked sound |
| Share a switch as text | Typing force, on MacBooks with a motion sensor |

Not planned: accounts, analytics, sound pack stores.

## Shape of the code

- **Sound engine:** pure Blood, no macOS calls, usable by other Blood projects.
- **App:** the window and controls, in Blood.
- **macOS bridge:** key and mouse events, sound output and the menu bar, as small as possible. Blood can refuse network calls in its own code but cannot check this part, so people review it by hand.

## Look

One key switch in a quiet window, with a single red accent. No dripping blood.

## Claims

Publish measured numbers only: key-to-sound delay, memory, processor use and app size, with the Mac and the method. Say "we could not find another one in Blood", not "the first".
