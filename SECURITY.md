# Security policy

## Report a vulnerability

Report vulnerabilities privately through the repository's
[Security tab](https://github.com/khanhtq29vn/contextcraft/security), using
**Report a vulnerability**. Keep exploit details and affected source out of public
issues and pull requests. If private reporting is unavailable, open an issue
requesting a private contact without disclosing the vulnerability.

Check the latest release when possible and include:

- Affected versions, operating system, and architecture.
- The CLI command or SDK call, including relevant configuration.
- A minimal reproduction using synthetic data rather than real credentials.
- Expected behavior, actual behavior, and the potential impact.

Reports may concern memory corruption, parser or regex resource exhaustion,
unauthorized playground access, path handling, or secret-protection bypasses.

## Secret protection

Generated context redacts potential secrets by default and keeps sensitive files,
such as `.env` and private keys, path-only. Detection is heuristic, so review the
artifact before sharing it. `--secrets block` rejects generation when findings
exist, while `--secrets off` disables protection and `--secret-allow` exempts
matching files from both suppression and scanning.

Protection applies during output generation, before ranking, rendering, and token
budgeting. Raw analysis retains original source, and low-level APIs operate on
the data supplied by the caller. Redaction does not remove secrets from process
memory or modify repository files, while finding metadata records locations and
rule IDs without retaining matched values.

## Playground access

The playground binds to `127.0.0.1` and requires a random session token for its API,
with Host and Origin checks to restrict requests. Anyone with access to the
session can retrieve generated context, so keep its URL private and avoid
exposing the listener through a proxy or tunnel.

The page regenerates output from the initial repository snapshot, with scan
options and secret policy fixed by the CLI. It has no filesystem-serving route.
See the [playground guide](src/cli/playground/README.md) for request limits and
session behavior.

The page executes Tailwind JavaScript from a third-party CDN alongside generated
context, so that CDN is also part of the page's security boundary.
