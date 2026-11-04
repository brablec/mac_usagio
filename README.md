# Usagio

macOS widget + menu bar aplikace, která porovnává **skutečné čerpání** týdenního limitu Claude s **optimálním tempem** (rovnoměrné čerpání od posledního resetu).

![Widgety](docs/widgets.png)

- Skutečné čerpání se stahuje každých 5 min z `api.anthropic.com/api/oauth/usage` (stejný zdroj jako `/usage` v Claude Code). Je to jen čtení stavu, **z limitu nic neubírá**.
- Používá přihlášení Claude Code (Keychain `Claude Code-credentials`). Token se nikam jinam neposílá a nikdy se neobnovuje.
- Reset (den + čas) widgetu: pravý klik na widget → Upravit (výchozí sobota 2:00). Aplikace upozorní, když se liší od resetu hlášeného serverem.
- Widget v malé, střední a velké velikosti; velký ukazuje i projekci do konce týdne.

## Sestavení

```sh
brew install xcodegen
xcodegen generate
xcodebuild -scheme Usagio -configuration Release -derivedDataPath build build
cp -R build/Build/Products/Release/Usagio.app ~/Applications/
open ~/Applications/Usagio.app
```

Aplikace běží v menu baru (bez ikony v Docku); v jejím okně jde zapnout spouštění při přihlášení.
