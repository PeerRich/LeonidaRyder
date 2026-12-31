# LeonidaRyder

LeonidaRyder lets you play GTA 6 from an indoor bike. It is our own PS5 Remote Play client for the Mac, written in [Blood](https://blood-lang.org).

You pedal a DH FitLife bike, and the app holds R2. Pedal fast, and it taps Cross to sprint. Lean, and the webcam turns that into the left stick. The game runs on your PS5; the Mac shows the picture and sends the controller input.

![The Ryde page with a simulated bike](docs/screenshots/ryde.png)

This is an unofficial project, not affiliated with Sony, Rockstar Games or DH FitLife.

## Run it

You need a Mac with Apple silicon. For real use you also need a PS5, a Bluetooth bike and a webcam. Without them you can try [Simulation mode](#simulation-mode).

### Download

1. Download `LeonidaRyder-macos-arm64.zip` from [Releases](https://github.com/PeerRich/LeonidaRyder/releases) and unzip it.
2. Move `LeonidaRyder.app` to Applications and open it.
3. The app is [not notarized](docs/signing.md), so macOS blocks it the first time. Go to **System Settings > Privacy & Security**, find the message about LeonidaRyder and click **Open Anyway**.

macOS asks for access to Bluetooth, the camera, the microphone, speech recognition and the local network when the app first uses each one.

### Build

You need the Xcode command line tools for `clang`.

```sh
scripts/bootstrap.sh   # installs Blood 0.0.28 into .toolchain/
scripts/build-app.sh   # builds LeonidaRyder.app
```

## Pair with a PS5

Turn on the PS5 and open **PS5** in LeonidaRyder. It takes you through three steps.

**1. Find your PS5.** The app searches your home network by itself. Click your PS5. If it does not show up, check that the Mac and the PS5 use the same Wi-Fi or router, and that LeonidaRyder is on under **System Settings > Privacy & Security > Local Network**. Under **Can't find it?** you can type its IP address.

![Step 1, with two pretend consoles](docs/screenshots/v002-step1-find.png)

**2. Sign in with PlayStation.** Your PS5 wants to know which account is connecting. The button opens Sony's own sign-in page. Use the account that is signed in on the PS5. The window closes by itself, and the app keeps only your account ID.

![Step 2](docs/screenshots/v002-step2-sign-in.png)

If that page does not work, there are two other ways:

- **Use your browser instead** opens the same page in your browser. At the end you copy the address of the empty page into the app.
- **Enter manually** takes the Account ID itself: 12 characters ending in `=`, or a long number. It is not your online ID, the name your friends see.

**3. Enter the PIN.** On the PS5, open **Settings > System > Remote Play > Link Device**. If it is grey, turn on **Enable Remote Play** first. Type the 8 digits while they are still on the TV, and click **Pair**.

![Step 3](docs/screenshots/v002-step3-pin.png)

Then click **Start Ryde**. From now on the app connects by itself when it opens; you can turn that off on the PS5 page. If your PS5 user has a login passcode, the app asks for it when the PS5 does.

**Wake** turns on a PS5 in rest mode if its rest mode settings allow that. It only works for the PS5 you have paired, because waking needs its key. Turn on a new one with its controller.

## Connect the bike

![The Bike page](docs/screenshots/bike.png)

1. Disconnect the bike from phones and tablets. Most bikes talk to one device at a time. Other apps on this Mac can stay connected.
2. Pedal a little to wake the bike.
3. Open **Bike**, click **Search**, then **Connect**. The app remembers the bike and reconnects to it, also while another app on this Mac is connected to it.

These Bluetooth services are supported:

| Service | UUID | Gives |
| --- | --- | --- |
| Fitness Machine (FTMS) | `0x1826` | Speed, cadence, power, distance |
| Cycling Speed and Cadence (CSC) | `0x1816` | Speed and cadence, computed from revolution counters |
| FitShow | `0xFFF0` | Speed, cadence, power, resistance, distance |
| Heart Rate | `0x180D` | Heart rate |

FitShow bikes answer only when asked, so the app sends two read-only questions in turn. It never sends control commands to the bike.

**If the bike is not found**, the Bike page says why:

- **Not allowed:** turn on LeonidaRyder in **System Settings > Privacy & Security > Bluetooth** and open the app again. From version 0.0.7 on, macOS keeps the permission when you update. If it lists LeonidaRyder twice, remove the older entry.
- **Turned off:** turn on Bluetooth in System Settings.
- **Can't be found:** pedal a little to wake the bike up, and disconnect it from phones and tablets.

The app writes its Bluetooth steps to this Mac's log, without names of devices or your ryde data:

```sh
log show --last 1h --predicate 'subsystem == "com.peerrich.LeonidaRyder"'
```

If the numbers stay at zero, open **Bluetooth debug**. It lists all devices, their services and characteristics, and the raw bytes as they arrive. You can read a value or listen to it there.

![The Bluetooth debug page](docs/screenshots/debug.png)

## Calibrate the lean

![The Lean page](docs/screenshots/lean.png)

1. Put the webcam in front of you with your head and both shoulders in view. If only your face is visible, the app uses its tilt and position instead, which is less exact.
2. Open **Lean** and click **Turn webcam on**.
3. Sit the way you Ryde, look at the screen and click **Calibrate Center**. Press G to do the same while playing.
4. Lean to both sides and watch the two bars: the detected lean, and the steering that results.

| Setting | Default | What it does |
| --- | --- | --- |
| Dead zone | 3° | Leans smaller than this do nothing |
| Lean for full steering | 20° | The lean that pushes the stick all the way |
| Sensitivity | 1 | Multiplies the lean |
| Curve | 1.3 | Higher is gentler near the middle |
| Smoothing | 90 ms | Higher is steadier but slower |
| Invert steering | off | Swaps left and right |

### The steering bar

![The steering bar over the game](docs/screenshots/v007-steering-bar.png)

While you play, a bar along the top edge of the game shows your lean, so you can balance without looking away. The dot follows your body.

- The white tick is the middle. It turns green while you are in the dead zone, the lighter band around it, where nothing steers.
- The two thin marks are full steering. Below the bar is what goes to the PS5, from -1 to 1.
- **U** hides or shows the bar, and so does the switch on the **Lean** page. It needs the webcam or the simulation.

If the camera loses you for 0.4 seconds, the stick returns to the centre. Camera pictures stay on the Mac and are never saved.

## Give the middle finger

![The middle finger settings on the Lean page](docs/screenshots/v003-gesture.png)

Raise your middle finger to the webcam, with the other fingers curled, and your character does the same. It is off at first. Turn it on under **Lean**, together with the webcam.

By default it presses **R1** for 0.6 seconds. GTA 6's own help page, *Taunting While Driving*, says ["Press R1 while in a vehicle to give the middle finger"](https://allthings.how/gta-6-middle-finger/).

- **Put your gun away first** with L1 (Q on the keyboard). With a gun out, R1 shoots. That is why the gesture is off at first.
- On foot, the game wants L2 held on a person and then R1. Choose both **L2** and **R1**; the app presses L2 a quarter of a second earlier.
- You can choose any buttons, how long to show the finger (0.3 seconds), how long the buttons stay down, and the pause before the next one (1.5 seconds). Lower your hand before you do it again.
- Press N while playing to do it without the webcam, also when the gesture is off.

Hold your hand upright, about shoulder height, with the back of it to the camera. A hand very close to the camera or far away is often missed. Leaning keeps working meanwhile.

## Voice controls

![The Voice controls page, with one command being edited](docs/screenshots/v004-voice.png)

Say "fuck off" and your character kicks. Say "pick up" and the bike is back on its wheels. Open **Voice controls**, turn on **Listen for commands** and allow the microphone and speech recognition when macOS asks. It is off at first.

The Mac's own speech model does the listening. It works offline, and no sound leaves your Mac. It needs the model for your language: if the page says it is missing, turn on **Dictation** under **System Settings > Keyboard** and add the language there. The app listens in English or German, one at a time.

| Say | Or, in German | Your character | Button |
| --- | --- | --- | --- |
| fuck off, piss off | verpiss dich, hau ab | Kicks while ryding | Square |
| pick up | aufheben, heb auf | Picks up the bike | Triangle |
| bunny hop, hop, jump | hüpfen, spring | Hops | Circle |
| get off | absteigen, steig ab | Gets off the bike | Triangle, held 0.6 s |
| horn, ring ring, honk | hupe, klingel | Rings the bell | L3 |
| look back, behind me | schau zurück, hinter mir | Looks behind | R3, held 1.5 s |
| flip off, middle finger | mittelfinger, stinkefinger | Gives the middle finger | R1, held 0.6 s |
| wave, hey, hello | hallo, winken | Greets somebody | L2 + Cross, held 0.6 s |
| holster, gun away | waffe weg | Puts the gun away | L1 |
| duck, crouch, duck down | ducken | Crouches, on foot | Circle |
| map, open map | karte | Opens the map | Touchpad |
| phone, my phone | telefon | Takes out the phone | Up |
| photo, selfie, screenshot | foto | The PS5 takes a screenshot | Create, held 1 s |
| pause, menu | menü | Pauses | Options |

These are the things that pedalling and leaning cannot do. The buttons are best guesses for GTA 6's Default control scheme, from [this bicycle table](https://gtabest.com/gta-6/controls/bicycle) and [this list](https://gtaplaybook.com/gta6/answers/controls/). Some share a button because the game decides by the situation: Triangle picks up a bike when you stand next to it and gets off when you sit on it, and Circle hops on a bike and crouches on foot. "Flip off" needs the gun put away, so say "holster" first.

**Make your own.** Click **Add a command**, type what you want to say, with commas between alternatives, and choose one or more buttons. They can be tapped, held or tapped quickly. **Test** presses them right away. You can edit, switch off or delete every command, and **Reset to defaults** brings the list above back.

- Two or three words are understood more reliably than a single short one: "duck down" rather than "duck".
- Small mistakes are forgiven, and one command counts once. The same command counts again after 1.2 seconds, which you can change.
- Wear headphones. Over speakers, people in the game can say your commands too.
- Voice adds to the bike, the lean, the keyboard and a controller. The last command shows on top of the game for a moment.

## Experimental: auto bike detection

![The Experimental page](docs/screenshots/v005-autodetect.png)

The app can notice when your character gets off the bike or into a car, and change what pedalling does. Turn on **Auto bike detection** under **Experimental**. It is off at first.

| Your character is | Pedalling | Leaning |
| --- | --- | --- |
| On the bike | R2, and Cross to sprint | Steers |
| On foot | Walks, runs and sprints: left stick and L3 | Turns the camera, or steps sideways if you prefer |
| In a car | R2 | Steers |

**Teach it your game.** While you ryde, press **1** when you are on the bike, **2** on foot and **3** in a car, or click the buttons over the game. Each time it learns from 5 pictures. Do that a few times: by day and night, in different places, and on foot next to a parked bike or car. Until it knows two of them, it goes by the Triangle button alone, and the display says so. Triangle then gets off a bike you have been pedalling, and back on. If that goes wrong, press **Y** and choose by hand.

- The display over the game shows where it thinks you are, and how sure it is.
- **Y** switches between automatic, bike, on foot and car. The same choice is on the page.
- It looks at the game every 1.5 seconds, and three looks have to agree. You can change both. Getting off with Triangle counts at once.
- Voice commands work everywhere, so "pick up" still picks up the bike.
- It adds about 1 % of one processor core. Pictures stay on your Mac and are not saved.

[How it works and what was compared](docs/auto-detection.md)

## GTA 6 controls and tuning

![The Tuning page](docs/screenshots/tuning.png)

| You do | The PS5 gets |
| --- | --- |
| Pedal | R2, stronger the faster you pedal |
| Pedal fast | R2 plus repeated Cross taps |
| Lean | Left stick X |
| Raise your middle finger, if turned on | R1 |
| Say a [voice command](#voice-controls), if turned on | Its button |
| Stop pedalling | R2 released; optionally L2 for a moment |

### Pedalling backwards

**The app cannot tell that you pedal backwards, because the bike does not say so.** The Bluetooth data has no direction:

| Bike sends | Direction? |
| --- | --- |
| FTMS Indoor Bike Data (`0x2AD2`) | No. [Speed and cadence are unsigned numbers](https://bitbucket.org/bluetooth-SIG/public/src/main/gss/org.bluetooth.characteristic.indoor_bike_data.yaml), and no flag stands for direction. The same standard does have a "Movement Direction" flag, but [only for cross trainers](https://bitbucket.org/bluetooth-SIG/public/src/main/gss/org.bluetooth.characteristic.cross_trainer_data.yaml) |
| FitShow (`0xFFF0`) | None that we know of. Speed and cadence are unsigned in the frames this app reads. FitShow has not published the format |
| CSC (`0x2A5B`), pedals | No. The counter only counts turns |
| CSC (`0x2A5B`), wheel | Rarely. The [standard](https://www.bluetooth.com/wp-content/uploads/Files/Specification/HTML/CSCS_v1.0/out/en/index-en.html) lets the counter go down "if the bicycle is rolled in reverse", but does not require it. We know of no exercise bike that does. The app treats it as standing still |

Backward turns probably either count like forward ones or not at all, depending on the sensor in the bike. To brake or reverse, hold Z on the keyboard or L2 on a controller, or turn on **Brake when you stop pedalling**.

The mapping is a starting point. These are the defaults:

| Setting | Cadence | Speed |
| --- | --- | --- |
| Throttle starts | 8 rpm | 1.5 km/h |
| Full throttle | 70 rpm | 24 km/h |
| Sprint starts | 80 rpm | 28 km/h |
| Fastest taps | 110 rpm | 40 km/h |

- **Throttle** follows cadence or speed, whichever asks for more. You can choose just one.
- **R2** starts at 40 % and rises to 100 %. It builds up over about 150 ms and lets go at once.
- **Sprint** taps Cross 3 to 8 times a second. It ends 5 % below the point where it starts, so it does not flicker.
- **Brake when you stop pedalling** is off. When on, L2 goes to 50 % after 400 ms and lets go after another 1.5 seconds, because holding it could roll a bike backwards.

If you sprint while cruising, raise **Sprint starts**. If full throttle is too hard to hold, lower **Full throttle**. The defaults are in [`drive.blood`](packages/ride/drive.blood) and [`lean.blood`](packages/ride/lean.blood).

## Keyboard and controller

The keyboard covers menus and everything the bike has no button for. It works on the Ryde page and while playing.

| Key | PS5 |
| --- | --- |
| Space or Return | Cross |
| C | Circle |
| R | Square |
| T | Triangle |
| Arrows | D-pad |
| Q / E | L1 / R1 |
| Z / X | L2 / R2 |
| V / B | L3 / R3 |
| W A S D | Left stick |
| I J K L | Right stick |
| O | Options |
| Tab | Create |
| M | Touchpad button |
| P | PS |

While playing (here with a test stream from a pretend PS5):

![Playing, with the HUD on top of the picture](docs/screenshots/playing.png)

| Key | Action |
| --- | --- |
| Esc | Ends the session |
| H | Hides or shows the HUD |
| U | Hides or shows the [steering bar](#the-steering-bar) |
| F | Full screen |
| G | Calibrates the centre |
| N | Gives the middle finger |
| Y | With [auto bike detection](#experimental-auto-bike-detection): automatic, bike, on foot or car |
| 1 / 2 / 3 | Teaches it: on the bike, on foot, in a car |

A game controller connected to the Mac works too. Bike, voice, keyboard and controller add up: buttons combine, and for each stick axis and trigger the stronger input wins.

## Simulation mode

Choose **Simulation** on the Ryde page to use the app without a bike. Presets and sliders set cadence, speed and lean, and the drawing shows what would go to the PS5. If the webcam is on, it steers instead of the lean slider. You can also start a session this way; the PS5 gets the last slider values.

## Architecture

| Package | Job |
| --- | --- |
| `packages/app` | Window, state, pages, settings and the main loop |
| `packages/rp` | PS5 Remote Play: discovery, wake-up, pairing, session, stream, ciphers, error correction |
| `packages/ride` | Turns pedalling, lean, the hand gesture and voice commands into controller input |
| `packages/ble` | Reads bike packets and decides what to ask of the Bluetooth radio |
| `packages/pad` | The controller state, and how inputs combine |
| `packages/mac` | Blood declarations for the macOS shims |

The protocol core is made of state machines without I/O. `Takion` (the UDP transport), `Stream` and `Control` take bytes and the time, and hand back what to send. `session.blood` connects them to sockets. That is why the tests can run a whole session, lose packets and move the clock.

The app has two threads of its own:

- **The app thread** runs the window. Every 8 ms while playing, and every 16 ms otherwise, it reads the bike, the webcam's landmarks, the microphone's transcript, the keyboard and the controller, and works out the new controller state.
- **The PS5 thread** searches, pairs and plays. It reads the latest controller state and passes video and audio to the decoders.

In `packages/app`, `main.blood` has the window and the loop, `app.blood` the state, `wizard.blood` the PS5 setup, `psn.blood` the PlayStation sign-in, `pages.blood`, `voice_view.blood`, `scene_view.blood` and `wizard_view.blood` the pages, `worker.blood` the PS5 thread, `controls.blood` the keyboard and controller mapping, and `settings.blood` the saved settings.

### What Blood could and could not do

Blood handles the window and the interface, sockets, threads, the protocol and the tests. The whole app has played a 1080p, 60 frames per second, 15 Mbit/s H.265 test stream with lost packets from a pretend PS5 on the same Mac, using about 6 % of a processor core.

It has no packages for the macOS frameworks that this app needs. Those are reached through eight small Objective-C files in `packages/mac/shim`:

| Shim | Frameworks | Why it exists |
| --- | --- | --- |
| `video.m` | VideoToolbox, CoreMedia, CoreVideo | Decodes H.264 and H.265 in hardware, into pictures the window can show |
| `audio.m` | AVFoundation | Decodes Opus and plays it |
| `bluetooth.m` | CoreBluetooth | Finds and talks to the bike; Blood gets a plain list of events |
| `camera.m` | AVFoundation, Vision | Captures the webcam and finds shoulders, head, eyes and finger joints |
| `input.m` | GameController, Foundation | Reads controllers and held keys, and keeps the display awake |
| `signin.m` | WebKit, AppKit, Foundation | Shows Sony's sign-in page and reports the address it ends at. Sends the two web requests that turn it into an account ID, because Blood's TLS says not to use it in production yet |
| `voice.m` | Speech, AVFoundation | Listens to the microphone and hands over the words, on this Mac only |
| `scene.m` | Vision | Describes one game picture every second or so, for auto bike detection |

The shims make no decisions about the Ryde. Parsing, mapping, steering and matching commands are in Blood.

## Security

- Neither Blood's cryptography nor the cryptography written here has been audited. This repository has its own AES-128, GMAC and secp256k1, because the standard library lacks what the protocol needs. They are not hardened against timing attacks.
- Your PS5 pairing keys, Account ID and login passcode are stored unencrypted in `~/Library/Application Support/LeonidaRyder/settings.json`. The app creates that folder so that only your macOS user can read it. Do not share the file: the keys let someone connect to your PS5.
- You sign in on Sony's page in a window without stored cookies. The app does not read what you type there. It uses the access token once, to ask Sony for your account ID, and does not store it.
- **Forget this pairing** removes the keys from the Mac. To revoke them, also remove the device on the PS5.

## Known limitations

- The middle finger was found in 4 of 7 photos, and wrongly in none of 20 other hand photos, such as fists, thumbs up, pointing and victory signs. The limits were adjusted on those same photos.
- The network is not measured before the stream starts. The app tells the PS5 an MTU of 1454 and a round trip of 1 ms.
- Stopping is noticed late on some bikes. A bike that sends only revolution counters (CSC) counts as stopped after 2.5 seconds without a turn. If a bike goes silent, its last values count for 3 seconds.
- Local network only. There is no connection from outside your home.
- Video is H.264 or H.265 without HDR. The app asks for 1080p at 60 frames per second.
- No haptics, adaptive triggers, motion sensors or voice chat.

## Tests

```sh
export PATH="$PWD/.toolchain/blood-0.0.28:$PATH"
blood check
blood test
scripts/check-media.sh
scripts/check-signin.sh
scripts/check-hands.sh
scripts/check-voice.sh
scripts/check-scene.sh
scripts/check-bluetooth.sh
```

`blood test` covers the bike packets, the mapping, the ciphers against known vectors, error correction, lost and forged packets, pairing, and a whole session over local sockets with a pretend PS5. `check-media.sh` encodes test pictures and sound and runs them through the video and audio shims. `check-signin.sh` checks that the sign-in window catches the final address. `check-hands.sh` runs the hand detection, on pictures if you name some. `check-voice.sh` lets the Mac speak some commands and checks that it understands them. `check-scene.sh` measures what looking at a game picture costs. `check-bluetooth.sh` finds a stand-in bike that another app is connected to.

## Licence

AGPL-3.0. See [LICENSE](LICENSE), and [NOTICE](NOTICE) for protocol credits.
