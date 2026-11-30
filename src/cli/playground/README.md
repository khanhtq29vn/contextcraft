# Local playground

Run the native CLI with a repository directory or a list of files:

    contextcraft --playground .
    contextcraft --playground --no-open --port 8080 src/main.zig

The CLI analyzes the inputs once, then keeps the snapshot alive until the process
stops. Browser changes regenerate output from that snapshot. Restart the CLI
after changing repository files.

The index.html file contains the interface, application JavaScript, and fallback
styles. Zig embeds it directly in the executable. Tailwind loads through its Play
CDN, so full styling needs an internet connection. No frontend build step is
needed. Opening the HTML file directly shows how to start a local session.

The interface uses Tailwind's zinc neutrals and blue accents with light and dark
themes. Controls sit beside a paginated file list and plain text
output. Repository content is assigned through textContent and never rendered
as HTML.

## Boundaries

- The listener binds only to 127.0.0.1
- A random session token lives in the URL fragment and is sent in an API header
- Host and Origin checks reject requests from other sites
- Eight connection workers handle requests with a 30 second timeout
- Request bodies are limited to 16 KiB
- Generation accepts only budget, focus, tier, format, and encoding
- Budgets range from 1 to 1,000,000 tokens
- Scan options and the CLI's secret policy remain fixed
- Responses contain generated output and file metadata, never raw source buffers
- Paths with secret findings are replaced in file metadata
- Engine calls and result cleanup share one lock
- Responses disable caching and requests are not logged

The initial state stays available at GET /api/state. Changes use
POST /api/generate with the complete settings object from that state.
Both routes require X-ContextCraft-Token. The root route serves only the embedded
HTML. There is no filesystem-serving route.

## Files

- Server.zig owns connections, authentication, and serialized generation
- api.zig validates editable settings and builds protected responses
- index.html owns the browser interface and Tailwind CDN reference
