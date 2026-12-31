# Auto bike detection

The app looks at a game picture now and then to tell whether the character is on a bike, on foot or in a car, and changes what pedalling and leaning do. This note says how and why.

## Decision

Three signals work together:

1. **Triangle.** In a vehicle it always gets off, so the app switches to walking at once. This matters because R2 fires a gun on foot.
2. **Pictures, compared with ones you taught it.** Every 1.5 seconds Apple's Vision framework turns the middle of one picture into a *feature print*, 768 numbers that are similar for similar pictures. It also looks for a person in the middle.
3. **Patience.** Three confident looks in a row have to agree. After Triangle on foot one is enough, because getting on something is likely then.

You can always choose by hand.

## What was compared

The candidates ran on 79 GTA 6 screenshots from public player guides: 10 on two-wheelers and a quad, 15 in cars, 44 on foot and 10 of menus and maps. Many of those on foot stand right next to a vehicle, which is the hard case. None of these pictures are part of the app.

"Balanced" is the share of right answers, averaged over the three scenes, so that the many pictures on foot do not hide the others. Times are for a 1920 x 1080 picture on an Apple M6.

| Candidate | Balanced | Time | Processor |
| --- | --- | --- | --- |
| Colours of a 16 x 9 thumbnail, nearest pictures | 0.52 | under 1 ms | under 1 ms |
| Apple's ready-made labels (`VNClassifyImageRequest`) | 0.66 | 13.7 ms | 9.6 ms |
| Feature print of the whole picture, nearest pictures | 0.88 | 7.7 ms | 3.5 ms |
| Feature print of the middle, nearest pictures | 0.86 | 6.8 ms | 3.2 ms |

In these rows, each picture was compared with all the others. Somebody playing teaches far fewer, so the next table draws 5 pictures of each scene at random and tries the rest, many times over:

| With 5 taught pictures of each scene | Balanced |
| --- | --- |
| Print of the middle, average of each scene | 0.81 |
| Print of the whole picture, average of each scene | 0.83 |
| Both prints together, average of each scene | 0.83 |
| Both prints together, logistic regression | 0.83 |
| **Print of the middle and a person detector** | **0.88** |

The last one is what the app does. The person detector helps most on foot: a person taller than 40 % of the picture stood in the middle of 39 of the 44 pictures on foot and of none of the 15 in cars.

The app only counts a look when the best scene is well ahead of the second. With 3 to 8 taught pictures of each scene, that was so for 50 to 61 % of the looks, and 95 to 96 % of those were right. None of the menus and maps ever counted. The two limits and the weight of the person detector were chosen on these same 79 pictures.

## Why not the others

- **Reading the HUD.** GTA 6 has [no speedometer](https://gtaplaybook.com/gta6/answers/speedometer/), and players can switch off or resize [the minimap and the vehicle's name](https://allthings.how/gta-6-hud-settings-minimap-street-names/). Whatever is left looks the same on foot and on a bike.
- **A trained Core ML model.** Create ML's image classifier is a small classifier on top of the same kind of feature print. It would need a large set of labelled pictures, and with few pictures the logistic regression above was no better than the average.
- **Rumble.** The PS5 sends the controller's vibration as a sound-like signal. It says that something shakes, not what, and depends on the game's vibration setting.
- **Cadence.** It says what you do, not where the character is.
- **Triangle alone.** On foot it also opens doors and picks things up, so the app would soon be wrong. It is only used alone until two scenes have been taught, and then only gets off a bike or car that has been pedalled for 2 seconds. So getting on at the start does not count as getting off, and neither does the voice command that picks up the bike.

## Cost

| | |
| --- | --- |
| Each look: print and person detector | 17.9 ms on a background queue, 11.8 ms of processor time |
| First look, which loads the models | 0.13 s |
| Whole app, playing 1080p at 60 frames per second | 18.3 % of one core without, 19.2 % with it |
| Switched off, for each game picture | 4 ns |

- The shim takes the decoder's own pixel buffer. Nothing is copied, and the screen is not recorded.
- Shrinking the picture to 224 lines first made it slower, 8.7 instead of 6.8 ms, because Vision scales it on the graphics chip anyway.
- Looks run at low priority, one at a time. If one is still running, the next is skipped.
- Nothing is looked at when the feature is off, a scene is chosen by hand, or fewer than two scenes have been taught.

`scripts/check-scene.sh` measures the cost of a look on your Mac.

## Where it is

| File | Job |
| --- | --- |
| `packages/mac/shim/scene.m` | Feature print and person detector |
| `packages/ride/scene.blood` | Lessons, comparing, the state over time, and walking |
| `packages/app/scene_view.blood` | The Experimental page and the display over the game |

What you teach is kept in `~/Library/Application Support/LeonidaRyder/scenes.json`: up to 24 prints of each scene, one byte for each number. The pictures themselves are not saved.
