/**
 * Generic Cursor-Based Pagination helper for scalable Family Hub feeds
 * (Expenses, Contextual Messages, Notifications, Genealogy directories).
 */

export interface CursorPageRequest {
  cursor?: string | null;
  limit?: number;
}

export interface CursorPageResponse<T> {
  items: T[];
  nextCursor: string | null;
  hasMore: boolean;
  totalCount: number;
}

export function paginateByCursor<T extends { id: string }>(
  allItems: T[],
  req: CursorPageRequest = {}
): CursorPageResponse<T> {
  const limit = Math.max(1, Math.min(100, req.limit ?? 20));
  const totalCount = allItems.length;

  let startIndex = 0;
  if (req.cursor) {
    const idx = allItems.findIndex((item) => item.id === req.cursor);
    if (idx !== -1) {
      startIndex = idx + 1;
    }
  }

  const slice = allItems.slice(startIndex, startIndex + limit);
  const hasMore = startIndex + slice.length < totalCount;
  const nextCursor = hasMore && slice.length > 0 ? slice[slice.length - 1].id : null;

  return {
    items: slice,
    nextCursor,
    hasMore,
    totalCount,
  };
}
