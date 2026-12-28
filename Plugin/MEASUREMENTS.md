# How the controls of an iPhone move

What the switch, the slider and the buttons do under a finger, measured to be written again in `Plugin/Sources`. What to do with it is in `PLAN.md`, section 4.9.

Measured on 2026-12-28, in the simulator of an iPhone 18 Pro with iOS 27.3, light theme, by a small app of our own that wrote the place, the size and the opacity of what is on the screen at each frame (60 per second). The springs were then looked for by calculation; "gap" is how far the found spring is from what was seen, on average. Sizes are in points, times in seconds unless said otherwise.

A spring is given as `response / damping`, as in SwiftUI's `spring(response:dampingFraction:)`.

## The switch

At rest: 63 × 28, a white thumb of 37 × 24, its center 20.5 from the edge.

| What moves | From → to | Spring | Gap |
| --- | --- | --- | --- |
| The thumb grows, finger down | 37 × 24 → 58 × 38.33 | 0.27 / 0.62, already moving at the start (17 times the way per second) | 0.02 |
| It shrinks, finger up | 58 → 37 | 0.5 / 0.70 | 0.03 |
| It goes to the other side | 22 points | 0.3 / 1 | 0.04 |
| It follows the finger | | 0.27 / 1.1 | 0.12 |
| Its white gives way to the glass | 1 → 0 | the one of the size | |
| The green arrives | | 0.68 / 1 | exact |
| The green leaves | | 0.4 / 1 | exact |

- The green does not fade in: a wide picture, half gray and half green, slides behind the shape of the switch.
- Past the end, the thumb resists: with the finger 100 points away, it goes about 10 points too far.
- The value changes when the finger leaves, not before, even when the thumb has already changed side.
- A quick tap still shows the glass: the thumb starts to shrink 0.27 s after the finger came down, at the earliest.
- The thumb stretches with its speed: wider by up to 4 %, lower by as much, then the opposite when it stops. It is a spring of 0.61 / 0.58, pulled by the change of speed.

## The slider

At rest: a bar 6 high, a thumb of 37 × 24. The thumb goes from 18.5 to the width less 18.5.

| What moves | From → to | Spring | Gap |
| --- | --- | --- | --- |
| The thumb grows | 37 × 24 → 57.35 × 37.2 | 0.27 / 0.62, already moving, as the switch | 0.005 |
| It shrinks | 57.35 → 37 | 0.5 / 0.70 | 0.04 |

- The thumb follows the finger without any delay. The first 10 points are not counted; then the value changes by the way of the finger divided by the **whole width**, so the thumb goes a little slower than the finger (263 for 300).
- A finger that starts away from the thumb, or taps the bar, changes nothing.
- It goes on when the finger leaves with some speed: about 0.08 s of that speed, slowing down with a time constant between 0.09 and 0.10 s. The value changes until it stops. A finger that had stopped stops it at once.
- Past the end, the thumb goes up to 9 points too far, and pulls the bar: 6 points longer, and 3.2 high instead of 6. Everything comes back when the finger leaves.
- The thumb stretches more than the one of the switch: up to 9 %.

## The buttons

| Style | Finger down, at once | Ours today |
| --- | --- | --- |
| `.bordered` | text at 0.75, background from 0.16 to 0.12 | all at 0.7 |
| `.borderedProminent` | 0.75 | 0.7 |
| `.plain` | 0.75 | 0.5 |
| `.borderless` | **0.2** | 0.5 |

They all come back with 0.54 / 0.88 (gap: 0.003 of the opacity at most).

`.glass`, `.glassProminent` and `glassEffect(.regular.interactive())`:

- The button gets **16 points wider**, whatever its size, and higher in the same proportion: 66 × 34.33 → 82 × 42.66, 294 × 34.33 → 310 × 36.2, a circle of 36 → 52.
- The spring depends on the size:

| | Finger down | Finger up |
| --- | --- | --- |
| Small (36 to 85 wide) | 0.25 / 0.64 | 0.40 / 0.38: it swings three times |
| Wide (148 and 294) | 0.30 / 0.64 | 0.35 / 0.6 |

- A white light appears under the finger, 51.5 wide, in 0.1 s (0.10 / 1), weaker on a prominent one (0.3). When the finger leaves, it gets four times larger while it fades (0.5 / 1).
- A finger that goes away pulls the button after it, a little: 100 points below, it gets 1.6 higher and 2.7 narrower. 150 points to the right, 3.9 wider, its center 3.9 further. The action still happened with the finger 66 points out of the button.

## The glass

Two kinds, very different in what they cost.

**The thumb of a switch or a slider is a clear lens: no blur at all.** What is behind is sharp, **smaller** (in the middle, black and white lines 12 dots apart are 10.5 apart, and the switch, 28 high, is 21.7 high), and bent near the edge. With `h` its height: bent over 0.18 `h`, by 0.3 `h` at most. A dark ring of 0.15 surrounds it, 4 wide, blurred by 3, 8 points lower. A thin light follows its edge.

**The glass of a button blurs.** With `h` its height, whatever its width:

