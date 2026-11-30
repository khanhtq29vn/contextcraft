---
title: Local playground
description: Adjust generation settings in a browser while reusing one repository snapshot.
---

# Local playground

Start a local session to explore the effect of budget, focus, tier, format, and
encoding without rescanning the repository:

```sh
contextcraft --playground .
```

The CLI serves an embedded HTML file on loopback and opens a browser with a
session URL. Use `--no-open` to print the URL instead, or `--port` to select a
port. Zero chooses an available port.

```sh
contextcraft --playground --no-open --port 8080 .
```

## Work with a snapshot

The initial repository analysis stays alive while you change generation settings.
Restart the CLI after editing repository files. Copy and download use the generated
artifact, and scan settings and secret policy remain fixed by the CLI.

The playground is part of the native CLI rather than this documentation site,
so the homepage demonstration does not inspect your repository or upload source.

## Session access

Keep the session URL private, because its token grants access to generated
context. The listener binds to `127.0.0.1`, API requests require the session token,
and Host and Origin checks restrict requests. Avoid exposing it through a proxy
or tunnel.

The interface loads Tailwind JavaScript from a third-party CDN and needs internet
access for full styling. Stop the session with Ctrl+C. See the
[security policy](https://github.com/khanhtq29vn/contextcraft/blob/main/SECURITY.md)
for protection boundaries.
