import { spawnSync } from "node:child_process";
import { cpSync, mkdirSync } from "node:fs";
import { createRequire, findPackageJSON } from "node:module";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const directory = dirname(fileURLToPath(import.meta.url));
const root = resolve(directory, "..");
mkdirSync(join(directory, "public"), { recursive: true });
cpSync(join(root, "logos"), join(directory, "public/logos"), {
  recursive: true,
});

mkdirSync(join(directory, "public/licenses"), { recursive: true });

const requireDocs = createRequire(import.meta.resolve("@pinanek/docskit"));
const docskitPackage = findPackageJSON("@pinanek/docskit", import.meta.url);
if (!docskitPackage) throw new Error("Cannot locate the Docskit package");

cpSync(join(dirname(docskitPackage), "LICENSE"), join(directory, "public/licenses/docskit.txt"));

for (const font of ["hanken-grotesk", "jetbrains-mono"]) {
  cpSync(
    join(dirname(requireDocs.resolve(`@fontsource-variable/${font}/package.json`)), "LICENSE"),
    join(directory, "public/licenses", `${font}.txt`),
  );
}

for (const script of ["generate_api.py", "generate_languages.py"]) {
  const result = spawnSync(
    "uv",
    ["run", "--locked", "--only-group", "docs", "python", `docs/${script}`],
    {
      cwd: root,
      stdio: "inherit",
      env: { ...process.env, UV_PROJECT_ENVIRONMENT: join(root, ".venv-docs") },
    },
  );
  if (result.error) throw result.error;
  if (result.status !== 0) process.exit(result.status ?? 1);
}
