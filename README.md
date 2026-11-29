# Tether

An iPhone and Mac app for the WHOOP 5.0 strap that keeps everything on your own phone. It pairs with the strap over Bluetooth, reads what the strap records, and works out recovery, effort, sleep and stress itself, with no account, no subscription and no server.

> Tether is an independent project. It is not affiliated with, endorsed by or connected to WHOOP, Inc. "WHOOP" is used only to name the hardware Tether talks to. Tether is not a medical device, and every number it shows is an estimate.

| <img src="docs/screenshots/today.png" width="200" alt="Today"> | <img src="docs/screenshots/health.png" width="200" alt="Health"> | <img src="docs/screenshots/sleep.png" width="200" alt="Sleep"> | <img src="docs/screenshots/effort.png" width="200" alt="Effort"> |
|:--:|:--:|:--:|:--:|
| Today | Health | Sleep | Effort |
| <img src="docs/screenshots/workout.png" width="200" alt="Live workout"> | <img src="docs/screenshots/charging.png" width="200" alt="Strap charging"> | <img src="docs/screenshots/widgets.png" width="200" alt="Home screen widgets"> | |
| Live workout | Strap charging | Widgets | |

Screenshots use the app's built-in sample day, not a real person's data.

## Install

You need a Mac with Xcode 26, an iPhone on iOS 26 or later, and an Apple ID. A free Apple ID works, but apps signed with one stop opening after 7 days until you install again.

```sh
brew install xcodegen
git clone https://github.com/shorielol/tether.git
cd tether
Tools/setup.sh com.yourname ABCDE12345     # your own bundle prefix and Apple team ID
Tools/install-on-iphone.sh                 # with the iPhone plugged in and unlocked
```

`setup.sh` swaps the app's identifiers for yours, so it signs under your account. Your team ID is in Xcode under Settings, Accounts. If the app won't open after installing, trust your Apple ID on the phone in Settings, General, VPN & Device Management.

Then open Tether, pick your strap and accept the pairing prompt. If the strap is still bonded to another phone or Mac, forget it there first.

## What it does

Tether syncs the strap's stored history (heart rate, beat-to-beat intervals, skin temperature, motion, steps and strap taps) when you open the app and every 5 minutes while the phone is near the strap, in the background too. It reads every minute instead while the strap might be on its charger, because that's the only way the charging state reaches the phone. Live heart rate comes over the same link.

### Scores

- Charge, 0 to 100%: last night's HRV, resting heart rate, sleep, breathing rate and skin temperature against your own normal, which it learns over your first nights. A what-if sheet shows how each input moves it.
- Effort, 0 to 100: time spent in your heart-rate zones through the day, with a target band set by that morning's Charge.
- Sleep: when you fell asleep and woke, stages estimated from heart rate and movement, how much you need tonight and when to be in bed.
- Stress: each waking hour's heart rate and HRV compared with the calmest part of your own day. Hours you spent moving are left out.
- Every score opens to the arithmetic behind it, with your own numbers.

### Today and Health

- A Now card that follows the day: Charge in the morning, the next thing on your plan (sharpest hours, the afternoon dip, last coffee) and bedtime in the evening.
- A wear streak: days in a row with at least 16 hours of heart rate.
- Weekly goals for sleep, bedtime, Effort days and steps, started from your own numbers, with a recap on Sunday evening.
- Health shows HRV, resting heart rate, breathing and skin temperature against your normal, and warns when several drift together. Blood oxygen comes from the strap's own nightly reading and is marked experimental.
- A rough VO₂ max (15.3 × your best minute ÷ resting heart rate), shown with its ± 5 and a 12-week trend. One hard minute unlocks it.
- An energy forecast for the day, a morning check-up of things like late coffee, and trends over 7, 30 and 90 days.
- Ask questions about your numbers. Answers come from Apple's on-device model where Apple Intelligence is on, and from written explanations where it isn't.

### Workouts

Tether logs workouts on its own. A workout is a sharp rise in heart rate while you're moving: at least 12 minutes of walking-level movement or more (from the strap's motion reading, or its own walk and run flags), with heart rate climbing 30 bpm above the 10 minutes before within the first 10 minutes and staying at least 20 above. A high heart rate while you sit still, from stress or a warm room, doesn't count, and neither does walking about while already wound up. A walk of half an hour or more also counts, from the strap's step flags.

- Each workout is named from the strap's gait flags, heart rate and movement: walk, hike, run, ride, strength, intervals, ball sport or cardio machine. When nothing fits well enough it's plain "Workout".
- The strap sends motion once a second, which is enough to tell a run from a ball game but not football from basketball. So you can pick the sport from a list of 46 or type your own, and after two workouts with the same name, the next one shaped like them gets that name by itself.
- When Tether can't name a workout, a notification asks what it was 10 minutes after it ends, with quick replies. It never asks between 11 PM and 7 AM, and the Workouts card has a switch to turn it off.

