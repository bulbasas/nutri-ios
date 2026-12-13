# nutri: the apps

[nutri](https://nutri.impulsera.app) is a food diary: calories, protein, fat, carbs, vitamins and weight, in English, Russian and Lithuanian. What it does not know it shows as unknown, not as zero. Here is the code of its apps; the server and the website are elsewhere.

| Folder | What |
|---|---|
| `ios-app/` | the iPhone app with its widgets: SwiftUI, iOS 18 and newer |
| `ios-app/NutriKit/` | its logic without an interface: the API, the offline queue, the calculations. Foundation only, builds on Linux too |
| `apps-shared/` | colors, drawings, the icon and the texts the apps are made from |

## Build the iPhone app

A Mac with Xcode 26 or newer:

```sh
brew install xcodegen node
ios-app/scripts/phone.sh --simulator     # says what is missing, builds, opens the newest simulator
```

The project file is made by XcodeGen from `ios-app/project.yml` and is not stored. No keys are needed. With `-UITestDemo` among the launch arguments the app shows made-up data without an account and without a network; `ios-app/Nutri/App/Demo/Demo.swift` lists the rest.

Without a Mac:

```sh
node ios-app/scripts/static-check.mjs    # targets, texts, privacy manifest
docker run --rm -v "$PWD/ios-app:/src:ro" -v nutri-typecheck:/build swift:6.0 bash /src/scripts/typecheck/check.sh --test
docker run --rm -v "$PWD/ios-app/NutriKit:/src" -v nutrikit-build:/build -w /src swift:6.0 swift test --scratch-path /build
```

In Git Bash on Windows put `MSYS_NO_PATHCONV=1` before `docker` and write `$(pwd -W)` instead of `$PWD`.

After a change in `apps-shared`: `npm ci --prefix apps-shared` once, then `node ios-app/scripts/assets.mjs` and `node ios-app/scripts/l10n.mjs`.

## Signing

The simulator needs no team. `ios-app/scripts/phone.sh` puts the app on a connected iPhone: write your Team ID into `ios-app/Signing.local.xcconfig` first (`ios-app/Signing.xcconfig` says how). The identifiers belong to nutri: for a build of your own change the bundle ids, the App Group and the associated domains in `project.yml`, and the App Group in `ios-app/Nutri/Platform/StorageFolders.swift`. When the App Group is missing from the provisioning profile, the app works and the widgets stay empty.

TestFlight builds come from `.github/workflows/ios-testflight.yml`. Only the owner of the repository can start and approve them.

## Found a mistake?

Open an [issue](https://github.com/bulbasas/nutri-ios/issues): what you did, what you saw, the version of the app and of iOS. No screenshots of a real diary, please: everyone can read them. A question about your account goes to the address in the app, Profile. A security problem: [SECURITY.md](SECURITY.md).

## License

All rights reserved, see [LICENSE](LICENSE).
