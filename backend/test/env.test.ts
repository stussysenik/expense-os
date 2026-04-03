import { describe, expect, it } from "vitest";
import { parseEnv } from "../src/config/env.js";
import { loadLocalEnvFile } from "../src/config/localEnv.js";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import os from "node:os";

describe("parseEnv", () => {
  it("accepts sandbox mode without plaid credentials", () => {
    const env = parseEnv({});

    expect(env.PLAID_ENV).toBe("sandbox");
    expect(env.PORT).toBe(3000);
  });

  it("rejects partial plaid credentials", () => {
    expect(() => parseEnv({ PLAID_CLIENT_ID: "client-only" })).toThrow(
      /PLAID_CLIENT_ID and PLAID_SECRET must either both be set or both be omitted/
    );
  });

  it("requires plaid credentials in live env modes", () => {
    expect(() => parseEnv({ PLAID_ENV: "production" })).toThrow(
      /PLAID_ENV set to development or production requires PLAID_CLIENT_ID and PLAID_SECRET/
    );
  });

  it("hydrates PLAID_SECRET from PLAID_SANDBOX_SECRET in local env files", () => {
    const directory = mkdtempSync(path.join(os.tmpdir(), "expenseos-env-"));
    const filePath = path.join(directory, ".env.local");

    writeFileSync(
      filePath,
      [
        "PLAID_CLIENT_ID=local-client",
        "PLAID_SANDBOX_SECRET=local-sandbox-secret",
        "PLAID_REDIRECT_URI=https://example.com/plaid",
        "PLAID_WEBHOOK_URL=https://example.com/webhook"
      ].join("\n")
    );

    const env = {
      PLAID_ENV: "sandbox"
    } satisfies NodeJS.ProcessEnv;

    try {
      expect(loadLocalEnvFile({ env, filePath })).toBe(true);
      expect(env.PLAID_CLIENT_ID).toBe("local-client");
      expect(env.PLAID_SECRET).toBe("local-sandbox-secret");
      expect(env.PLAID_REDIRECT_URI).toBe("https://example.com/plaid");
      expect(env.PLAID_WEBHOOK_URL).toBe("https://example.com/webhook");
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  });

  it("does not override existing process values when loading a local env file", () => {
    const directory = mkdtempSync(path.join(os.tmpdir(), "expenseos-env-"));
    const filePath = path.join(directory, ".env.local");

    writeFileSync(
      filePath,
      [
        "PLAID_CLIENT_ID=file-client",
        "PLAID_SANDBOX_SECRET=file-sandbox-secret"
      ].join("\n")
    );

    const env = {
      PLAID_CLIENT_ID: "existing-client",
      PLAID_ENV: "sandbox"
    } satisfies NodeJS.ProcessEnv;

    try {
      expect(loadLocalEnvFile({ env, filePath })).toBe(true);
      expect(env.PLAID_CLIENT_ID).toBe("existing-client");
      expect(env.PLAID_SECRET).toBe("file-sandbox-secret");
    } finally {
      rmSync(directory, { recursive: true, force: true });
    }
  });
});
