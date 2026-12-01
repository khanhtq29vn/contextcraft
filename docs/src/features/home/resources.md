<section aria-labelledby="home-quick-start" data-layout="split">
  <header>
    <h2 id="home-quick-start">Use it where your code lives.</h2>
    <p>Install the CLI for your terminal, or keep an engine alive in Python while you try different budgets and focus queries.</p>
  </header>

<CodeTabs label="Quick start environment">
  <CodeTab label="CLI">

```sh title="Install"
uv tool install 'contextcraft-ai[cli]'
```

```sh title="Generate context"
contextcraft . --budget 8000 \
  --focus "authentication" \
  -o context.md
```

<p>Download a standalone binary from <a href="https://github.com/khanhtq29vn/contextcraft/releases">GitHub Releases</a>, or follow the <Link to="/docs/getting-started/installation/">installation guide</Link>.</p>

  </CodeTab>
  <CodeTab label="Python">

```sh title="Install"
uv add contextcraft-ai
```

```python title="example.py"
from contextcraft import Config, Engine

with Engine(Config(budget_tokens=8000)) as engine:
    artifact = engine.run(".")

print(artifact.content)
```

<p>See the <Link to="/docs/python/quickstart/">Python guide</Link> or browse the <Link to="/api-references/python/">API reference</Link>.</p>

  </CodeTab>
</CodeTabs>
</section>

<section aria-labelledby="home-detail">
  <header>
    <h2 id="home-detail">One budget. Room for the right detail.</h2>
    <p>Keep the implementation you’re working on and the interfaces around it. Less relevant files can contribute an outline or a path, leaving space for useful context.</p>
  </header>
  <dl>
    <div><dt>Full source</dt><dd>The complete source, with secret protection applied.</dd></div>
    <div><dt>Skeleton</dt><dd>Structure and documentation, with implementation bodies removed.</dd></div>
    <div><dt>Signatures</dt><dd>A compact declaration outline.</dd></div>
    <div><dt>Tree</dt><dd>A path in the repository listing.</dd></div>
  </dl>
</section>

<section aria-labelledby="home-protection" data-layout="split">
  <header>
    <h2 id="home-protection">Keep sensitive source out of the output.</h2>
    <p>Potential secrets are redacted by default, and sensitive files stay path-only.</p>
  </header>
  <div>
    <p>Use block mode when findings should stop generation, and review the result before sharing it.</p>
    <Link to="/docs/guides/secrets/">Read about secret protection</Link>
  </div>
</section>
