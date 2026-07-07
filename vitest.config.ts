import { defineConfig } from "vitest/config";

// Only the Appwrite Function rollup math is unit-tested (the product's owed-now
// number). The other Functions are thin adapters and need no unit tests.
export default defineConfig({
  test: {
    include: ["appwrite/functions/**/*.test.ts"],
    environment: "node"
  }
});
