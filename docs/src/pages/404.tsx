import { Metadata } from "#/components/metadata";
import { Link } from "#/components/navigation-link";
import styles from "#/features/documentation/layout.module.css";
import prose from "#/mdx/prose.module.css";
export default function NotFound() {
  return (
    <section className={`${styles.content} ${prose.prose}`}>
      <Metadata title="Page not found" />
      <h1>This page isn’t here.</h1>
      <p>
        The documentation may have moved. Start with the overview or search for the topic you need.
      </p>
      <Link to="/docs/">Open documentation</Link>
    </section>
  );
}
export const getConfig = async () => ({ render: "static" }) as const;
