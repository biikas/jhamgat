package np.groupexpenses.site;

import com.fasterxml.jackson.core.type.TypeReference;
import com.fasterxml.jackson.databind.ObjectMapper;
import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.RequiredArgsConstructor;
import lombok.Setter;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

import java.time.Instant;
import java.util.*;

/**
 * The words on jhamgat.com. Each section of the site is one block (JSON), edited in the admin panel under Website
 * and read straight from the database by the website project (site/). Lists are written one item per line, parts
 * separated by " | ", so they stay easy to edit in a plain form. Missing blocks are filled with the launch copy.
 */
@Component
@RequiredArgsConstructor
public class SiteContent implements ApplicationRunner {
    public enum Type { TEXT, TEXTAREA, BOOL, LIST }

    /** [parts] names the columns of a LIST field ("icon | title | text"). */
    public record Field(String name, String label, Type type, List<String> parts, String help) {
        static Field text(String n, String l) { return new Field(n, l, Type.TEXT, List.of(), null); }
        static Field area(String n, String l) { return new Field(n, l, Type.TEXTAREA, List.of(), null); }
        static Field bool(String n, String l) { return new Field(n, l, Type.BOOL, List.of(), null); }
        static Field list(String n, String l, String help, String... parts) { return new Field(n, l, Type.LIST, List.of(parts), help); }
    }

    public record Block(String key, String label, String help, List<Field> fields, Map<String, Object> defaults) {}

    static final String ICONS = "Icons: chat, split, pay, money, feed, call, plan, calendar, shield, avatar, bell, heart";

