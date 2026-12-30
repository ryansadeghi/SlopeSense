# SlopeSense

Native SwiftUI ski dashboard for iPhone running iOS 16 or later. Compare conditions at four BC resorts, watch Cypress Mountain cameras and record ski days locally. Snow totals are estimates from Open-Meteo. See [design notes and data sources](DESIGN.md).

## Run

Open SlopeSense.xcodeproj in Xcode 26 or newer. Select the SlopeSense scheme and an iPhone simulator. For a physical phone, select your own development team and a unique bundle identifier in Signing & Capabilities. Keep local signing changes out of commits. Install over the existing app with the same signing team and identifier to retain data.

Tap or swipe between Home, Slopes and Profile. Short flicks advance one page. Pulling beyond the first or last screen springs back. Profile includes a design preview with sample data.

## Tests

Run Product → Test in Xcode on a simulator for gesture checks. Run the [Swift model checks](DESIGN.md) and `python3 -B -m unittest -v test_renew` for the optional renewal helper.

## Optional local renewal

Use SkiRenew.command to configure a paired phone locally. Run `python3 renew.py status` for the last recorded profile expiry or `python3 renew.py install` for a manual build and install. Xcode can reuse an existing provisioning profile. Check the expiry and actual launch on the device. Keep this folder stable if scheduling checks. Disable scheduling before changing branches or moving the folder. Never commit provisioning files, device identifiers or local signing settings.

## Contributing

Push changes to a feature branch and open a pull request against main. Use `git config core.hooksPath .githooks` to enable local checks for credentials and device IDs.
