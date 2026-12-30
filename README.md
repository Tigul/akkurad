<p align="center">
  <img src="docs/logo.svg" alt="Akkurad" width="640">
</p>

iPhone app with widgets for the battery and distance of the Tenways CGO600 Pro. It reads directly over Bluetooth, with no account and no server.

**Status:** first working version.

<p align="center">
  <img src="docs/app.png" alt="App: finding the bike, and battery, odometer, trip and range once connected" width="640"><br>
  <img src="docs/widgets.png" alt="Medium and small Home Screen widgets, and Lock Screen widgets" width="640"><br>
  <sub>Illustrations recreated from the app's layout with sample values, not device screenshots.</sub>
</p>

## 1. Check your bike

Turn on the bike, close the Tenways app, then on your laptop:

```
pip install bleak
python tools/biketest.py
```

If it ends with "It works" plus battery and distance, move on to the next step.

## 2. Install

Download `Akkurad.ipa` from the [latest release](https://github.com/Tigul/akkurad/releases/latest) and open it in SideStore. If SideStore asks about app extensions, keep them: the widget is one.

Then open the app. It starts searching for your bike right away: turn the bike on and tap it once it appears. Finally, add the widget to your Home or Lock Screen.

## Good to know

- If the bike reports no range, the app estimates it from consumption over the last 30 km. This takes at least 5 km and 5% battery.
- The half circle on the Lock Screen shows the odometer, and switches to the range once it drops below 40 km.
- Values only arrive while the bike is on and in range. After that, the widget shows the last state and its time.
- While riding, the app refreshes the widget at most every 10 minutes, and once at the end. This is an iOS limit.
- The bike only connects to one app at a time. Turn off "Connect automatically" to use the Tenways app.
- If you swipe the app away in the app switcher, it only reconnects after you open it again.

## Build it yourself

Every push to `main` builds the app under *Actions → Build app*, with `Akkurad.ipa` in the `Akkurad` artifact. Pushing a version tag also publishes a release:

```
git tag v0.1.0
git push origin v0.1.0
```

With a Mac you can also build directly: `brew install xcodegen && xcodegen generate`, then open `Akkurad.xcodeproj`.

## Structure

| Folder | Contents |
|---|---|
| `Packages/BikeKit` | Protocol and connection logic, with tests |
| `App` | Bluetooth and user interface |
| `Widget` | Home and Lock Screen |
| `Shared` | Shared storage, formatting |
| `tools/biketest.py` | Laptop test |

## Credits

The Bluetooth protocol comes from [tenways-bridge](https://github.com/stein155/tenways-bridge) by Stein Milder. Akkurad would not exist without that work. Thank you! It is used under the MIT license, see [THIRD-PARTY.txt](THIRD-PARTY.txt).
