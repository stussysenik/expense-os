import { toDebtSnapshot } from "../domain/snapshot.js";
import type { ConnectedInstitution, DebtSnapshot } from "../domain/types.js";
import type { PlaidGateway } from "../services/plaid/plaidClient.js";
import { toUnavailableInstitution } from "../services/plaid/plaidProjection.js";
import type { SnapshotStore } from "./snapshotStore.js";
import type { PlaidItemStore } from "./plaidItemStore.js";

export class LiveSnapshotStore implements SnapshotStore {
  constructor(
    private readonly fallbackStore: SnapshotStore,
    private readonly plaidItemStore: PlaidItemStore,
    private readonly plaidGateway: PlaidGateway
  ) {}

  async getSnapshot(userId: string): Promise<DebtSnapshot> {
    const linkedItems = await this.plaidItemStore.getLinkedItems(userId);
    if (linkedItems.length === 0) {
      return this.fallbackStore.getSnapshot(userId);
    }

    const generatedAt = new Date();
    const institutions = await Promise.all(
      linkedItems.map(async (item): Promise<ConnectedInstitution> => {
        try {
          return await this.plaidGateway.getConnectedInstitution(item);
        } catch (error) {
          return toUnavailableInstitution({
            itemId: item.itemId,
            institutionId: item.institutionId,
            institutionName: item.institutionName,
            linkedAt: item.linkedAt,
            errorMessage: error instanceof Error ? error.message : String(error)
          });
        }
      })
    );

    return toDebtSnapshot(userId, institutions, generatedAt);
  }
}
