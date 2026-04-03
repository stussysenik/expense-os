import type { PlaidLinkedItem } from "../domain/types.js";

export interface PlaidItemStore {
  saveLinkedItem(item: PlaidLinkedItem): Promise<void>;
  getLinkedItems(userId: string): Promise<PlaidLinkedItem[]>;
}

export class InMemoryPlaidItemStore implements PlaidItemStore {
  private readonly itemsByUser = new Map<string, Map<string, PlaidLinkedItem>>();

  async saveLinkedItem(item: PlaidLinkedItem): Promise<void> {
    const userItems = this.itemsByUser.get(item.userId) ?? new Map<string, PlaidLinkedItem>();
    userItems.set(item.itemId, item);
    this.itemsByUser.set(item.userId, userItems);
  }

  async getLinkedItems(userId: string): Promise<PlaidLinkedItem[]> {
    return [...(this.itemsByUser.get(userId)?.values() ?? [])];
  }
}
