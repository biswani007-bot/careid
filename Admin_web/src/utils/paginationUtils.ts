export type PaginationItem = number | 'ellipsis';

/**
 * Computes a compact pagination window with ellipses for large page counts.
 * Always includes page 1 and totalPages when totalPages > 1.
 */
export function getCompactPaginationItems(
  currentPage: number,
  totalPages: number
): PaginationItem[] {
  const safeTotal = Math.max(1, Math.floor(totalPages));
  const safeCurrent = Math.min(safeTotal, Math.max(1, Math.floor(currentPage)));

  if (safeTotal <= 7) {
    return Array.from({ length: safeTotal }, (_, i) => i + 1);
  }

  const items: PaginationItem[] = [1];

  let start = Math.max(2, safeCurrent - 1);
  let end = Math.min(safeTotal - 1, safeCurrent + 1);

  if (safeCurrent <= 3) {
    start = 2;
    end = 4;
  } else if (safeCurrent >= safeTotal - 2) {
    start = safeTotal - 3;
    end = safeTotal - 1;
  }

  if (start > 2) {
    items.push('ellipsis');
  }

  for (let p = start; p <= end; p++) {
    items.push(p);
  }

  if (end < safeTotal - 1) {
    items.push('ellipsis');
  }

  items.push(safeTotal);
  return items;
}
