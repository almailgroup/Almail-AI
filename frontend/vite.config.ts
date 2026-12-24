import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";

export default defineConfig({
  // Relative paths, so the build works at a domain root or under /Almail-AI/.
  base: "./",
  plugins: [react()],
  // The highlighting and math chunk is big, but it loads after the app is up.
  build: { chunkSizeWarningLimit: 700 },
});
