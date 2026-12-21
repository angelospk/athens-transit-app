# Staseis 1.1.0 (10) storefront

## App Store Connect

The localized text was updated and read back on 21 December 2026 while 1.1.0 was waiting for review. The release folders below supersede earlier Apple listing instructions and screenshots.

- `el/app-store.json` and `en/app-store.json` contain the exact Greek and English (US) name, subtitle, keywords, promotional text, description and release notes.
- `{el,en}/iphone/1320-01.png` through `1320-04.png` are the 1320×2868 marketing frames. The English 1179×2556 set also replaces the old smaller display override. Both sizes use the original 1206×2622 iPhone 16 Pro captures in `../screenshots/ios/` at their original aspect ratio.
- `iphone.html?lang=el&s=1` renders slide 1. Choose el or en and 1–4 at the target viewport size with device scale factor 1. Export as RGB PNG. The artwork uses the local Commissioner font and Staseis icon.
- `{el,en}/watch/` contains three 416×496 screenshots from the updated watchOS app on a Series 11 46 mm simulator with watchOS 27. The order is arrivals, favourites and home. The app’s screenshot launch arguments seeded three Athens stops. Arrival data came from the running app.
- The API returned COMPLETE for all 18 assets. All file checksums and the order in each of the five sets were verified after removal of the earlier images.

## Android

The titles and both descriptions in `el/google-play.json` and `en/google-play.json` were saved for el-GR and en-US on 21 December 2026 with automatic review. A fresh edit verified every field and the unchanged production track.

The Google Play phone frames are `../screenshots/play/{el,en}/01.png` through `05.png` at 1080×1920. They show arrivals, the full route, the next stops, the timetable and an arrival alert. The text update did not change screenshots.

The original 1080×2400 PNGs in `{el,en}/android/` came from the running 1.1.0 (10) debug APK on Droidbox, using a Pixel 7 Android 15 emulator and the Athens feed. The app locale changes while official stop names remain Greek. Render `play.html?lang=en&s=1` like the iPhone slides, using 1–5 at 1080×1920. The earlier December campaign renderer is historical.

The Wear OS files in `../watch/wear-{el,en}/` are unchanged. The Watch images in the Apple upload are specific to watchOS.

## Header and search artwork

On 21 December 2026 both localized product page headers (3840×1646) and search results images (1920×1280) were replaced in the 1.1.0 App Store Connect draft. All four placements returned ACTIVE. The Staseis logo and name are centered within the safe areas. Run `bash render-creative.sh` to regenerate the PNGs from the native iPhone captures and the blue app icon.

The Google Play publishing API returned the blue Staseis icon and a localized feature graphic with that logo for both el-GR and en-US. The artwork check made no changes.
