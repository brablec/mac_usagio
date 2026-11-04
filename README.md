# Usagio

A macOS widget + menu bar app that compares your **actual usage** of the weekly Claude limit with the **optimal pace** (even usage since the last reset).

![Widgets](docs/widgets.png)

- Actual usage is fetched every 5 minutes from `api.anthropic.com/api/oauth/usage` (the same source as `/usage` in Claude Code). It's a read-only request — **it does not consume any of your limit**.
- Uses your Claude Code login (Keychain item `Claude Code-credentials`). The token is never sent anywhere else and never refreshed by the app.
- Widget reset day + time: right-click the widget → Edit (default: Saturday 2:00 AM). The app warns you when it differs from the reset reported by the server.
- Small, medium and large widgets; the large one also shows a projection to the end of the week.
- ↻ button in the widget asks the app to refresh immediately.

## Install

1. Download `Usagio.zip` from [Releases](../../releases/latest), unzip and move `Usagio.app` to `~/Applications` or `/Applications`.
2. The build is not notarized, so remove the quarantine flag before the first launch:
   ```sh
   xattr -dr com.apple.quarantine ~/Applications/Usagio.app
   ```
3. Launch it — it lives in the menu bar (no Dock icon). Turn on *Launch at login* so the widget keeps getting fresh data.
4. Right-click the desktop → **Edit Widgets** → **Usagio**.

Requires macOS 14+ and Claude Code signed in on the same Mac.

## Build from source

```sh
brew install xcodegen
xcodegen generate
xcodebuild -scheme Usagio -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/Usagio.app ~/Applications/
open ~/Applications/Usagio.app
```
