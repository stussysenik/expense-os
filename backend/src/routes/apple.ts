import type { FastifyInstance } from "fastify";
import { env } from "../config/env.js";

export async function registerAppleRoutes(app: FastifyInstance): Promise<void> {
  const associationPayload = {
    applinks: {
      details: [
        {
          appIDs: [`${env.IOS_DEVELOPER_TEAM_ID}.${env.IOS_APP_BUNDLE_ID}`],
          components: [
            {
              "/": "/plaid/oauth/callback",
              comment: "Plaid native iOS OAuth callback"
            }
          ]
        }
      ]
    }
  };

  app.get("/.well-known/apple-app-site-association", async (_, reply) => {
    reply
      .header("Content-Type", "application/json")
      .header("Cache-Control", "no-store")
      .send(associationPayload);
  });

  app.get("/apple-app-site-association", async (_, reply) => {
    reply
      .header("Content-Type", "application/json")
      .header("Cache-Control", "no-store")
      .send(associationPayload);
  });

  app.get("/plaid/oauth/callback", async (_, reply) => {
    reply
      .header("Content-Type", "text/html; charset=utf-8")
      .send(`
<!doctype html>
<html lang="en">
  <head>
    <meta charset="utf-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1" />
    <title>ExpenseOS OAuth</title>
    <style>
      body {
        margin: 0;
        font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", sans-serif;
        background: #ffffff;
        color: #111111;
      }
      main {
        min-height: 100vh;
        display: grid;
        place-items: center;
        padding: 32px;
      }
      section {
        width: min(480px, 100%);
        border: 1px solid #d9d9d9;
        padding: 24px;
      }
      h1 {
        margin: 0 0 12px;
        font-size: 24px;
        line-height: 1.1;
      }
      p {
        margin: 0;
        color: #555555;
        line-height: 1.5;
      }
    </style>
  </head>
  <body>
    <main>
      <section>
        <h1>Return to ExpenseOS</h1>
        <p>If the app did not open automatically, go back to ExpenseOS and continue the connection flow.</p>
      </section>
    </main>
  </body>
</html>
      `.trim());
  });
}
