import { Metadata } from "@pinanek/docskit/metadata";
import { Link } from "@pinanek/docskit/link";
import { components } from "@pinanek/docskit/mdx";
import codeTabs from "../../components/code-tabs";
import { site } from "../../site";
import { HomeStory } from "./home-story";
import HomeResources from "./resources.md";
import styles from "./home.module.css";

export default function Home() {
  return (
    <div class={styles.home}>
      <Metadata />
      <header class={styles.intro}>
        <h1>Give your model the code that matters.</h1>
        <p>
          Rank your repository by relevance and dependencies, then fit the useful source into an
          exact token budget.
        </p>
        <p>A native CLI and a typed Python SDK, powered by Zig.</p>
        <div class={styles.actions}>
          <Link to="/docs/getting-started/quickstart/">Start with the CLI</Link>
          <Link to="/docs/python/quickstart/">Use the Python SDK</Link>
        </div>
      </header>

      <HomeStory />

      <div class={styles.resources}>
        <HomeResources components={{ ...components, ...codeTabs, Link }} />
      </div>

      <section class={styles.closing} aria-labelledby="home-start">
        <h2 id="home-start">Start with your next question.</h2>
        <p>
          Choose a repository, describe the task, and decide how much context to give your model.
        </p>
        <Link to="/docs/getting-started/quickstart/">Generate your first context</Link>
        <nav class={styles.references} aria-label="More ways to start">
          <a href={site.releases}>Native CLI downloads</a>
          <Link to="/api-references/python/">Python API</Link>
        </nav>
      </section>
    </div>
  );
}
