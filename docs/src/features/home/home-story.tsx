import FileCodeCorner from "@lucide/solid/icons/file-code-corner";
import FileText from "@lucide/solid/icons/file-text";
import Network from "@lucide/solid/icons/network";
import { components } from "@pinanek/docskit/mdx";
import { createMemo, createSignal, For, onSettled, Show } from "solid-js";
import { CodeTab, CodeTabs } from "../../components/code-tabs";
import sample from "./sample.json";
import styles from "./repository-story.module.css";

const { pre: CodeBlock } = components;

const chapters = [
  {
    label: "Repository",
    title: "The task is smaller than the repository.",
    description:
      "You’re working on authentication. The repository also contains HTTP routes, application settings, reports, and export tools. Pasting it all spends tokens on code the task doesn’t need.",
  },
  {
    label: "Focus",
    title: "Keep the code that explains the change.",
    description:
      "Focus on authentication. ContextCraft ranks the authentication module and follows its Session dependency, keeping the interface you need to understand the change.",
  },
  {
    label: "Detail",
    title: "Spend the budget on useful detail.",
    description:
      "Authentication and sessions keep their full source. Routes become a skeleton, export helpers keep signatures, and the report module contributes only its path. The selection uses the engine’s actual output for this example.",
  },
  {
    label: "Context",
    title: "Take the context, within budget.",
    description: `The complete JSON artifact uses ${sample.tokens} of ${sample.budget} cl100k_base tokens, including paths and framing. Copy it as input for your model, or generate your own with the CLI.`,
  },
] as const;

const output = JSON.parse(sample.artifact) as {
  context: { path: string; content: string; language: string; tier: string }[];
};
const detail = (path: string) => output.context.find((file) => file.path === path)!.content;
const previews = [
  { title: "app/auth.py · source", language: "python", source: sample.source },
  { title: "app/session.py · dependency", language: "python", source: detail("app/session.py") },
  { title: "tools/export.py · signatures", language: "python", source: detail("tools/export.py") },
  { title: "context.json · complete artifact", language: "json", source: sample.artifact },
] as const;
const desktopStory =
  "(min-width: 1152px) and (min-height: 768px) and (prefers-reduced-motion: no-preference)";

function SourceLines(props: { source: string }) {
  return (
    <code>
      <For each={props.source.split("\n")}>
        {(line, index) => (
          <>
            {index() > 0 && "\n"}
            <span class="syntax-line">{line}</span>
          </>
        )}
      </For>
    </code>
  );
}

function ArtifactPreview() {
  return (
    <div class={styles.decoded}>
      <p class={styles.previewLabel}>Selected source, by file</p>
      <CodeTabs
        label="Selected context files"
        tabs={output.context.map((file) => ({
          label: file.path,
          language: file.language,
          title: file.tier,
        }))}
      >
        {output.context.map((file) => {
          const source = file.content.replace(/\n$/, "");
          return (
            <CodeTab label={file.path}>
              <CodeBlock
                data-code={source}
                data-language={file.language}
                data-title={`${file.path} · ${file.tier}`}
              >
                <SourceLines source={source} />
              </CodeBlock>
            </CodeTab>
          );
        })}
      </CodeTabs>
    </div>
  );
}

