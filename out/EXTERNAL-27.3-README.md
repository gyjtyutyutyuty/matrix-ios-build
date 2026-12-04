# EXTERNAL 27.3 — exploit IPA

| | |
|---|---|
| file | `out/EXTERNAL-27.3-src-com.jvztxn.ext273.ipa` |
| sha256 | `597d09743e5778538c61177af5d514319b8e5c8384d4588bb473ac52546ce7cb` |
| bytes | 5,916,750 |
| bundle | `com.jvztxn.ext273` |
| app group | `group.com.jvztxn.ext273` |
| executable | `Payload/3106.app/3106` (arm64, iOS 16+) |
| signature | ad-hoc, 5 blobs, entitlements embedded |
| version | 3.2.8 (33) |

Compiled from `src3106` on a macOS runner (run `47245041759`), then rebranded and
ad-hoc signed here. No license gate in this tree.

## GUI: compatibility screen

Settings → **Compatibility** (`settings.compatibility`) now lists every
supported line with its backend, a green check and a CURRENT badge on the row
that admits the running device:

| row | range | backend |
|---|---|---|
| iOS 17 | 17.0–17.7.x | kernel |
| iOS 18 | 18.0–18.7.1 | kernel |
| iOS 26 | 26.0–26.6.1 | bad_query |
| iOS 26.7 | 26.7–26.7.2 | worse_query |
| iOS 27 | 27.0–27.2 | worse_query |
| iOS 27.3 | beta 1 · 24C5037i | worse_query |

The table is `CompatibilityMatrix.rows`; each row's `covers(...)` calls
`ExploitSupportPolicy`, so the list cannot advertise a build the exploit
refuses. The same rows drive the Settings summary and the onboarding matrix.

Row caveats are localized in all four languages (`compat.note.*`), and the
channel row stays at the bottom of the screen.

## Exploit content

`24C5037i`, `worse_query_grant`, `worse_query_grant_ex`, `bad_query`,
`kexploit_opa334` are all in the shipped binary; the App Group is read from the
running signature at launch. Old self-protection literal `com.qingtang.3106`
was rewritten in place to `com.jvztxn.ext273` (same 17 bytes).

## Install

TrollStore takes the IPA as-is and keeps the App Group. A developer cert needs
a profile granting `group.com.jvztxn.ext273`
(`kernal/mac/signing/profile_tool.py create|wire`, then `kernal/mac/finalize.sh`).
Free Apple IDs cannot carry App Groups.

## Rebuild

```
python kernal/tools/repackage_exploit.py \
  --base <built-src3106.ipa> \
  --bundle com.jvztxn.ext273 --group group.com.jvztxn.ext273 \
  --display "EXTERNAL 27.3" --out out/EXTERNAL-27.3-src-com.jvztxn.ext273.ipa
```

The vendor 3.2.8-v2 repack (`out/EXTERNAL-27.3-com.jvztxn.ext273.ipa`,
`784435cc…F6B04`) keeps the video backdrops but predates the compatibility
screen — its GUI comes from the closed binary, not from this source tree.
