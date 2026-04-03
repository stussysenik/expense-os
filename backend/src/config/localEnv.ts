import { existsSync, readFileSync } from "node:fs";
import path from "node:path";

export interface LoadLocalEnvOptions {
  env?: NodeJS.ProcessEnv;
  filePath?: string;
}

export function loadLocalEnvFile(options: LoadLocalEnvOptions = {}): boolean {
  const env = options.env ?? process.env;
  const filePath = options.filePath ?? resolveLocalEnvPath();

  if (!filePath || !existsSync(filePath)) {
    return false;
  }

  const parsed = parseEnvFile(readFileSync(filePath, "utf8"));
  mergeMissingValues(env, parsed);
  hydratePlaidSecretAlias(env);
  return true;
}

function resolveLocalEnvPath(): string | undefined {
  const candidates = [
    path.resolve(process.cwd(), ".env.local"),
    path.resolve(process.cwd(), "..", ".env.local")
  ];

  return candidates.find((candidate) => existsSync(candidate));
}

function mergeMissingValues(target: NodeJS.ProcessEnv, source: Record<string, string>): void {
  for (const [key, value] of Object.entries(source)) {
    if (target[key] === undefined || target[key] === "") {
      target[key] = value;
    }
  }
}

function hydratePlaidSecretAlias(env: NodeJS.ProcessEnv): void {
  if (isPopulated(env.PLAID_SECRET)) {
    return;
  }

  const mode = normalizePlaidEnv(env.PLAID_ENV);
  const aliasKey = `PLAID_${mode.toUpperCase()}_SECRET`;
  const aliasValue = env[aliasKey];

  if (isPopulated(aliasValue)) {
    env.PLAID_SECRET = aliasValue;
  }
}

function normalizePlaidEnv(value: string | undefined): "sandbox" | "development" | "production" {
  switch (value?.trim().toLowerCase()) {
    case "development":
      return "development";
    case "production":
      return "production";
    default:
      return "sandbox";
  }
}

function isPopulated(value: string | undefined): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function parseEnvFile(contents: string): Record<string, string> {
  const result: Record<string, string> = {};
  const lines = contents.split(/\r?\n/);

  for (const rawLine of lines) {
    const line = rawLine.trim();
    if (!line || line.startsWith("#")) {
      continue;
    }

    const entry = line.startsWith("export ") ? line.slice(7).trim() : line;
    const equalsIndex = entry.indexOf("=");
    if (equalsIndex <= 0) {
      continue;
    }

    const key = entry.slice(0, equalsIndex).trim();
    if (!key) {
      continue;
    }

    result[key] = parseValue(entry.slice(equalsIndex + 1));
  }

  return result;
}

function parseValue(rawValue: string): string {
  const trimmed = rawValue.trimStart();

  if (trimmed.startsWith("\"") || trimmed.startsWith("'")) {
    const quote = trimmed[0];
    let value = "";
    let escaped = false;

    for (let index = 1; index < trimmed.length; index += 1) {
      const character = trimmed[index];

      if (escaped) {
        value += decodeEscape(character);
        escaped = false;
        continue;
      }

      if (character === "\\") {
        escaped = true;
        continue;
      }

      if (character === quote) {
        return value;
      }

      value += character;
    }

    return value;
  }

  const commentIndex = trimmed.search(/\s#/);
  const value = commentIndex >= 0 ? trimmed.slice(0, commentIndex) : trimmed;
  return value.trimEnd();
}

function decodeEscape(character: string): string {
  switch (character) {
    case "n":
      return "\n";
    case "r":
      return "\r";
    case "t":
      return "\t";
    case "\\":
      return "\\";
    case "\"":
      return "\"";
    case "'":
      return "'";
    default:
      return character;
  }
}
