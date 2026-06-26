/* eslint-disable */
/**
 * Generated `api` utility.
 *
 * THIS CODE IS AUTOMATICALLY GENERATED.
 *
 * To regenerate, run `npx convex dev`.
 * @module
 */

import type * as auth from "../auth.js";
import type * as dashboard from "../dashboard.js";
import type * as health from "../health.js";
import type * as http from "../http.js";
import type * as lib_email from "../lib/email.js";
import type * as lib_encryption from "../lib/encryption.js";
import type * as lib_password from "../lib/password.js";
import type * as lib_paymentPlan from "../lib/paymentPlan.js";
import type * as lib_plaidClient from "../lib/plaidClient.js";
import type * as lib_plaidProjection from "../lib/plaidProjection.js";
import type * as lib_plaidWebhook from "../lib/plaidWebhook.js";
import type * as lib_rateLimit from "../lib/rateLimit.js";
import type * as lib_score from "../lib/score.js";
import type * as lib_spend from "../lib/spend.js";
import type * as lib_tokens from "../lib/tokens.js";
import type * as lib_totp from "../lib/totp.js";
import type * as lib_validation from "../lib/validation.js";
import type * as payments from "../payments.js";
import type * as plaid from "../plaid.js";
import type * as seed from "../seed.js";
import type * as twoFactor from "../twoFactor.js";

import type {
  ApiFromModules,
  FilterApi,
  FunctionReference,
} from "convex/server";

declare const fullApi: ApiFromModules<{
  auth: typeof auth;
  dashboard: typeof dashboard;
  health: typeof health;
  http: typeof http;
  "lib/email": typeof lib_email;
  "lib/encryption": typeof lib_encryption;
  "lib/password": typeof lib_password;
  "lib/paymentPlan": typeof lib_paymentPlan;
  "lib/plaidClient": typeof lib_plaidClient;
  "lib/plaidProjection": typeof lib_plaidProjection;
  "lib/plaidWebhook": typeof lib_plaidWebhook;
  "lib/rateLimit": typeof lib_rateLimit;
  "lib/score": typeof lib_score;
  "lib/spend": typeof lib_spend;
  "lib/tokens": typeof lib_tokens;
  "lib/totp": typeof lib_totp;
  "lib/validation": typeof lib_validation;
  payments: typeof payments;
  plaid: typeof plaid;
  seed: typeof seed;
  twoFactor: typeof twoFactor;
}>;

/**
 * A utility for referencing Convex functions in your app's public API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = api.myModule.myFunction;
 * ```
 */
export declare const api: FilterApi<
  typeof fullApi,
  FunctionReference<any, "public">
>;

/**
 * A utility for referencing Convex functions in your app's internal API.
 *
 * Usage:
 * ```js
 * const myFunctionReference = internal.myModule.myFunction;
 * ```
 */
export declare const internal: FilterApi<
  typeof fullApi,
  FunctionReference<any, "internal">
>;

export declare const components: {};
