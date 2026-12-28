# Codemagic free build setup

This configuration uses the Mac mini M2 instance supported by Codemagic's individual
free plan. At preparation time, the published allowance is 250 macOS M2 build minutes
per month. Check the current account allowance before starting a build and leave
paid billing disabled. No paid instance type is selected by this configuration.

Pricing: https://codemagic.io/pricing/

1. Sign in to Codemagic and use an individual/personal account on the free plan.
2. Connect the GitHub repository `Chaitu688/Andromeda`.
3. Use YAML configuration for this native iOS/custom-script project. There is no
   Flutter project and no App Store publishing setup for this workflow.
4. Start a new build from branch `ci/codemagic`, selecting workflow
   `andromeda-trollstore` (display name: **Andromeda development TIPA**).
5. After success, download the artifacts. Codemagic may put the `.tipa`, `.deb` and other
   unrecognized file types together in an artifacts ZIP; extract it to obtain
   `Andromeda-development.tipa` and `Andromeda-overlay_0.2.0_iphoneos-arm64.deb`.
   Follow [BLUE-MENU.md](BLUE-MENU.md) to upgrade the companion and test the redesigned controls.

The workflow is manual, with a 35-minute build timeout. It reuses the existing
build and movement-test scripts with Xcode 16.4. It builds without Apple signing
and applies the existing project entitlements using `ldid`; no Apple ID,
developer certificate, App Store Connect key or paid Apple Developer membership
is required by this pipeline. Installation and private API behavior remain
dependent on the user's existing TrollStore Lite/jailbreak setup and device tests.

Export bookmarks/settings before installing the development package because it
uses the upstream app's bundle identifier. This milestone preserves the existing
joystick UI and hosts it in the companion package. Device behavior remains unverified.

The prior app-only Codemagic build succeeded. The new overlay package still needs a build
and device validation.
Free minutes are limited and runner availability is controlled by Codemagic.