| | Light | Dark |
| --- | --- | --- |
| Blur of the inside | 8, half of it, then made lighter (0.9) | 8, half of it, then made darker (0.9) |
| Blur along the edge | 5 | the same |
| Bent near the edge | over 0.25 `h`, by 0.5 `h` | the same |
| Reflection of what is around | over 16, by 16, at 0.6 | the same |
| White, black and saturation of what is behind | 1.03, 0.4, 1.2 | 1.125, 0.125, 1.3 |
| Shadow | 0.04, blurred by 4, 8 lower | the same |
| Ring | 0.06, 4 wide, blurred by 5, 8 lower | the same |
| Light on the edge | 0.4, 0.53 wide | the same, on a shorter part of the edge |

The numbers are Apple's settings, read as they are. What each one does was understood from its name: how they are mixed is not known, and has to be found by comparing pictures.

## Before Liquid Glass

The design of iOS 18. The movements were read on iOS 27, which still draws it for an app built with the tools of that time; the pages and the colors, on the simulator of an iPhone 16 Plus with iOS 18.6. An iOS 27 in disguise is not enough: it keeps the colors of today.

**The switch**: 51 × 31, a round white thumb. All its springs are exact, read as they are.

| What moves | From → to | Spring |
| --- | --- | --- |
| The thumb gets wider, finger down | 7 more, towards the middle | width 0.35 / 0.87, place 0.3 / 0.75 |
| It goes to the other side and gets round again | 20 points | 0.3 / 0.75 |
| The green arrives | | 0.68 / 1 |
| The green leaves | | 0.4 / 1 |
| The gray inside | | faded in 0.2 s |

A finger that slides changes the side at the release only.

**The slider**: a bar 4 high, a round thumb of 31 that never changes, follows the finger exactly from the first point, and stops with it.

**The colors** of the system. Green, pink and gray are the same, and yellow in the light:

| | Light: iOS 18, iOS 27 | Dark: iOS 18, iOS 27 |
| --- | --- | --- |
| Blue | `007AFF`, `0088FF` | `0A84FF`, `0091FF` |
| Red | `FF3B30`, `FF383C` | `FF453A`, `FF4245` |
| Orange | `FF9500`, `FF8D28` | `FF9F0A`, `FF9230` |
| Yellow | `FFCC00` | `FFD60A`, `FFD600` |
| Purple | `AF52DE`, `CB30E0` | `BF5AF2`, `DB34F2` |
| Brown | `A2845E`, `AC7F5E` | `AC8E68`, `B78A66` |
| Mint | `00C7BE`, `00C8B3` | `63E6E2`, `00DAC3` |
| Teal | `30B0C7`, `00C3D0` | `40C8E0`, `00D2E0` |
| Cyan | `32ADE6`, `00C0E8` | `64D2FF`, `3CD3FE` |
| Indigo | `5856D6`, `6155F5` | `5E5CE6`, `6D7CFF` |

They were asked of each system (`Color.resolve`), not read in pictures. Salangane does not have the last four yet.

**The grays** of the controls, read in pictures. A color, then its opacity in the light and in the dark:

| | iOS 18 | iOS 27 |
| --- | --- | --- |
| Behind a switch that is off | `787880`, 0.16, 0.32 | `3C3C43` 0.298, `EBEBF5` 0.298 |
| The bar of a slider | `787880`, 0.2, 0.36 | black 0.1, white 0.1 |
| Behind a stepper | `767680`, 0.12, 0.24 | `767680` 0.12, `787880` 0.15 |
| Between its signs | `787880`, 0.2, 0.36 | `3C3C43` 0.298, `EBEBF5` 0.298 |
| A sign that cannot be used | half of the color of the texts | `3C3C43` 0.298, `EBEBF5` 0.298 |
| A stepper that is off | the whole control at 0.5 | the signs turn gray, nothing fades |
| Between two rows | `3C3C43` 0.29, `545458` 0.6, a third of a point | `3C3C43` 0.12, `545458` 0.5, a whole point |

The others are the same: behind a bordered button, a tinted one (0.18, 0.2 for yellow; in the dark 0.25, 0.2 for red and pink) and the segments, the levels of the texts, the pages, the cards, and a sheet in the dark (`1C1C1E`).

**The pages**: apart from these colors, only seven screens of the gallery out of seventeen change.

| Screen | What changes |
| --- | --- |
| `controls`, `disabled` | switch, slider, stepper and segments, up to 7 points away |
| `buttons` | only the corners |
| `list`, `form` | what is in a row starts at 28 instead of 20; rows of text about 44 high instead of 52; smaller corners; headers in capitals; lines up to the right edge. Up to 67 points away |
| `bar`, `edge` | a lower title bar, so everything under it is higher; the corners and the rows of the list |

**The buttons**: corners of 7 instead of a capsule. Pressed, `.bordered` and `.borderless` do as in iOS 27, with the same numbers (0.75 and 0.2, back with 0.54 / 0.88).

## Not measured

- A real iPhone: 120 frames per second, and a finger that is never still.
- The switch and the slider in the dark, a control that is disabled, reduced motion, reduced transparency.
- The old look of `.borderedProminent` and `.plain` when pressed.
- `Stepper`, segments, menus, bars and sheets.
