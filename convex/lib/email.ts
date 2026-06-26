/**
 * Transactional email for auth flows — email verification and password reset
 * (task 2.5).
 *
 * Provider-agnostic on purpose. When `RESEND_API_KEY` is set, delivery goes
 * through Resend's HTTP API, which works in Convex's default V8 runtime via
 * `fetch` (no `"use node"` — consistent with the rest of the auth path, D2a).
 * With no key configured the message is logged to the Convex console instead, so
 * the full token flow is exercisable in local dev without provisioning a provider
 * or checking a credential into the repo. Flip to real delivery by setting
 * `RESEND_API_KEY` (and optionally `EMAIL_FROM`).
 *
 * The message builders are pure functions so they unit-test without a network.
 */

export interface EmailMessage {
  to: string;
  subject: string;
  text: string;
}

const RESEND_ENDPOINT = "https://api.resend.com/emails";
const DEFAULT_FROM = "ExpenseOS <onboarding@resend.dev>";

export function passwordResetEmail(to: string, token: string): EmailMessage {
  return {
    to,
    subject: "Reset your ExpenseOS password",
    text:
      "We received a request to reset your ExpenseOS password.\n\n" +
      `Enter this reset code in the app to choose a new password:\n\n${token}\n\n` +
      "This code is valid for 1 hour and can be used once. " +
      "If you didn't request a reset, you can ignore this email."
  };
}

export function emailVerificationEmail(to: string, token: string): EmailMessage {
  return {
    to,
    subject: "Verify your ExpenseOS email",
    text:
      "Confirm this is your email for ExpenseOS.\n\n" +
      `Enter this verification code in the app:\n\n${token}\n\n` +
      "This code is valid for 24 hours and can be used once."
  };
}

/**
 * Deliver a message. Throws only when a configured provider rejects the send;
 * the dev (no-provider) path never throws so reset/verification requests stay
 * resilient locally.
 */
export async function sendEmail(message: EmailMessage): Promise<void> {
  const apiKey = process.env.RESEND_API_KEY;
  if (!apiKey) {
    console.log(
      `[email:dev] (no RESEND_API_KEY set — not sent)\n` +
        `To: ${message.to}\nSubject: ${message.subject}\n${message.text}`
    );
    return;
  }

  const res = await fetch(RESEND_ENDPOINT, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({
      from: process.env.EMAIL_FROM ?? DEFAULT_FROM,
      to: message.to,
      subject: message.subject,
      text: message.text
    })
  });
  if (!res.ok) {
    throw new Error(`Email delivery failed (${res.status}).`);
  }
}
