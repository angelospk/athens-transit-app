# Storefront package · Staseis 1.1.0

Prepared 21 December 2026 for the current 1.1.0 (10) release draft.

## Public storefront check

On 21 December 2026 the public Google Play page was reachable and showed the 12 December update. The public App Store page still showed version 1.0.1. This repository change prepares the assets and metadata, but it does not upload or publish them. Upload requires the Play Console and App Store Connect accounts described in `../launch-2026-12/campaign/stores.md`.

## Shared brand assets

- `../graphics/icon-src.png` is the canonical 1024×1024 Staseis icon.
- `../graphics/icon-512.png` is the Play icon export.
- `../../ios/StaseisWatch/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png` uses the same icon artwork for watchOS.
- `../graphics/feature-graphic-1024x500.png` is the Play feature graphic.

## Phone screenshots

- Play Phone EL and EN: `../screenshots/play/{el,en}/01.png` through `05.png`, 1080×1920.
- App Store iPhone 6.9-inch EL and EN: the existing native reference set remains in `../screenshots/ios/{el,en}/`. A new native 6.3-inch capture is pending a compatible simulator runtime.
- The first five Play frames follow one story: live stop, route map, trip options, step-by-step trip, and follow mode. The App Store uses the first four frames for its 6.9-inch slot.

The iPhone set is intentionally held at the previous native reference captures. Do not upload the Android campaign frames to App Store Connect.

## Watch storefronts

The watch screenshots are already current and use the canonical icon:

- watchOS 46 mm and 49 mm: `../watch/watchos-{46mm,49mm}-{el,en}/1-home.png` through `4-nearby.png`.
- Wear OS: `../watch/wear-{el,en}/1-home.png` through `4-nearby.png`.

Use the matching language set for each listing. Do not mix phone screenshots into a watch listing.

## ASO source

Use `../listing.md` for the exact Greek and English metadata. It includes the 30-character titles, 80-character Play short descriptions, App Store subtitles, 100-byte keyword fields, full descriptions, and 1.1.0 release notes.