    public static final List<Block> BLOCKS = List.of(
            new Block("announcement", "Top announcement bar", "A thin bar above the menu. Turn it off when there's nothing to say.",
                    List.of(Field.bool("enabled", "Show it"), Field.text("text", "Text"), Field.text("link", "Link (optional)")),
                    map("enabled", true, "text", "🎉 New: a news feed for your contacts, 66 Nepali avatars and live chat. Update Jhamgat!", "link", "#download")),
            new Block("hero", "Hero (top of the page)", "The first thing people see.",
                    List.of(Field.text("badge", "Small badge"), Field.text("title", "Headline"), Field.text("highlight", "Headline part in colour"),
                            Field.area("subtitle", "Subtitle"), Field.text("nepali", "Nepali line"), Field.text("cta", "Button text"),
                            Field.text("playUrl", "Google Play link"), Field.text("note", "Small note under the button")),
                    map("badge", "Made in Nepal 🇳🇵 · Free",
                            "title", "Plan together. Split fairly.", "highlight", "Know your money.",
                            "subtitle", "Jhamgat is the social money app for friends and family: chat, make plans, split every bill, pay by QR and keep your own money private, in one place.",
                            "nepali", "साथीसँगको हिसाब, अब झमेला बिना।",
                            "cta", "Get it on Google Play", "playUrl", "https://play.google.com/store/apps/details?id=np.jhamgat.app",
                            "note", "Android · Nepali calendar · No bank login, ever")),
            new Block("statement", "Big statement (lights up as you scroll)", "One or two sentences, shown very large under the hero.",
                    List.of(Field.area("text", "Statement")),
                    map("text", "Every momo night, every trek, every Dashain. Jhamgat remembers who paid what, so friends stay friends and money stays simple.")),
            new Block("nepal", "Made for Nepal (sliding cards)", "Art: calendar, wallets, avatars, themes, stickers, language",
                    List.of(Field.text("title", "Section title"), Field.list("items", "Cards", "One per line: art | label | title", "art", "label", "title")),
                    map("title", "Made for Nepal, down to the details.", "items", List.of(
                            item("art", "calendar", "label", "Bikram Sambat", "title", "Baisakh to Chaitra, every record on the Nepali calendar."),
                            item("art", "wallets", "label", "Pay your way", "title", "eSewa, Khalti, Fonepay and every bank QR."),
                            item("art", "avatars", "label", "66 avatars", "title", "Dhaka topi dai, red panda, momo and more."),
                            item("art", "themes", "label", "Chat themes", "title", "Dashain, Tihar, Holi and Himalaya looks for every chat."),
                            item("art", "stickers", "label", "Nepali stickers", "title", "Say it like you mean it: Hajur, Babal, Ramro cha."),
                            item("art", "language", "label", "Your language", "title", "नेपाली र English, side by side.")))),
            new Block("features", "Features (the pinned phone story)", ICONS,
                    List.of(Field.text("title", "Section title"), Field.text("subtitle", "Section subtitle"),
                            Field.list("items", "Cards", "One per line: icon | title | text", "icon", "title", "text")),
                    map("title", "Everything your group needs", "subtitle", "From the first “momo tonight?” to the last rupee settled.",
                            "items", List.of(
                                    item("icon", "chat", "title", "Live chat", "text", "Groups and one-to-one chats with typing, last seen, seen ticks, Nepali stickers and voice calls."),
                                    item("icon", "split", "title", "Split any bill", "text", "Equal, exact or by shares. Everyone sees their part, nobody does maths."),
                                    item("icon", "pay", "title", "Pay your way", "text", "eSewa, Khalti, Fonepay or bank QR. The payer confirms, so nothing is guessed."),
                                    item("icon", "money", "title", "My Money", "text", "Your own cash, bank and wallets, private to you, with budgets and stats."),
                                    item("icon", "calendar", "title", "Bikram Sambat", "text", "Records, budgets and plans on the Nepali calendar, Baisakh to Chaitra."),
                                    item("icon", "feed", "title", "News feed", "text", "Share with your contacts or chosen people, like a status. See views and supports."),
                                    item("icon", "plan", "title", "Plans & RSVPs", "text", "Treks, dinners and trips with who's going, budgets and costs together."),
                                    item("icon", "avatar", "title", "66 Nepali avatars", "text", "From Dhaka topi dai to red panda and momo. Or your own photo.")))),
            new Block("how", "How it works (scrolling story)", "Four steps shown next to the phone. Keep the order: chat, bill, pay, money.",
                    List.of(Field.text("title", "Section title"), Field.list("steps", "Steps", "One per line: title | text", "title", "text")),
                    map("title", "How Jhamgat works",
                            "steps", List.of(
                                    item("title", "Start a chat or a group", "text", "Find friends from your contacts. Plan the outing, vote on the place, chat in real time."),
                                    item("title", "Add the bill once", "text", "Snap the receipt, choose who was in, and Jhamgat splits it to the paisa."),
                                    item("title", "Pay and confirm", "text", "Scan their QR in your banking app, tap “I've paid”, and they confirm it arrived."),
                                    item("title", "See your own money", "text", "My Money keeps your cash, bank and wallets together, privately, with your share of every bill.")))),
            new Block("money", "My Money section", "The private money manager part.",
                    List.of(Field.text("title", "Title"), Field.area("text", "Text"), Field.list("points", "Points", "One per line", "text")),
                    map("title", "Your money, private to you",
                            "text", "Track cash in hand, bank accounts and wallets. Group bills count only your own share, repayments are never counted as income, and nothing is ever shown to friends or our team.",
                            "points", List.of(item("text", "Spending by category with monthly budgets"), item("text", "Daily, calendar and monthly views in Bikram Sambat"),
                                    item("text", "Loans you gave or took, with due dates"), item("text", "Export to Excel any time")))),
            new Block("stats", "Numbers", "Big animated numbers. Turn off until they're impressive.",
                    List.of(Field.bool("enabled", "Show it"), Field.list("items", "Numbers", "One per line: number | suffix | label", "value", "suffix", "label")),
                    map("enabled", true, "items", List.of(item("value", "66", "suffix", "", "label", "Nepali avatars"),
                            item("value", "100", "suffix", "%", "label", "Free to use"), item("value", "0", "suffix", "", "label", "Bank logins asked"),
                            item("value", "12", "suffix", "", "label", "Months on the Nepali calendar")))),
            new Block("news", "News from Jhamgat", "Shows the latest posts of the official Jhamgat account (Community → Post as Jhamgat).",
                    List.of(Field.bool("enabled", "Show it"), Field.text("title", "Title"), Field.text("count", "How many posts")),
                    map("enabled", true, "title", "Latest from Jhamgat", "count", "3")),
            new Block("testimonials", "What people say", "Only real quotes from real users, with their permission.",
                    List.of(Field.bool("enabled", "Show it"), Field.list("items", "Quotes", "One per line: name | place | quote", "name", "place", "quote")),
                    map("enabled", false, "items", List.of())),
            new Block("faq", "Questions", "Frequently asked questions.",
                    List.of(Field.text("title", "Title"), Field.list("items", "Questions", "One per line: question | answer", "q", "a")),
                    map("title", "Questions, answered", "items", List.of(
                            item("q", "Is Jhamgat free?", "a", "Yes. Jhamgat is free to download and use."),
                            item("q", "Does Jhamgat move my money?", "a", "No. You pay in your own banking or wallet app; Jhamgat only records it and asks the other person to confirm."),
                            item("q", "Who can see My Money?", "a", "Only you. Friends, group admins and the Jhamgat team never see your accounts, balances or notes."),
                            item("q", "Does it work with the Nepali calendar?", "a", "Yes. Records, budgets and dates follow Bikram Sambat."),
                            item("q", "Is it on iPhone?", "a", "Android first. iPhone and a web version are coming.")))),
            new Block("download", "Download section", "The big call to action near the bottom.",
                    List.of(Field.text("title", "Title"), Field.area("text", "Text")),
                    map("title", "Your group's money, finally sorted.", "text", "Download Jhamgat free on Google Play and invite your friends. It takes a minute.")),
            new Block("footer", "Footer and links", "Contact and social links. Leave a link empty to hide it.",
                    List.of(Field.text("tagline", "Tagline"), Field.text("email", "Contact email"), Field.text("facebook", "Facebook URL"),
                            Field.text("instagram", "Instagram URL"), Field.text("tiktok", "TikTok URL"),
                            Field.text("privacyUrl", "Privacy policy URL"), Field.text("termsUrl", "Terms URL"), Field.text("deleteUrl", "Delete account URL")),
                    map("tagline", "Plan together. Split fairly. Made with love in Nepal.", "email", "bikas.shah1921@gmail.com",
                            "facebook", "", "instagram", "", "tiktok", "",
                            "privacyUrl", "/privacy", "termsUrl", "/terms", "deleteUrl", "/delete-account")),
            new Block("seo", "Search and sharing", "How the site looks in Google and when shared.",
                    List.of(Field.text("title", "Page title"), Field.area("description", "Description")),
                    map("title", "Jhamgat: Split bills, plan with friends, track your money",
                            "description", "The Nepali social money app: chat, plan outings, split bills, pay by QR and keep your own money private. Free on Android.")));

