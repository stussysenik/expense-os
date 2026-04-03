import type { FastifyInstance } from "fastify";
import { z } from "zod";
import type { SnapshotStore } from "../store/snapshotStore.js";

const paramsSchema = z.object({
  userId: z.string().min(1)
});

interface DebtRouteDependencies {
  store: SnapshotStore;
}

export async function registerDebtRoutes(app: FastifyInstance, dependencies: DebtRouteDependencies): Promise<void> {
  const { store } = dependencies;

  app.get("/v1/users/:userId/snapshot", async (request) => {
    const { userId } = paramsSchema.parse(request.params);
    return await store.getSnapshot(userId);
  });

  app.get("/v1/users/:userId/scores", async (request) => {
    const { userId } = paramsSchema.parse(request.params);
    const snapshot = await store.getSnapshot(userId);

    return {
      userId,
      generatedAt: snapshot.generatedAt,
      scores: snapshot.scores
    };
  });
}
