# Windows editing and GitHub Actions builds

This branch reuses the existing joystick in a companion SpringBoard overlay and adds
a Float action in Andromeda. See [OVERLAY.md](OVERLAY.md) for architecture, installation
and the device checks required for this experimental package. The prior app-only build
was confirmed working by the user.

## GitHub

1. Fork https://github.com/Son3ra1n/Andromeda to your account.
2. Push this branch, including `.github/workflows/build-ios.yml`, to your fork.
3. Open the fork's **Actions** tab and enable workflows if GitHub asks.
4. Pushing to `feature/floating-joystick` runs **Build Andromeda**. Once the workflow is
   on the default branch, it can also be started using **Run workflow**.
5. After a successful run, download the **Andromeda-<run number>** artifact and extract it.
6. Export your Andromeda bookmarks/settings before installing the development TIPA through
   TrollStore Lite: the package retains upstream's bundle identifier and replaces that app.

No Apple developer certificate or Apple ID secret is required by this workflow. It builds
without Apple signing and applies the project's existing entitlements with `ldid` for the
user's existing TrollStore Lite/jailbreak installation environment. Device compatibility
still requires testing; a successful compile does not prove installation or GPS behavior.

## What the workflow does

- Runs the shared movement tests on `ubuntu-24.04` before requesting a macOS runner.
- Uses `macos-26-intel` with Xcode 26.3 for the app. Both previous macOS 15
  attempts (ARM and Intel) were cancelled by GitHub before execution because no
  hosted runner acquired them. Changing runner pools does not guarantee capacity.
- Compiles and runs the actual shared Swift movement code against direction, speed,
  dateline, polar, invalid-input and elapsed-time checks.
- Resolves the existing pinned AlertKit package and builds the Geranium app in Release.
- Retains the upstream bundled RootHelper binary and its signature. It does not rebuild
  that helper or add privileges. RootHelper source is pinned by the upstream submodule.
- Signs app/extension executables, packages a TIPA, and uploads checksums, build metadata
  and source archives. Build logs and the Xcode result bundle are saved separately.
- Uses read-only repository permissions. It does not publish a release or deploy to a phone.

For local macOS builds, initialize submodules, install `ldid`, and run:

```sh
git submodule update --init --recursive
brew install ldid
bash scripts/test-movement.sh
bash scripts/build-ios.sh
```

Use a clean checkout for repeated packaging. The script deliberately refuses to replace
existing staging/result directories. Commit source edits before running it: corresponding
source archives are generated from Git HEAD, and the script rejects a dirty checkout.

## Next milestone

Prove a cross-app overlay host on the exact Dopamine/iOS combination. The host must stay
available independently of the Andromeda app scene. Then connect it to a single simulation
owner through local IPC and add overlay visibility/status to Andromeda's existing menu.
The current controller pauses when its app scene becomes inactive; that is deliberate
until a separate host owns the input lifecycle.
