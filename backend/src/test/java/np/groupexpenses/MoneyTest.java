package np.groupexpenses;

import np.groupexpenses.common.Money;
import org.junit.jupiter.api.Test;

import java.util.List;

import static org.junit.jupiter.api.Assertions.assertEquals;

class MoneyTest {
    @Test
    void hundredBetweenThreeSumsExactly() {
        assertEquals(List.of(3334L, 3333L, 3333L), Money.equalSplit(10000, 3));
    }

    @Test
    void formats() {
        assertEquals("NPR 3,200", Money.format(320000));
        assertEquals("NPR 33.34", Money.format(3334));
    }
}