    private final Repo repo;
    private final ObjectMapper json = new ObjectMapper();

    public static Optional<Block> block(String key) {
        return BLOCKS.stream().filter(b -> b.key().equals(key)).findFirst();
    }

    @Override
    @Transactional
    public void run(ApplicationArguments args) {
        for (Block b : BLOCKS) {
            if (repo.existsById(b.key())) continue;
            Row r = new Row();
            r.setBlockKey(b.key());
            r.setContent(write(b.defaults()));
            r.setUpdatedAt(Instant.now());
            r.setUpdatedBy("system");
            repo.save(r);
        }
    }

    public Map<String, Object> get(String key) {
        Block b = block(key).orElseThrow();
        Map<String, Object> m = new LinkedHashMap<>(b.defaults());
        repo.findById(key).ifPresent(r -> m.putAll(read(r.getContent())));
        return m;
    }

    public Optional<Row> row(String key) {
        return repo.findById(key);
    }

    /** Saves a block from the admin form: text as typed, checkboxes on/off, lists from "a | b | c" lines. */
    @Transactional
    public void save(String key, Map<String, String> form, String admin) {
        Block b = block(key).orElseThrow();
        Map<String, Object> m = new LinkedHashMap<>();
        for (Field f : b.fields()) {
            String v = form.getOrDefault(f.name(), "");
            switch (f.type()) {
                case BOOL -> m.put(f.name(), "on".equals(v) || "true".equals(v));
                case LIST -> m.put(f.name(), parseList(v, f.parts()));
                default -> m.put(f.name(), v.trim());
            }
        }
        Row r = repo.findById(key).orElseGet(() -> {
            Row n = new Row();
            n.setBlockKey(key);
            return n;
        });
        r.setContent(write(m));
        r.setUpdatedAt(Instant.now());
        r.setUpdatedBy(admin);
        repo.save(r);
    }

    /** The text shown in a LIST field: one item per line, parts joined by " | ". */
    @SuppressWarnings("unchecked")
    public static String listText(Object value, List<String> parts) {
        if (!(value instanceof List<?> list)) return "";
        StringBuilder sb = new StringBuilder();
        for (Object o : list) {
            if (!(o instanceof Map<?, ?> item)) continue;
            List<String> cells = new ArrayList<>();
            for (String p : parts) cells.add(String.valueOf(((Map<String, Object>) item).getOrDefault(p, "")));
            if (sb.length() > 0) sb.append('\n');
            sb.append(String.join(" | ", cells));
        }
        return sb.toString();
    }

    static List<Map<String, Object>> parseList(String text, List<String> parts) {
        List<Map<String, Object>> out = new ArrayList<>();
        for (String line : text.split("\\r?\\n")) {
            if (line.isBlank()) continue;
            String[] cells = line.split("\\s*\\|\\s*", parts.size());
            Map<String, Object> item = new LinkedHashMap<>();
            for (int i = 0; i < parts.size(); i++) item.put(parts.get(i), i < cells.length ? cells[i].trim() : "");
            out.add(item);
        }
        return out;
    }

    private String write(Map<String, Object> m) {
        try {
            return json.writeValueAsString(m);
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }

    private Map<String, Object> read(String s) {
        try {
            return json.readValue(s, new TypeReference<>() {});
        } catch (Exception e) {
            return Map.of();
        }
    }

    private static Map<String, Object> map(Object... kv) {
        Map<String, Object> m = new LinkedHashMap<>();
        for (int i = 0; i < kv.length; i += 2) m.put((String) kv[i], kv[i + 1]);
        return m;
    }

    private static Map<String, Object> item(Object... kv) {
        return map(kv);
    }

    @Entity(name = "SiteBlock")
    @Table(name = "site_block")
    @Getter @Setter @NoArgsConstructor
    public static class Row {
        @Id
        @Column(length = 40)
        private String blockKey;
        /** mediumtext in MySQL (V15). */
        @Column(nullable = false, length = 1_000_000)
        private String content;
        private Instant updatedAt;
        @Column(length = 50)
        private String updatedBy;
    }

    public interface Repo extends JpaRepository<Row, String> {}
}
