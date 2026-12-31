<div align="center">
  <img src="SlopeSense/Assets.xcassets/AppIcon.appiconset/Icon.png" width="80" alt="">
  <h1>SlopeSense</h1>
  <p>Check the snow, compare mountain cameras and keep a ski log on your iPhone.</p>
  <p><strong>SwiftUI</strong> &nbsp; · &nbsp; iOS 16+ &nbsp; · &nbsp; 4 BC resorts &nbsp; · &nbsp; 22 camera views</p>
</div>

<p align="center">
  <img src="Verification/Home.png" width="30%" alt="Home showing Mt Seymour and the Mystery Peak camera">
  <img src="Verification/Slopes.png" width="30%" alt="Slopes showing season totals and ski days">
  <img src="Verification/Profile.png" width="30%" alt="Profile showing mountain preferences">
</p>

SlopeSense is a working iPhone prototype for skiers around Vancouver and Whistler. Compare recent snowfall before you leave, check visibility on the mountain, then record the day when you get home.

## Explore the app

- **Home** — Pick a resort or tap a favourite. Tap the chart for hourly cutoffs and daily snow totals. Open the camera menu to change views, reload a feed or visit the resort’s webcam page. Each mountain remembers its own selection.
- **Slopes** — Log a date, resort, run count and vertical metres. Totals restart each July 1 in Vancouver. Entries stay on this device. Logging is manual, with no GPS tracking or cloud sync.
- **Profile** — Choose your mountain, manage favourites or turn on Design preview to inspect the layout with sample values.

Swipe across a screen or drag the bottom bar to change tabs. On iOS 26 and later, the controls use native Liquid Glass. Earlier versions use system materials.

## Camera guide

| Resort and official source | Views | What you can check |
| --- | ---: | --- |
| [Mt Seymour](https://mtseymour.ca/the-mountain/todays-conditions-hours) | 2 | Mystery Peak and the Stoke-O-Meter |
| [Grouse Mountain](https://www.grousemountain.com/web-cams) | 5 | Peak, Gravity, Chalet, Zips and Bear Den |
| [Whistler Blackcomb](https://www.whistlerblackcomb.com/the-mountain/mountain-conditions/mountain-cams.aspx) | 8 | Roundhouse, Rendezvous, 7th Heaven, Glacier Express, Snow Stake, Village, Blackcomb Base and Creekside |
| [Cypress Mountain](https://www.cypressmountain.com/webcams) | 7 | Eagle, Lions, Sky Chair, Plaza, mid-mountain, base and Nordic |

SlopeSense loads only the camera you’re viewing. When you leave Home or background the app, the player stops. Reopening a camera can show its last usable frame with a **Last view** label while the player connects. These previews live in memory and disappear when the process exits. When a provider blocks frame capture, a loading indicator takes their place.

The resort providers control playback, refresh intervals, ads and availability. Some views are panoramas or snapshots. If the player is offline, use the official link in the camera menu. Weather and camera requests connect directly to third parties.

[Open-Meteo](https://open-meteo.com/) supplies weather estimates at representative elevations. Each bar sums one 24-hour period, ending with the latest complete hour. For lift operations and measured snowfall, check the resort’s report.

## Run locally

Use Xcode 26 or newer on macOS. No API keys or third-party Swift packages are required.

```sh
git clone https://github.com/ryansadeghi/SlopeSense.git
cd SlopeSense
open SlopeSense.xcodeproj
```

Select the **SlopeSense** scheme, choose an iPhone simulator and press **⌘R**. For a physical device, choose your team and a unique bundle identifier under **Signing & Capabilities**. Keep both unchanged for subsequent installs to retain local data.

## Development

| Area | Source |
| --- | --- |
| Dashboard, ski log and preferences | [App.swift](SlopeSense/App.swift) |
| Resort directory, weather and season calculations | [Model.swift](SlopeSense/Model.swift) |
| Camera menu and embedded players | [CameraView.swift](SlopeSense/CameraView.swift) · [CameraSession.swift](SlopeSense/CameraSession.swift) |
| Interactive paging and appearance | [Pager.swift](SlopeSense/Pager.swift) · [Glass.swift](SlopeSense/Glass.swift) · [Design notes](DESIGN.md) |

Run **Product → Test** on a simulator for navigation and camera switching. For the model, paging and renewal checks, run

```sh
swiftc SlopeSense/Model.swift SlopeSense/PageDrag.swift Tests/main.swift -o /tmp/slopesense-tests
/tmp/slopesense-tests
python3 -B -m unittest -v test_renew
```

<details>
<summary>Optional local signing helper</summary>

Use [SkiRenew.command](SkiRenew.command) to configure a paired phone. Run `python3 renew.py status` to see the last recorded profile expiry or `python3 renew.py install` for a manual build and install. Xcode can reuse an existing profile. Verify expiry and launch on the device. Disable scheduling before changing branches or moving the folder.

</details>

Contribute through a feature branch and pull request. Enable the local checks with `git config core.hooksPath .githooks`. Keep signing settings, device identifiers and provisioning files out of commits.
