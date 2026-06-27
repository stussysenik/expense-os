import { defineSchema, defineTable } from "convex/server";
import { v } from "convex/values";

/**
 * Convex schema for the secure finance hub.
 *
 * Every user-owned table carries a `userId` reference so queries/mutations can
 * enforce per-user isolation (see convex-backend spec). Secrets (Plaid access
 * tokens, TOTP secrets) are stored only as the `EncryptedBlob` shape produced by
 * `convex/lib/encryption.ts` — never plaintext.
 */

// Envelope-encrypted secret. Mirrors the serialized shape from lib/encryption.ts
// (Web Crypto AES-GCM appends the auth tag to each ciphertext).
const encryptedBlob = v.object({
  ciphertext: v.string(),
  iv: v.string(),
  wrappedKey: v.string(),
  keyIv: v.string()
});

// Plaid-Layer-permissioned identity, captured at phone login. Every field is
// optional because Layer returns only what the user has shared with Plaid.
const layerIdentity = v.object({
  firstName: v.optional(v.string()),
  lastName: v.optional(v.string()),
  email: v.optional(v.string()),
  street: v.optional(v.string()),
  street2: v.optional(v.string()),
  city: v.optional(v.string()),
  region: v.optional(v.string()),
  postalCode: v.optional(v.string()),
  country: v.optional(v.string()),
  dateOfBirth: v.optional(v.string())
});

export default defineSchema({
  users: defineTable({
    // Optional: phone-login (Plaid Layer) users may have no email and no password.
    // Email/password accounts still set both; `by_email` lookups are unaffected.
    email: v.optional(v.string()),
    // Argon2id/scrypt hash — never the plaintext password. Absent for phone-only users.
    passwordHash: v.optional(v.string()),
    emailVerified: v.boolean(),
    // Plaid-verified phone number (E.164). Present for Layer-login users; the
    // Layer OTP that Plaid runs is what proves ownership, so this is trusted.
    phoneNumber: v.optional(v.string()),
    phoneVerified: v.optional(v.boolean()),
    // Identity Plaid Layer returned for this user (name/email/address/DOB).
    identity: v.optional(layerIdentity),
    // TOTP second factor. Absent until enrollment; secret stored encrypted.
    // While enrolling, the secret is present but `totpEnabled` is still false.
    totpSecret: v.optional(encryptedBlob),
    totpEnabled: v.boolean(),
    // Last TOTP counter step consumed at sign-in — rejects code replay within a step.
    totpLastUsedStep: v.optional(v.number()),
    createdAt: v.number()
  })
    .index("by_email", ["email"])
    .index("by_phone", ["phoneNumber"]),

  sessions: defineTable({
    userId: v.id("users"),
    // SHA-256 hash of the opaque bearer token; raw token only ever lives on the client.
    tokenHash: v.string(),
    // Authentication assurance level: "aal1" = password only, "aal2" = 2FA completed.
    assuranceLevel: v.union(v.literal("aal1"), v.literal("aal2")),
    expiresAt: v.number(),
    createdAt: v.number()
  })
    .index("by_token", ["tokenHash"])
    .index("by_user", ["userId"]),

  // Single-use, time-limited tokens for email verification and password reset
  // (task 2.5). Only the SHA-256 hash of the token is stored; the raw token is
  // emailed to the user and never persisted. `usedAt` makes each token single-use.
  authTokens: defineTable({
    userId: v.id("users"),
    tokenHash: v.string(),
    purpose: v.union(v.literal("emailVerify"), v.literal("passwordReset")),
    expiresAt: v.number(),
    usedAt: v.optional(v.number())
  })
    .index("by_hash", ["tokenHash"])
    .index("by_user", ["userId"]),

  // Single-use recovery codes (hashes only), usable in place of a TOTP code.
  recoveryCodes: defineTable({
    userId: v.id("users"),
    codeHash: v.string(),
    usedAt: v.optional(v.number())
  }).index("by_user", ["userId"]),

  // Per-key failure lockout for auth attempts (sign-in, TOTP verify). See lib/rateLimit.ts.
  authAttempts: defineTable({
    key: v.string(), // e.g. "signin:<email>" or "totp:<userId>"
    failures: v.number(),
    windowStart: v.number(),
    lockedUntil: v.optional(v.number())
  }).index("by_key", ["key"]),

  plaidItems: defineTable({
    userId: v.id("users"),
    itemId: v.string(),
    institutionId: v.string(),
    institutionName: v.optional(v.string()),
    // Plaid access token, envelope-encrypted at rest.
    accessToken: encryptedBlob,
    // Cursor for incremental /transactions/sync.
    transactionsCursor: v.optional(v.string()),
    linkedAt: v.number()
  })
    .index("by_user", ["userId"])
    .index("by_item", ["itemId"]),

  accounts: defineTable({
    userId: v.id("users"),
    itemId: v.string(),
    accountId: v.string(),
    name: v.string(),
    kind: v.string(),
    currentBalance: v.optional(v.number()),
    statementBalance: v.optional(v.number()),
    minimumDue: v.optional(v.number()),
    dueDate: v.optional(v.string()),
    creditLimit: v.optional(v.number()),
    currencyCode: v.optional(v.string()),
    // Plaid `is_overdue` — drives the overdue component of the derived score.
    overdue: v.optional(v.boolean()),
    // Plaid `last_statement_issue_date` (YYYY-MM-DD) — start of the statement-period spend window.
    lastStatementDate: v.optional(v.string()),
    updatedAt: v.number()
  })
    .index("by_user", ["userId"])
    .index("by_account", ["accountId"]),

  transactions: defineTable({
    userId: v.id("users"),
    accountId: v.string(),
    transactionId: v.string(),
    amount: v.number(),
    isoCurrencyCode: v.optional(v.string()),
    date: v.string(),
    name: v.string(),
    category: v.optional(v.array(v.string())),
    pending: v.boolean(),
    // True for payments/transfers, which are excluded from spend aggregation.
    excludedFromSpend: v.boolean()
  })
    .index("by_user", ["userId"])
    .index("by_account", ["accountId"])
    .index("by_user_and_date", ["userId", "date"])
    .index("by_transaction", ["transactionId"])
});
