import type { JSX } from "@solidjs/web";
import type { MDXComponents } from "@pinanek/docskit/mdx";
import { createContext, createMemo, createSignal, createUniqueId, For, useContext } from "solid-js";
import styles from "./code-tabs.module.css";

type CodeTabDefinition = {
  label: string;
  language?: string;
  title?: string;
};

const languageNames: Partial<Record<string, string>> = {
  c: "C",
  cpp: "C++",
  javascript: "JavaScript",
  js: "JavaScript",
  jsx: "JSX",
  typescript: "TypeScript",
  ts: "TypeScript",
  tsx: "TSX",
  python: "Python",
  py: "Python",
  rust: "Rust",
  rs: "Rust",
  markdown: "Markdown",
  md: "Markdown",
  html: "HTML",
  css: "CSS",
  json: "JSON",
  sh: "Shell",
  bash: "Bash",
  text: "Plain text",
};

const TabsContext = createContext<{
  selected: () => CodeTabDefinition | undefined;
  triggerId: (label: string) => string;
  panelId: (label: string) => string;
}>();

export function CodeTabs(props: {
  tabs: readonly CodeTabDefinition[];
  label?: string;
  children: JSX.Element;
}) {
  const id = createUniqueId();
  const triggerId = (label: string) => `${id}-tab-${encodeURIComponent(label)}`;
  const panelId = (label: string) => `${id}-panel-${encodeURIComponent(label)}`;
  const [value, setValue] = createSignal<string>();
  const selected = createMemo(
    () => props.tabs.find((tab) => tab.label === value()) ?? props.tabs[0],
  );
  const detail = () => {
    const tab = selected();
    if (!tab) return "";
    const language = tab.language ?? "text";
    return tab.title || (languageNames[language] ?? language);
  };

  function moveFocus(event: KeyboardEvent & { currentTarget: HTMLButtonElement }) {
    const triggers = Array.from(
      event.currentTarget.parentElement?.querySelectorAll<HTMLButtonElement>('[role="tab"]') ?? [],
    );
    const index = triggers.indexOf(event.currentTarget);
    if (index < 0) return;

    let next: number;
    switch (event.key) {
      case "Home":
        next = 0;
        break;
      case "End":
        next = triggers.length - 1;
        break;
      case "ArrowLeft":
      case "ArrowRight": {
        const rtl = getComputedStyle(event.currentTarget).direction === "rtl";
        const forward = (event.key === "ArrowRight") !== rtl;
        next = index + (forward ? 1 : -1);
        break;
      }
      default:
        return;
    }

    event.preventDefault();
    triggers[next]?.focus();
  }

  return (
    <TabsContext value={{ selected, triggerId, panelId }}>
      <div class={styles.root}>
        <div class={styles.header}>
          <div class={styles.list} role="tablist" aria-label={props.label ?? "Code examples"}>
            <For each={props.tabs}>
              {(tab) => {
                const active = () => selected()?.label === tab.label;
                return (
                  <button
                    class={styles.tab}
                    type="button"
                    role="tab"
                    id={triggerId(tab.label)}
                    aria-controls={panelId(tab.label)}
                    aria-selected={active() ? "true" : "false"}
                    tabindex={active() ? 0 : -1}
                    onFocus={() => setValue(tab.label)}
                    onClick={() => setValue(tab.label)}
                    onKeyDown={moveFocus}
                  >
                    {tab.label}
                  </button>
                );
              }}
            </For>
          </div>
          <span class={styles.detail} title={detail()}>
            {detail()}
          </span>
        </div>
        {props.children}
      </div>
    </TabsContext>
  );
}

export function CodeTab(props: { label: string; children: JSX.Element }) {
  const tabs = useContext(TabsContext);
  if (!tabs) throw new Error("CodeTab must be inside CodeTabs");

  return (
    <div
      class={styles.panel}
      role="tabpanel"
      id={tabs.panelId(props.label)}
      aria-labelledby={tabs.triggerId(props.label)}
      hidden={tabs.selected()?.label !== props.label}
      tabindex={0}
    >
      {props.children}
    </div>
  );
}

export default { CodeTab, CodeTabs } satisfies MDXComponents;
