package np.groupexpenses.common;

import java.util.ArrayList;
import java.util.List;

/** All amounts are integer paisa (1 NPR = 100 paisa). Never floating point. */
public final class Money {
    private Money() {}

    /**
     * Splits {@code total} into {@code n} parts that sum exactly to total. Remainder paisa go to the
     * first participants, so NPR 100 / 3 = 33.34, 33.33, 33.33.
     */
    public static List<Long> equalSplit(long total, int n) {
        if (n <= 0) throw new IllegalArgumentException("n must be positive");
        long base = total / n;
        long remainder = total % n;
        List<Long> parts = new ArrayList<>(n);
        for (int i = 0; i < n; i++) parts.add(base + (i < remainder ? 1 : 0));
        return parts;
    }

    public static String format(long paisa) {
        long rupees = paisa / 100;
        long p = Math.abs(paisa % 100);
        String r = String.format("%,d", rupees);
        return p == 0 ? "NPR " + r : String.format("NPR %s.%02d", r, p);
    }
}
