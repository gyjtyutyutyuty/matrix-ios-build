# worse_query (vendored)

Source: https://github.com/forcequitOS/worse_query — GPL-3.0-or-later.
Author: Taj C (forcequitOS). Safety helpers adapted from WQ Files
(Christoph Kolbicz, GPL-3.0-or-later).

Copied verbatim from the 3105 tree that ships the same exploit, with no local
patches. `worse_query.m` is compiled as ObjC with ARC; the Swift bridge lives in
`WorseQueryBridge.swift`.

## How it works

The process is signed with an App Group. worse_query resolves that group's
container bookmark, swaps `Library/Caches` for a pointer it controls, and asks
`container_query` to resolve paths outside the sandbox. The returned
`sandbox_extension_consume` handle is a real token; every later POSIX call
against the granted path succeeds.

## Requirements

- App Group entitlement (`group.com.nexium.external`) signed into the build.
  Without it `worse_query_available()` is false and the pipeline falls back to
  the share sheet.
- iOS 17.0 – 27.x. No kernel primitive, no jailbreak.

## Integrity

Nexium only asks for `/private/var/mobile/Containers` and the loader inboxes.
`worse_query_forget_all()` is called on teardown; the recovery helper heals an
interrupted `Library/Caches` swap on every launch.
