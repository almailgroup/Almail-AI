import { defineConfig, devices } from "@playwright/test";

export default defineConfig({
  testDir: "tests",
  fullyParallel: true,
  workers: 4,
  // Test machines have no graphics card, so only the test about motion turns it on.
  use: { baseURL: "http://localhost:4173", contextOptions: { reducedMotion: "reduce" } },
  webServer: { command: "npm run build && npm run preview -- --port 4173 --strictPort", port: 4173, reuseExistingServer: false },
  projects: [
    { name: "desktop", use: { ...devices["Desktop Chrome"], permissions: ["clipboard-read", "clipboard-write"] } },
    { name: "phone", use: { ...devices["Pixel 7"], permissions: ["clipboard-read", "clipboard-write"] } },
  ],
});
