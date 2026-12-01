import { components } from "@pinanek/docskit/mdx";
import { Metadata } from "@pinanek/docskit/metadata";
import { Download } from "lucide-react";
import styles from "./logos.module.css";

const assets = [
  { name: "Logo", file: "contextcraft-logo", width: 688, height: 160 },
  { name: "Icon", file: "contextcraft-icon", width: 160, height: 160 },
] as const;
const appearances = ["light", "dark"] as const;

export default function LogosPage() {
  const { img: Image, a: AssetLink } = components;

  return (
    <div className={styles.page}>
      <Metadata
        title="Logos"
        description="Download ContextCraft logos and icons in SVG format for light and dark backgrounds."
        path="/logos/"
      />
      <header className={styles.header}>
        <h1>Logos</h1>
        <p>
          Download the ContextCraft logo and icon as SVGs, with variants for light and dark
          backgrounds.
        </p>
      </header>
      {assets.map(({ name, file, width, height }) => (
        <section key={file} className={styles.section} aria-labelledby={file}>
          <h2 id={file}>{name}</h2>
          <div className={styles.assets}>
            {appearances.map((appearance) => {
              const filename = `${file}-${appearance}.svg`;
              const label = `${appearance === "light" ? "Light" : "Dark"} background`;
              return (
                <figure key={appearance}>
                  <div className={styles.preview} data-appearance={appearance}>
                    <Image
                      className={name === "Logo" ? styles.logo : styles.icon}
                      src={`/logos/${filename}`}
                      alt={`ContextCraft ${name.toLowerCase()} for ${appearance} backgrounds`}
                      width={width}
                      height={height}
                    />
                  </div>
                  <figcaption className={styles.caption}>
                    <span>{label}</span>
                    <AssetLink
                      href={`/logos/${filename}`}
                      download={filename}
                      aria-label={`Download ${name.toLowerCase()} for ${appearance} backgrounds (SVG)`}
                    >
                      <Download size={16} aria-hidden="true" />
                      Download SVG
                    </AssetLink>
                  </figcaption>
                </figure>
              );
            })}
          </div>
        </section>
      ))}
    </div>
  );
}
