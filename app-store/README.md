# App Store preparation — review required

The app builds and its packing flow runs, but `lib/main.dart` currently uses `KitCheckApp`'s default `InMemoryKitCheckRepository`. Working records do not survive process termination. The persistent repository exists but is not wired into this entry point. Fix that integration and revalidate before release. The draft description explicitly states this limitation.

Three real app captures in `../docs/screenshots/`: kit-builder.png, trip-checklist.png, trip-history.png. Native 1242 × 2688 RGB PNGs without alpha. iPhone 11 Pro Max, iOS 26.5, Xcode 27.0, source 1aba838b58a220a47d7675565927b000edcbcbc5. The custom app icon is preserved.

To reproduce in an isolated checkout, temporarily add `debugShowCheckedModeBanner: false` to the `MaterialApp` in `lib/presentation/kit_check_app.dart`, then build `flutter build ios --simulator --debug --no-codesign -t app-store/screenshot_main.dart`. Restore the production source after building. The screenshot entry point populates only the existing repository API with fictional data and uses the unchanged application screens. It is not the production entry point.

Install and launch on a dedicated simulator. Capture the initial kit screen. Mark Passport packed and scroll to the trip checklist for the second capture. Mark Passport returned and Phone charger packed, then scroll to trip history for the third. Capture using `xcrun simctl io <device-id> screenshot <file.png>` and export as RGB without resizing. No simulated interface was drawn or generated, and no App Store submission was made.
