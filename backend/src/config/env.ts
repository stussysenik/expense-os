import { z } from "zod";
import { loadLocalEnvFile } from "./localEnv.js";

loadLocalEnvFile();

const envSchema = z
        .object({
                PORT: z.coerce.number().int().positive().default(3000),
                HOST: z.string().default("0.0.0.0"),
                APP_BASE_URL: z.string().url().default("http://localhost:3000"),
                IOS_DEVELOPER_TEAM_ID: z
                        .string()
                        .trim()
                        .min(1)
                        .default("Q7M42X7722"),
                IOS_APP_BUNDLE_ID: z
                        .string()
                        .trim()
                        .min(1)
                        .default("com.s3nik.expenseos"),
                PLAID_ENV: z
                        .enum(["sandbox", "development", "production"])
                        .default("sandbox"),
                PLAID_CLIENT_ID: z.string().trim().min(1).optional(),
                PLAID_SECRET: z.string().trim().min(1).optional(),
                DATABASE_URL: z.string().url().optional(),
                PLAID_REDIRECT_URI: z.string().url().optional(),
                PLAID_WEBHOOK_URL: z.string().url().optional(),
                KERNEL_URL: z.string().url().default("http://127.0.0.1:4100"),
                KERNEL_ENABLED: z.coerce.boolean().default(false),
                // Clerk — optional; when absent, middleware uses dev passthrough
                CLERK_PUBLISHABLE_KEY: z.string().trim().optional(),
                CLERK_SECRET_KEY: z.string().trim().optional(),
                CLERK_JWKS_URL: z.string().url().optional(),
                // AES-256-GCM key for Plaid access tokens (64 hex chars = 32 bytes)
                PLAID_TOKEN_ENCRYPTION_KEY: z
                        .string()
                        .regex(/^[0-9a-fA-F]{64}$/, "Must be 64 hex characters")
                        .optional(),
        })
        .superRefine((value, context) => {
                const hasClientId = Boolean(value.PLAID_CLIENT_ID);
                const hasSecret = Boolean(value.PLAID_SECRET);

                if (hasClientId !== hasSecret) {
                        context.addIssue({
                                code: "custom",
                                message: "PLAID_CLIENT_ID and PLAID_SECRET must either both be set or both be omitted.",
                                path: ["PLAID_CLIENT_ID"],
                        });
                }

                const requiresLivePlaidConfig = value.PLAID_ENV !== "sandbox";
                if (requiresLivePlaidConfig && !(hasClientId && hasSecret)) {
                        context.addIssue({
                                code: "custom",
                                message: "PLAID_ENV set to development or production requires PLAID_CLIENT_ID and PLAID_SECRET.",
                                path: ["PLAID_ENV"],
                        });
                }
        });

export function parseEnv(input: NodeJS.ProcessEnv = process.env) {
        return envSchema.parse(input);
}

export const env = parseEnv();

export const hasPlaidCredentials = Boolean(
        env.PLAID_CLIENT_ID && env.PLAID_SECRET,
);
