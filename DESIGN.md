# SlopeSense · Phase 1

[Approved reference](SlopeSense/Reference.png)

Keep the Home hierarchy and visual proportions consistent across revisions. Use the system safe area, a nearly black navy canvas, white SF typography, cool secondary text and sky blue for selection. Keep the forecast and current temperature side by side. Maintain seven aligned day columns and the 1.61 camera aspect ratio. Use a single unboxed favourites list with aligned numeric columns and thin separators. Keep the three season metrics above the floating Home, Slopes and Profile capsule.

Use system menus and sheets, preserve Reduce Motion and Reduce Transparency settings, and keep content scrollable on short screens. Check the smallest and largest available iPhone simulators before changing layout. Compare the design preview at default text size, then verify the live camera with controls both visible and dismissed. Preserve the reference file across future changes.

## Test on iPhone

Open SlopeSense. Pull down to refresh. Tap the chart for timestamps and daily totals. Tap the camera name to switch feeds or reload. Expand for the full player and the official webcam page. Tap a favourite to change mountains. Use + to edit the saved set.

Slopes saves manual ski days on device. Swipe left to delete an entry. The season rolls over July 1 in Vancouver. Profile offers a design preview with sample values and a still photo. Turn preview off for real weather and your log.

## Data

[Open-Meteo](https://open-meteo.com/) supplies modelled conditions at fixed approximate ski elevations. Bars group the last 168 completed hourly snowfall values into seven rolling 24-hour periods. The resort report is authoritative for operations. Each resort supplies its own [official camera links](README.md#camera-guide). Keep each camera preference scoped to the resort and preserve the order of existing feeds when extending the directory. Availability, ads and playback controls depend on the provider.

## Development

Open SlopeSense.xcodeproj, select an iPhone and run the SlopeSense scheme. Deployment target is iOS 16. For a different developer account change the team and bundle ID. No third-party packages or API keys are required.

Run model checks with `swiftc SlopeSense/Model.swift SlopeSense/PageDrag.swift Tests/main.swift -o /tmp/sstests && /tmp/sstests`. Launch with the argument `-designPreview` for deterministic visual checks.

## Glass controls

Use the shared AlpineGlass modifier in Glass.swift for the floating bar, selected tab, camera controls and add button. The iOS 26 material uses native Liquid Glass. Earlier systems use ultra-thin material. Check Reduce Transparency and Reduce Motion when changing the material or selection animation. Use the same navy background on all three tabs, including behind lists and navigation headers. Let the system draw reflections. Keep the moving selection flat so it reads as part of the dock. Compare against the [Home capture](Verification/Home.png), [Slopes](Verification/Slopes.png) and [Profile](Verification/Profile.png).

## Navigation

Swipe horizontally on the page or the dock. The selection lens follows page position and settles one page at a time. Vertical gestures stay with each page. Keep the bounded edge resistance and the Reduce Motion alternative. Run the shared SlopeSense scheme's UI tests to check taps, swipes, edge returns and the camera button.

## Camera lifecycle

Use one shared CameraSession for the dashboard and expanded player. Do not preload feeds from favourite rows. Stop playback when the camera leaves the screen, a sheet covers it or the app becomes inactive. Label cached frames while reconnecting. The preview cache is in memory only and must never be serialized with the weather cache or ski log.

### Switching performance

Keep the ephemeral WebKit renderer warm between selections. When a feed changes, invalidate in-flight playback checks and snapshots before reusing it. A direct YouTube-to-YouTube switch waits for the player to report the requested video and a playing state. When the player API is unavailable, reload through the official embed. CamStreamer and panorama links always use their provider URLs.

To compare switching times, measure from the call to `CameraSession.show` until the connecting overlay disappears. Alternate two cameras six times after the first load, with a 1.2-second pause after each begins playing. Time the initial load separately. Verify playback as well as overlay removal. In this iPhone 17 Pro simulator run, both pairs reported playback on every switch.

| Feed pair | Median before | Median after |
| --- | ---: | ---: |
| Mt Seymour · Mystery Peak / Stoke-O-Meter | 1.96 s | 0.43 s |
| Cypress · Eagle / Lions | 2.10 s | 0.46 s |

These are small simulator samples against live servers. The metric includes the app’s loading overlay and excludes opening the menu. It does not measure first decoded frame, stream delay relative to the mountain, or performance on a physical device.

## Trails and recorded rides

Slopes opens a 3D terrain map. Drag to pan, pinch or double-tap to zoom, twist to rotate and drag with two fingers to adjust tilt. Tap a line or label for details, or find a named segment or lift with the search button. Selecting a segment shows its estimated elevation profile. The scope resets the camera. The 3D button switches to Apple Maps, which also handles locations outside the local terrain and opens by default when reviewing a recorded route. Swipe the dock to switch pages while the map is open. Green circles cover novice and easy, blue squares intermediate, black diamonds advanced, purple double diamonds expert, and grey covers unrated or freeride segments. Check signs and resort reports for actual openings.

The app ships compact extracts of operating downhill line features from the 30 December 2026 [OpenSkiMap runs export](https://tiles.openskimap.org/geojson/runs.geojson). Trail data © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), available under [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/). The four JSON extracts in SlopeSense are distributed under that license. Refresh from the repository root with `python3 Tools/trails.py /path/to/runs.geojson`. Keep the full export outside the repository. The app decodes each selected resort once, groups paths by grade and displays labels at close zoom. Basemap tiles use MapKit and may require internet.

Choose a mountain before starting. The app only starts GPS after Start ride and requests precise When In Use access. Pause and Finish stop updates. Ride duration excludes pauses. Total GPS distance and average speed include lifts. A run begins at 12 m of descent and resets after 20 m of climbing. These are estimates. Pauses and gaps over 25 seconds break the line. First fix, every five new points, leaving the foreground, pause and finish checkpoint to Application Support. Relaunching after interruption shows the last checkpoint as a saved ride. Swipe a ride to delete its route and summary. Manual and recorded entries share Vancouver calendar days in the season count.

Run `swiftc SlopeSense/Model.swift SlopeSense/Ride.swift Tests/Rides/main.swift -o /tmp/ridechecks && /tmp/ridechecks`. For a field check, verify GPS acquisition, screen lock, pause and resume, then finish and reopen the saved route after relaunch.

## Offline terrain

The Metal view draws a 257 × 257 height grid per resort with 1.25× vertical exaggeration. Paths are projected from local coordinates and sampled elevations, with screen-space line widths. Heights, profiles and segment lengths are estimates. Lift lines indicate their mapped routes, not cable height. Terrain is shaded from elevation and slope, not satellite imagery or snow coverage. The renderer redraws on demand. The most recent texture and decoded resort data are reused. The app loads its Metal source from MountainShaders.txt at runtime and falls back to MapKit if Metal is unavailable.

Lift geometry © OpenStreetMap contributors via the [OpenSkiMap lifts export](https://tiles.openskimap.org/geojson/lifts.geojson), distributed under ODbL 1.0 as part of the terrain JSON files. The terrain grids and shaded textures use [Mapzen Terrain Tiles](https://registry.opendata.aws/terrain-tiles/) with [source credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md), including the Canadian Digital Elevation Model from Natural Resources Canada. Contains information licensed under the [Open Government Licence – Canada](https://open.canada.ca/en/open-government-licence-canada).

For regeneration, use Python with numpy and Pillow installed and run `python3 Tools/terrain.py /path/to/lifts.geojson`. Validate all four grids and trail bounds with `python3 Tools/test_terrain.py`. Keep the full lift export out of Git.

## Slopes ride panel

The map fills the Slopes tab. Keep it mounted when moving the panel so the camera stays where the skier left it. Tap the info button for the legend and attribution. The dock stays available while the panel moves.

Swipe up from the handle or statistics, or tap the handle, for the full list. Swipe down on the panel header or tap the handle again to collapse. Before a ride the compact row shows season totals. While recording it shows current speed, peak speed and vertical. Expand to see distance, elapsed time and run count. Scroll the history separately. Tap a recorded ride to review it. Design preview still disables recording.

Test the shared scheme's testPanelGestures, testTrailMap and testRecordRide on iPhone simulators. Check that the panel clears the dock and that moving the map does not change tabs.

## Live ride camera

Start ride collapses the panel and waits for a valid GPS fix. Both maps zoom to a local view of about 480 metres, then move the camera using the same accepted points as the recorder. A blue dot marks the last fix. The orange line extends with each update and breaks across pauses or long gaps. With no GPS fix, there is no estimated movement. Beyond the bundled terrain the camera uses Apple Maps, whose basemap may need a connection.

Drag to explore, select a trail or use the scope to see the mountain without stopping recording. The outlined arrow resumes follow and restores the local zoom. A filled blue arrow indicates follow mode. Resume re-enables follow. Finish resets the camera. The 3D view uploads new route segments in chunks and only animates between nearby readings. Reduce Motion disables camera interpolation.

Run testRecordRide on a simulator for a moving synthetic GPS route, manual pan, recenter, switching maps, pause, resume and reopening the saved route.
