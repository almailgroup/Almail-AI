// Copies the build to the repository root, which is what GitHub Pages serves.
// Run through `npm run deploy`, then commit the result.
import { cpSync, rmSync } from "node:fs";

const root = new URL("../../", import.meta.url);
const dist = new URL("../dist/", import.meta.url);

// Old hashed files would pile up otherwise.
rmSync(new URL("assets/", root), { recursive: true, force: true });
cpSync(dist, root, { recursive: true });

console.log("Site copied to the repository root. Commit and push to publish.");
