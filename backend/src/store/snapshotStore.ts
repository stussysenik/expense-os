import type { DebtSnapshot } from "../domain/types.js";

export interface SnapshotStore {
  getSnapshot(userId: string): Promise<DebtSnapshot>;
}
