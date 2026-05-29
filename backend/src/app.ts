import Fastify from "fastify";
import cors from "@fastify/cors";
import { registerAppleRoutes } from "./routes/apple.js";
import { registerDebtRoutes } from "./routes/debt.js";
import { registerHealthRoutes } from "./routes/health.js";
import { registerPlaidRoutes } from "./routes/plaid.js";
import { MockStore } from "./store/mockStore.js";
import {
        createPlaidItemStore,
        type PlaidItemStore,
} from "./store/plaidItemStore.js";
import {
        createTransactionStore,
        type TransactionStore,
} from "./store/transactionStore.js";
import type { SnapshotStore } from "./store/snapshotStore.js";
import { LiveSnapshotStore } from "./store/liveSnapshotStore.js";
import {
        createPlaidGateway,
        type PlaidGateway,
} from "./services/plaid/plaidClient.js";
import { registerSpendRoutes } from "./routes/spend.js";
import {
        createKernelClient,
        type KernelClient,
} from "./services/kernel/client.js";
import { migrate } from "drizzle-orm/postgres-js/migrator";
import { drizzle } from "drizzle-orm/postgres-js";
import postgres from "postgres";

export interface AppDependencies {
        store?: SnapshotStore;
        plaidGateway?: PlaidGateway;
        plaidItemStore?: PlaidItemStore;
        transactionStore?: TransactionStore | null;
        kernelClient?: KernelClient;
}

export async function buildApp(dependencies: AppDependencies = {}) {
        const app = Fastify({
                logger: true,
        });

        // Auto-run DB migrations when DATABASE_URL is set
        const databaseUrl = process.env.DATABASE_URL;
        if (databaseUrl) {
                app.log.info("DATABASE_URL set — running migrations...");
                const migrationClient = postgres(databaseUrl);
                const migrationDb = drizzle(migrationClient);
                await migrate(migrationDb, { migrationsFolder: "./drizzle" });
                await migrationClient.end();
                app.log.info("Migrations complete.");
        }

        const plaidItemStore =
                dependencies.plaidItemStore ?? createPlaidItemStore();
        const plaidGateway = dependencies.plaidGateway ?? createPlaidGateway();
        const transactionStore =
                dependencies.transactionStore ?? createTransactionStore();
        const store =
                dependencies.store ??
                new LiveSnapshotStore(
                        new MockStore(),
                        plaidItemStore,
                        plaidGateway,
                );
        const kernelClient = dependencies.kernelClient ?? createKernelClient();

        await app.register(cors, {
                origin: true,
        });

        await registerAppleRoutes(app);
        await registerHealthRoutes(app);
        await registerDebtRoutes(app, { store });
        await registerPlaidRoutes(app, {
                plaidGateway,
                plaidItemStore,
                transactionStore,
        });
        await registerSpendRoutes(app, {
                kernelClient,
                plaidItemStore,
                plaidGateway,
                transactionStore,
        });

        return app;
}
