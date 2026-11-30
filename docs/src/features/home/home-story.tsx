"use client";

import { CodeBlock } from "#/mdx/code-block";
import { CodeTab, CodeTabs } from "#/mdx/code-tabs";
import { FileCode2, FileText, Network } from "lucide-react";
import { Fragment, useEffect, useRef, useState } from "react";
import sample from "./sample.json";
import styles from "./repository-story.module.css";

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

function SourceLines({ source }: { source: string }) {
  return (
    <code>
      {source.split("\n").map((line, index) => (
        <Fragment key={index}>
          {index > 0 && "\n"}
          <span className="syntax-line">{line}</span>
        </Fragment>
      ))}
    </code>
  );
}

function ArtifactPreview() {
  return (
    <div className={styles.decoded}>
      <p className={styles.previewLabel}>Selected source, by file</p>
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
            <CodeTab key={file.path} label={file.path}>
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
      <details className={styles.raw}>
        <summary>Complete JSON artifact</summary>
        <p>Copy the original JSON output, including all paths and selected source.</p>
        <CodeBlock data-code={sample.artifact} data-language="json" data-title="context.json">
          <SourceLines source={sample.artifact} />
        </CodeBlock>
      </details>
    </div>
  );
}

function Selection({ phase, inline = false }: { phase: number; inline?: boolean }) {
  const preview = previews[phase]!;
  const source = preview.source.replace(/\n$/, "");

  return (
    <div className={styles.selection} data-phase={phase}>
      <header className={styles.request}>
        <h3>Example repository</h3>
        <p>
          <span>Focus</span> <code>authentication</code>
          <span>Budget</span> <code>{sample.budget} tokens</code>
        </p>
      </header>
      {(!inline || phase === 0 || phase === 2) && (
        <div className={styles.files}>
          <div className={styles.fileHeading}>
            <span>Repository files</span>
            <span>{phase >= 2 ? "Selected detail" : "6 files"}</span>
          </div>
          <ul>
            {sample.files.map((file) => (
              <li
                key={file.path}
                data-relevant={
                  (phase >= 1 && ["app/auth.py", "app/session.py"].includes(file.path)) || undefined
                }
              >
                {phase >= 2 && file.tier === "TREE" ? (
                  <FileText size={16} aria-hidden="true" />
                ) : (
                  <FileCode2 size={16} aria-hidden="true" />
                )}
                <code>{file.path}</code>
                <span className={styles.tier}>
                  {phase >= 2
                    ? file.tier
                    : phase >= 1 && file.path === "app/auth.py"
                      ? "Focus"
                      : phase >= 1 && file.path === "app/session.py"
                        ? "Dependency"
                        : ""}
                </span>
              </li>
            ))}
          </ul>
        </div>
      )}
      {phase === 1 && (
        <p className={styles.dependency}>
          <Network size={16} aria-hidden="true" />
          <code>app/auth.py → app/session.py</code>
        </p>
      )}
      {phase === 3 ? (
        <ArtifactPreview />
      ) : (
        <div className={styles.preview}>
          <CodeBlock data-code={source} data-language={preview.language} data-title={preview.title}>
            <SourceLines source={source} />
          </CodeBlock>
        </div>
      )}
      {phase >= 2 && (
        <p className={styles.result}>
          <span>Complete artifact</span>
          <strong>
            {sample.tokens} / {sample.budget} tokens
          </strong>
        </p>
      )}
    </div>
  );
}

export function HomeStory() {
  const [phase, setPhase] = useState(0);
  const sections = useRef<(HTMLElement | null)[]>([]);

  useEffect(() => {
    const media = window.matchMedia(desktopStory);
    let frame: number | undefined;
    const measure = () => {
      frame = undefined;
      let next = 0;
      if (media.matches) {
        for (const [index, section] of sections.current.entries()) {
          if (!section || section.getBoundingClientRect().top > window.innerHeight * 0.42) break;
          next = index;
        }
      }
      setPhase((previous) => (previous === next ? previous : next));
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
  }, []);

  return (
    <section className={styles.story} aria-labelledby="context-story-title">
      <header className={styles.heading}>
        <h2 id="context-story-title">One task. The context it needs.</h2>
      </header>
      <div className={styles.layout}>
        <div className={styles.chapters}>
          {chapters.map((chapter, index) => (
            <article
              className={styles.chapter}
              key={chapter.label}
              aria-current={phase === index ? "step" : undefined}
              ref={(element) => {
                sections.current[index] = element;
              }}
            >
              <div className={styles.chapterText}>
                <h3>{chapter.title}</h3>
                <p>{chapter.description}</p>
              </div>
              <div className={styles.inline}>
                <Selection phase={index} inline />
              </div>
            </article>
          ))}
        </div>
        <div className={styles.stage} data-chapter={phase}>
          <ol className={styles.progress} aria-label="Context selection progress">
            {chapters.map((chapter, index) => (
              <li key={chapter.label} aria-current={phase === index ? "step" : undefined}>
                {chapter.label}
              </li>
            ))}
          </ol>
          <Selection phase={phase} />
        </div>
      </div>
    </section>
  );
}