### Live workouts

Start one from the + bar above the tabs. The screen is a zone dial with your heart rate, today's Effort against its target, steps for the session and time in each zone, and you slide to end. A Live Activity keeps it on the lock screen and in the Dynamic Island.

### Widgets and controls

- Home screen: Now, a Charge orb, Tonight (bedtime and the last four nights), a Day dial (24 hours with midnight at the top, showing sleep, your sharpest hours, workouts, stress and bedtime), a Body forecast laid out like the weather, a Strap tank that fills with Effort, Aura (the day drawn from your heart rate, with the last six days on the large size), a small companion whose face follows your day, and Strap battery.
- Lock screen: Now, Charge, last night's sleep and resting heart rate, an Effort budget ring, a Bedtime countdown that ticks for the last two hours, and a Sleep bank that splits tonight's need into its parts.
- StandBy: a night view with the alarm and whether the strap is recording.
- Control Center and the Action button: start a workout, open Breathe, or sync the strap.

The day widgets plan the next six hours in quarter-hour steps, so the dial, forecast and companion move on without the app running. The app reloads them only when something they show has changed, and at most every 15 minutes unless it's a new night, a workout, the Effort target or the strap's connection.

### The strap

- A silent alarm set on the strap, with an optional window that wakes you early if you're surfacing from deep sleep.
- Double-tap the strap to mark a moment, then name it. After a few marks with the same name, Tether shows what it usually does to your heart rate.
- On the charger, a sheet shows the pod filling to the battery level and when it'll be full. That time comes from the strap's own battery reports and stays a dash until two of them show the charge rising. A Live Activity follows it while you're away from the app.

### Apple Health and the Mac

- Apple Health, if you turn it on in the Strap sheet: Tether saves sleep stages, heart rate (one reading a minute), resting heart rate, HRV, breathing rate and workouts, and shows your iPhone's own steps and other apps' workouts.
- A Mac app reads the day files the iPhone writes to an iCloud Drive folder you choose.

## Your data

Everything is stored in a SQLite database on the phone. Tether sends nothing to any server, including the coach. The only copy that leaves the phone is the iCloud Drive folder, if you pick one for the Mac app, and Apple Health, if you turn it on. Both belong to your account.

Tether sends the strap only these commands: the hello that starts a session, history requests and acknowledgements, setting its clock, and setting or cancelling its alarm. If a strap refuses history, Tether says so and stops. It does not try to get around WHOOP's membership checks.

## Limits

- Tested on one WHOOP 5.0 on firmware 50.41.1.0. The WHOOP 4.0 and MG haven't been tried. Other projects report that firmware 50.43.x withholds data; Tether hasn't been tested on it, and updating through WHOOP's own app may change what the strap sends.
- Built and tested in the simulator but not yet tried with a real strap: the silent alarm and its wake window, stress alerts, a live workout on an actual run, Apple Health on a phone, the Control Center controls, and how quickly charging is noticed.
- Workout detection needs movement at the wrist, so a stationary bike or strength work with little arm movement may be missed. Add those by hand or start a live workout.
- The strap writes a battery report about every 8 minutes, so the charging sheet can lag the charger by a few minutes.
- Blood oxygen is the strap's own number and hasn't been checked against a medical device. It never feeds Charge or the health warning.
- VO₂ max and fitness age use formulas from adult studies. Fitness age only shows for people aged 20 to 80, and VO₂ max is a rough estimate whose trend matters more than the number.
- With a free Apple ID the app expires every 7 days. `Tools/auto-reinstall.sh` can reinstall it from your Mac over Wi-Fi; `Tools/com.shorielol.tether.reinstall.plist` is a LaunchAgent template that runs it every 6 hours.

## How it's built

- `App/iOS`, `App/macOS`, `App/Widgets`: the SwiftUI apps and the widget extension. `project.yml` generates the Xcode project with XcodeGen.
- `Packages/TetherCore`: the collector, scoring, and every feature's logic, with Swift Testing tests (`swift test`).
- `Packages/TetherSnapshot`, `Packages/TetherFiles`: what the widgets read, and the day files the Mac reads.
- `Packages/WhoopProtocol`, `WhoopStore`, `StrandAnalytics`: the Bluetooth protocol, storage and analytics, vendored from NOOP. Changes Tether made to them are marked `// tether:`.

## Credits and licence

Tether builds on [NOOP](https://github.com/ryanbr/noop), an offline WHOOP companion, and on the reverse-engineering work NOOP credits in `ThirdParty/NOOP-ATTRIBUTION.md`. NOOP's licence, notices and disclaimer are kept in `ThirdParty/`.

Tether is released under the [PolyForm Noncommercial License 1.0.0](LICENSE): you can use, change and share it for free, but not commercially. NOOP's code uses the same licence.
