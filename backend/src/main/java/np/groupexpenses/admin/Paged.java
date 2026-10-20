package np.groupexpenses.admin;

import java.util.List;

/** One page of a list screen. {@code page} is zero-based. */
public record Paged<T>(List<T> items, int page, int size, long total) {
    public int pages() { return (int) Math.max(1, (total + size - 1) / size); }
    public boolean hasPrev() { return page > 0; }
    public boolean hasNext() { return page + 1 < pages(); }
    public long from() { return total == 0 ? 0 : (long) page * size + 1; }
    public long to() { return Math.min(total, (long) (page + 1) * size); }
}