function Selection(props: { phase: number; inline?: boolean }) {
  const preview = createMemo(() => previews[props.phase]!, { name: "storyPreview" });
  const source = createMemo(() => preview().source.replace(/\n$/, ""), { name: "storySource" });

  return (
    <div class={styles.selection} data-phase={props.phase}>
      <header class={styles.request}>
        <h3>Example repository</h3>
        <p>
          <span>Focus</span> <code>authentication</code>
          <span>Budget</span> <code>{sample.budget} tokens</code>
        </p>
      </header>
      <Show when={!props.inline || props.phase === 0 || props.phase === 2}>
        <div class={styles.files}>
          <div class={styles.fileHeading}>
            <span>Repository files</span>
            <span>{props.phase >= 2 ? "Selected detail" : "6 files"}</span>
          </div>
          <ul>
            {sample.files.map((file) => (
              <li
                data-relevant={
                  (props.phase >= 1 && ["app/auth.py", "app/session.py"].includes(file.path)) ||
                  undefined
                }
              >
                <Show
                  when={props.phase >= 2 && file.tier === "TREE"}
                  fallback={<FileCodeCorner size={16} aria-hidden="true" />}
                >
                  <FileText size={16} aria-hidden="true" />
                </Show>
                <code>{file.path}</code>
                <span class={styles.tier}>
                  {props.phase >= 2
                    ? file.tier
                    : props.phase >= 1 && file.path === "app/auth.py"
                      ? "Focus"
                      : props.phase >= 1 && file.path === "app/session.py"
                        ? "Dependency"
                        : ""}
                </span>
              </li>
            ))}
          </ul>
        </div>
      </Show>
      <Show when={props.phase === 1}>
        <p class={styles.dependency}>
          <Network size={16} aria-hidden="true" />
          <code>app/auth.py → app/session.py</code>
        </p>
      </Show>
      <Show
        when={props.phase === 3}
        fallback={
          <div class={styles.preview}>
            <CodeBlock
              data-code={source()}
              data-language={preview().language}
              data-title={preview().title}
            >
              <SourceLines source={source()} />
            </CodeBlock>
          </div>
        }
      >
        <ArtifactPreview />
      </Show>
      <Show when={props.phase >= 2}>
        <p class={styles.result}>
          <span>Complete artifact</span>
          <strong>
            {sample.tokens} / {sample.budget} tokens
          </strong>
        </p>
      </Show>
    </div>
  );
}

export function HomeStory() {
  const [phase, setPhase] = createSignal(0, { name: "storyPhase" });
  const sections: HTMLElement[] = [];

  onSettled(() => {
    const media = window.matchMedia(desktopStory);
    let frame: number | undefined;
    const measure = () => {
      frame = undefined;
      let next = 0;
      if (media.matches) {
        for (const [index, section] of sections.entries()) {
          if (!section || section.getBoundingClientRect().top > window.innerHeight * 0.42) break;
          next = index;
        }
      }
      setPhase(next);
    };
    const schedule = () => {
      if (frame === undefined) frame = requestAnimationFrame(measure);
    };
    schedule();
    window.addEventListener("scroll", schedule, { passive: true });
    window.addEventListener("resize", schedule);
    media.addEventListener("change", schedule);
    return () => {
      if (frame !== undefined) cancelAnimationFrame(frame);
      window.removeEventListener("scroll", schedule);
      window.removeEventListener("resize", schedule);
      media.removeEventListener("change", schedule);
    };
  });

  return (
    <section class={styles.story} aria-labelledby="context-story-title">
      <header class={styles.heading}>
        <h2 id="context-story-title">One task. The context it needs.</h2>
      </header>
      <div class={styles.layout}>
        <div class={styles.chapters}>
          {chapters.map((chapter, index) => (
            <article
              class={styles.chapter}
              aria-current={phase() === index ? "step" : undefined}
              ref={(element) => {
                sections[index] = element;
              }}
            >
              <div class={styles.chapterText}>
                <h3>{chapter.title}</h3>
                <p>{chapter.description}</p>
              </div>
              <div class={styles.inline}>
                <Selection phase={index} inline />
              </div>
            </article>
          ))}
        </div>
        <div class={styles.stage} data-chapter={phase()}>
          <ol class={styles.progress} aria-label="Context selection progress">
            {chapters.map((chapter, index) => (
              <li aria-current={phase() === index ? "step" : undefined}>{chapter.label}</li>
            ))}
          </ol>
          <Selection phase={phase()} />
        </div>
      </div>
    </section>
  );
}
