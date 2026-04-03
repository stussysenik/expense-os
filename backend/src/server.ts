import { env } from "./config/env.js";
import { buildApp } from "./app.js";

const app = await buildApp();
let isShuttingDown = false;

async function shutdown(signal: NodeJS.Signals) {
  if (isShuttingDown) {
    return;
  }

  isShuttingDown = true;
  app.log.info({ signal }, "shutting down");

  await app.close();
  process.exit(0);
}

process.once("SIGINT", () => {
  void shutdown("SIGINT");
});

process.once("SIGTERM", () => {
  void shutdown("SIGTERM");
});

try {
  await app.listen({
    port: env.PORT,
    host: env.HOST
  });
} catch (error) {
  app.log.error(error);
  process.exit(1);
}
