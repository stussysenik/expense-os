import { mockInstitutionsByUser } from "../domain/mockData.js";
import { toDebtSnapshot } from "../domain/snapshot.js";
import type { DebtSnapshot } from "../domain/types.js";
import type { SnapshotStore } from "./snapshotStore.js";

export class MockStore implements SnapshotStore {
  async getSnapshot(userId: string): Promise<DebtSnapshot> {
    const institutions = mockInstitutionsByUser[userId] ?? mockInstitutionsByUser["demo-user"];
    return toDebtSnapshot(userId, institutions);
  }
}
