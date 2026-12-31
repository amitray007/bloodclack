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

`scripts/blind-test.sh` builds the page. The judged version had six blind pairs: three played single presses cut from a recording against that recording, and three played the same presses reshaped by Blood. After Reveal, the page runs the engine live as you type.

| Result | Next step |
|---|---|
| Playback as good or better | Start the app |
| Playback loses | Improve the slicing first |
| A reshaped sound loses | Tune or drop that material |

**Result, 31 December 2026:** Blood was as good or better in all three playback pairs, so the app starts. Among the reshaped pairs, soft plastic on creamy held up. Brass on deep thock and aluminium on sharp click lost, so both metals are dropped. One pair was marked as not good enough; the result does not say which.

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

Black plastic and wet blood. Blood is the only accent, and it marks what is live: the sound, a level, a changed dial. Text and controls stay clear of it. The colours of switch stems are the exception, because they are facts about the switch.

- **Logo:** a drop of blood with the cross of a switch stem pressed through it, as under a keycap. The cross is also the blood donor's sign. The app icon sets it in one black keycap, and the menu bar shows it in one colour: full when the sound is on, an outline when it is off.
- **Stage:** one black key with blood on it is the star. The strand on its left is the sound of the press, the strand on its right the sound of the release. Each swings as far as the sound is loud, and follows the controls.
- **Identity:** each switch leaves its own stain, as if its sound were one drop that hits a surface. Nobody draws it: the engine measures the recorded presses and `paint/stain.blood` grows the shape. Low tones hang from the bottom as thick lobes, high tones stand on top as needles. The press shapes the left half and the release the right half. A dark sound is dark blood, a bright one is bright, and a long ring runs further down. The stain on the key follows the dials.
- **Blood type:** L, T or C for a linear, tactile or clicky switch, and O when the author names none. The sign is + when the measured middle of the sound is above 1,500 Hz.
- **Sidebar:** the switches, each with its stain as recorded, its type, its real stem colour and what the author says was recorded.
- **Dials and tubes:** a dial's channel fills with blood from the recording's own value to the hand. Volume and stereo width are glass tubes.
- **Menu bar panel:** a click on the drop opens it, a click elsewhere closes it, and a right click gives the plain menu. It holds the everyday controls; the dials stay in the window.
- **Output:** the keys can play on another device than the rest of the Mac. The list shows each device's delay, and a late one is marked in red.
- **Sound off:** the blood dries.
- **Motion:** the key moves at once, because it follows a finger. Drops fly out from under it and the strands swell, then both settle.

`paint/` draws the blood in code, so there are no outside images to license. `design/` is an Elyx project: new screens are drawn there and accepted before they are built. Its pictures come from `paint/`.

## Claims

Publish measured numbers only: key-to-sound delay, memory, processor use and app size, with the Mac and the method. Say "we could not find another one in Blood", not "the first".
