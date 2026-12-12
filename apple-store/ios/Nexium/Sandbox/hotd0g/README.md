# hotd0g (vendored)

Public iOS sandbox escape by Simon Münch ([lostfnm/hotd0g](https://github.com/lostfnm/hotd0g)),
GPL-3.0. Copied verbatim from upstream `poc/hotd0g/Hotd0gShim.{h,m}`; do not
edit these two files, patch `Hotd0gBridge.swift` instead.

What it does: a bookmark for a mobile-owned path is handed to
`com.apple.siri.VoiceShortcuts.xpc`. `resolveBookmarkData:completion:` returns a
`FPSandboxingURLWrapper` whose `scope` is a sandbox extension token — without
the access check the sibling methods perform. The shim consumes the token, so
the process can then open the path with ordinary POSIX calls.

Two alternates ship in the same shim and are used when the plain bookmark is
refused:

- `hd_fid_grant` — LocalStorage `fid=<inode>` domain;
- `hd_photos_grant` — PhotosFileProvider relative traversal, only under
  `/private/var/mobile/{Media,Containers}`, and it needs a FileProvider carrier
  bookmark (iCloud Drive supplies one).

Reach is the mobile user's tree. App bundles, system groups, `/private/var/db`
and anything root-owned stay out. Nothing persists across launches.

Licensing: GPL-3.0, see `LICENSE`. The header notice stays in both files.
Local change: `Hotd0gShim.m` imports `<stdarg.h>` and `<stdio.h>` explicitly so
`fprintf`/`va_list` do not rely on a transitive Foundation include.
