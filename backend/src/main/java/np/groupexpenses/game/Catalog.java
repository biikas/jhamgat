package np.groupexpenses.game;

import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

/**
 * Rewards bought with points (earned only, never sold). Prices live here so the app can't change them.
 * Some can't be bought: they come from the trek or from finishing a week top of a group.
 */
public final class Catalog {
    private Catalog() {}

    /** kind: FRAME, NAME, BOARD, CARDS. unlock: null = buy with points; "trek:N" = reach level N; "champion" = #1 in a group for a week. */
    public record Item(String id, String kind, String name, int price, String rarity, String unlock) {}

    public static final List<Item> ITEMS = List.of(
            new Item("frame-none", "FRAME", "No frame", 0, null, null),
            new Item("frame-silver", "FRAME", "Silver", 600, "Common", null),
            new Item("frame-gold", "FRAME", "Gold", 1200, "Rare", null),
            new Item("frame-rose", "FRAME", "Rose gold", 1200, "Rare", null),
            new Item("frame-emerald", "FRAME", "Emerald", 1500, "Rare", null),
            new Item("frame-sapphire", "FRAME", "Sapphire", 1500, "Rare", null),
            new Item("frame-obsidian", "FRAME", "Obsidian", 1800, "Epic", null),
            new Item("frame-aurora", "FRAME", "Aurora", 2200, "Epic", null),
            new Item("frame-ember", "FRAME", "Ember", 3000, "Legendary", null),
            new Item("frame-glacier", "FRAME", "Glacier", 0, "Trek", "trek:11"),
            new Item("frame-summit", "FRAME", "Summit", 0, "Trek", "trek:36"),
            new Item("frame-champion", "FRAME", "Champion", 0, "Legendary", "champion"),
            new Item("name-none", "NAME", "Plain", 0, null, null),
            new Item("name-gold", "NAME", "Gold name", 800, "Rare", null),
            new Item("name-aurora", "NAME", "Aurora name", 1200, "Epic", null),
            new Item("name-ember", "NAME", "Ember name", 1500, "Epic", null),
            new Item("name-summit", "NAME", "Summit name", 0, "Trek", "trek:41"),
            new Item("board-jhamgat", "BOARD", "Jhamgat", 0, null, null),
            new Item("board-classic", "BOARD", "Tournament", 0, null, null),
            new Item("board-wood", "BOARD", "Walnut", 0, "Trek", "trek:16"),
            new Item("board-marble", "BOARD", "Marble", 900, "Rare", null),
            new Item("board-slate", "BOARD", "Slate", 700, "Rare", null),
            new Item("cards-teal", "CARDS", "Jhamgat teal", 0, null, null),
            new Item("cards-navy", "CARDS", "Navy", 0, null, null),
            new Item("cards-dhaka", "CARDS", "Dhaka", 700, "Rare", null),
            new Item("cards-night", "CARDS", "Midnight", 0, "Trek", "trek:26"),
            new Item("cards-gold", "CARDS", "Gold foil", 1100, "Epic", null));

    public static final Map<String, Item> BY_ID = ITEMS.stream().collect(Collectors.toMap(Item::id, Function.identity()));

    /** Items everyone has from the start. */
    public static boolean free(Item i) {
        return i.price() == 0 && i.unlock() == null;
    }
}
