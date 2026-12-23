# Maps Plus

A modified **Google Maps** for iOS, in the same spirit as [YouTube Plus](https://github.com/SpencerGraffunder/YTLite):
a decrypted base app + an injected tweak, released as a sideloadable `.ipa`.

## Options (tap the floating **M+** button inside Maps)

| Option | What it does |
|---|---|
| **Ding instead of voice** | Replaces every spoken turn-guidance instruction with a short *ding* — you still get the "turn is coming" cue without the voice. |
| **Ding timing** | How far before the turn the ding fires. Google's own cue timing is **distance-based** (road type + speed decide when it speaks, no user setting exists). Maps Plus parses the distance from each announcement and re-times the ding to fire at ~100/250/500/1000 ft (or metric equivalents) before the turn, using live GPS speed. A ding can be moved *closer* to the turn, but never earlier than Google's own announcement. "Right away" = exactly Google's cue. |
| **Block ads & sponsored content** | Blocks Google ad/promo endpoints at the DNS layer (`doubleclick.net`, `googleadservices`, `googlesyndication`, `ogads-pa` in-app promo ads, …) and hides rows labeled **"Sponsored"** in search/Explore. |

## How it works

* `MapsPlus.dylib` is injected into the app binary (`LC_LOAD_DYLIB`, no jailbreak components).
* `-AVSpeechSynthesizer speakUtterance:` is redirected — guidance text is parsed
  ("in 500 feet…", "in a quarter mile…"), spoken output suppressed, and a ding is
  played immediately or scheduled to a distance via CoreLocation speed.
* `getaddrinfo` interposition answers blocked ad hosts with NXDOMAIN for the whole
  app (covers NSURLSession, CFNetwork and Cronet).
* A periodic view sweep hides "Sponsored" labels and their containing rows.
* Settings live in `NSUserDefaults`; the panel is a small UIKit settings table
  presented from a draggable overlay button.

## Releases

The `Create Maps Plus app` workflow runs entirely on hosted `ubuntu-latest`:
theos builds the tweak, [cyan] (pyzule-rw) injects it into the base IPA URL you
give it (default: [decrypt.stream](https://decrypt.stream/app/com.google.Maps)'s
cached dump of the current decrypted App Store build), audits the output, and
publishes a rolling GitHub Release with only the newest
`MapsPlus-<yy.m.d>-<run>.ipa`. No code signing happens in CI — the installer
(LiveContainer/Sideloadly/ESign) re-signs at install time, so Linux covers the
whole chain.

Install with **LiveContainer**, **Sideloadly**, **ESign**, or any signer.
The bundle id is changed to `com.google.Maps.plus` so it coexists with the
App Store Maps.

## Status

The dylib build, cyan injection, and package audit are all proven on Linux.
The behavioral hook points below are the design bets that need a first drive:

1. Start navigation — is any spoken guidance still audible? (If yes, this Maps
   build uses its own audio pipeline and `AVSpeechSynthesizer` is not the cue
   path — needs a re-point.)
2. Does the ding sound roughly where you expect?
3. *Test ding* from the panel (exercises our audio path only; works regardless).
4. Sponsored placements gone, nothing else broken?
5. Google sign-in + core navigation still OK.

## Caveats

* Re-signing with a free Apple ID: Google sign-in and push notifications may
  behave differently (standard sideload caveat).
* **Premium Google voices** stream pre-recorded audio instead of system TTS and
  are not replaced by the ding — use a default (system) voice in
  *Maps → profile → Settings → Navigation → Voice* if you want ding-only.
* Sponsored *places* are server data; the DNS block + label sweep remove the
  common ones, best-effort.
* Watch companion app and app extensions are stripped during packaging.

## Build

```
theos: make package            # builds MapsPlus.dylib (macOS, or Linux w/ theos toolchain)
cyan  -i maps.ipa -o MapsPlus.ipa -uwef MapsPlus.dylib \
      -n "Maps Plus" -b com.google.Maps.plus
```

Requires [theos](https://github.com/theos/theos) + iPhoneOS16.5.sdk and
[cyan (pyzule-rw)](https://github.com/asdfzxcvbn/pyzule-rw).
