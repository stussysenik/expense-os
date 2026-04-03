import Fastify from "fastify";
import cors from "@fastify/cors";
import { registerAppleRoutes } from "./routes/apple.js";
import { registerDebtRoutes } from "./routes/debt.js";
import { registerHealthRoutes } from "./routes/health.js";
import { registerPlaidRoutes } from "./routes/plaid.js";
import { MockStore } from "./store/mockStore.js";
import { InMemoryPlaidItemStore, type PlaidItemStore } from "./store/plaidItemStore.js";
import type { SnapshotStore } from "./store/snapshotStore.js";
import { LiveSnapshotStore } from "./store/liveSnapshotStore.js";
import { createPlaidGateway, type PlaidGateway } from "./services/plaid/plaidClient.js";

export interface AppDependencies {
  store?: SnapshotStore;
  plaidGateway?: PlaidGateway;
  plaidItemStore?: PlaidItemStore;
}

export async function buildApp(dependencies: AppDependencies = {}) {
  const app = Fastify({
    logger: true
  });

  const plaidItemStore = dependencies.plaidItemStore ?? new InMemoryPlaidItemStore();
  const plaidGateway = dependencies.plaidGateway ?? createPlaidGateway();
  const store = dependencies.store ?? new LiveSnapshotStore(new MockStore(), plaidItemStore, plaidGateway);

  await app.register(cors, {
    origin: true
  });

  await registerAppleRoutes(app);
  await registerHealthRoutes(app);
  await registerDebtRoutes(app, { store });
  await registerPlaidRoutes(app, { plaidGateway, plaidItemStore });

  return app;
}
