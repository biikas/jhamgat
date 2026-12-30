package np.groupexpenses.common;

import jakarta.persistence.*;
import lombok.Getter;
import lombok.NoArgsConstructor;
import lombok.RequiredArgsConstructor;
import lombok.Setter;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * Small settings changed from the admin panel. Today: which app versions are allowed. The app checks
 * /api/app/version at start and when it comes back to the front; below the minimum it must update, below the
 * latest it's offered the update. Early-access people (listed by phone) can be held to a newer build that only
 * they can get on Google Play yet (the internal test track), without blocking everyone else.
 */
@Component
@RequiredArgsConstructor
public class AppSettings {
    /** Jhamgat Desktop (Mac, Windows): versions like 0.4.1; below the minimum it must update, below latest it's offered. */
    public static final String DESKTOP_MIN = "desktop.minVersion", DESKTOP_LATEST = "desktop.latestVersion", DESKTOP_MESSAGE = "desktop.updateMessage";
    public static final String DESKTOP_DOWNLOADS = "https://jhamgat.com/download/";
    public static final String MIN_VERSION = "app.minVersionCode", LATEST_VERSION = "app.latestVersionCode", UPDATE_MESSAGE = "app.updateMessage";
    public static final String EARLY_PHONES = "app.early.phones", EARLY_MIN_VERSION = "app.early.minVersionCode",
            EARLY_LATEST_VERSION = "app.early.latestVersionCode";
    /** Stories are in early access: only these phones (comma-separated, last 10 digits) can post or see them. */
    public static final String STORIES_PHONES = "feature.stories.phones";
    public static final String STORE_URL = "https://play.google.com/store/apps/details?id=np.jhamgat.app";

    private final Repo repo;

    public String get(String key) {
        return repo.findById(key).map(Setting::getSettingValue).orElse(null);
    }

    public int getInt(String key) {
        try {
            String v = get(key);
            return v == null ? 0 : Integer.parseInt(v.trim());
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    @Transactional
    public void set(String key, String value) {
        Setting s = repo.findById(key).orElseGet(() -> {
            Setting n = new Setting();
            n.setSettingKey(key);
            return n;
        });
        s.setSettingValue(value == null || value.isBlank() ? null : value.trim());
        s.setUpdatedAt(Instant.now());
        repo.save(s);
    }

    public Map<String, Object> version() { return version(null); }

    /** Versions for this phone (null when signed out): early-access people get the stricter of both settings. */
    public Map<String, Object> version(String phone) {
        Map<String, Object> m = new LinkedHashMap<>();
        int min = getInt(MIN_VERSION), latest = Math.max(min, getInt(LATEST_VERSION));
        if (isEarly(phone)) {
            min = Math.max(min, getInt(EARLY_MIN_VERSION));
            latest = Math.max(Math.max(latest, min), getInt(EARLY_LATEST_VERSION));
        }
        m.put("minVersionCode", min);
        m.put("latestVersionCode", latest);
        m.put("message", get(UPDATE_MESSAGE));
        m.put("storeUrl", STORE_URL);
        return m;
    }

    public Map<String, Object> desktopVersion() {
        Map<String, Object> m = new LinkedHashMap<>();
        String min = get(DESKTOP_MIN), latest = get(DESKTOP_LATEST);
        m.put("minVersion", min == null ? "0.0.0" : min);
        m.put("latestVersion", latest == null ? (min == null ? "0.0.0" : min) : latest);
        m.put("message", get(DESKTOP_MESSAGE));
        m.put("downloads", Map.of("mac", DESKTOP_DOWNLOADS + "mac", "macIntel", DESKTOP_DOWNLOADS + "mac-intel", "windows", DESKTOP_DOWNLOADS + "windows"));
        return m;
    }

    /** Valid desktop version: three numbers, like 0.4.1. */
    public static boolean desktopVersionOk(String v) { return v != null && v.matches("\\d{1,3}\\.\\d{1,3}\\.\\d{1,3}"); }

    /** Compares 0.4.1-style versions. */
    public static int compareVersions(String a, String b) {
        String[] x = a.split("\\."), y = b.split("\\.");
        for (int i = 0; i < 3; i++) {
            int d = Integer.compare(Integer.parseInt(x[i]), Integer.parseInt(y[i]));
            if (d != 0) return d;
        }
        return 0;
    }

    /** Phones match on their last 10 digits, so "+977 9814301921" and "9814301921" are the same person. */
    public boolean isEarly(String phone) { return listed(EARLY_PHONES, phone); }

    /** Is this phone in the comma-separated phone list under [key]? "*" lets everyone in. */
    public boolean listed(String key, String phone) {
        String list = get(key);
        if (list != null && list.trim().equals("*")) return phone != null;
        if (phone == null || list == null) return false;
        String mine = last10(phone);
        return !mine.isEmpty() && java.util.Arrays.stream(list.split("[,\\s]+")).map(AppSettings::last10).anyMatch(mine::equals);
    }

    static String last10(String phone) {
        String d = phone.replaceAll("\\D", "");
        return d.length() > 10 ? d.substring(d.length() - 10) : d;
    }

    @RestController
    @RequiredArgsConstructor
    public static class VersionController {
        private final AppSettings settings;
        private final np.groupexpenses.auth.AuthSessionRepository sessions;
        private final np.groupexpenses.user.UserRepository users;

        /**
         * No sign-in needed: an outdated app must be told to update even before it can sign in. A signed-in app
         * sends its token, so early-access people get their own versions.
         */
        /** Jhamgat Desktop asks this at start and every few hours. No sign-in needed. */
        @GetMapping("/api/app/desktop")
        public Map<String, Object> desktop() { return settings.desktopVersion(); }

        @GetMapping("/api/app/version")
        @Transactional
        public Map<String, Object> version(@org.springframework.web.bind.annotation.RequestHeader(value = "Authorization", required = false) String auth,
                                           @org.springframework.web.bind.annotation.RequestParam(required = false) Integer build,
                                           @org.springframework.web.bind.annotation.RequestParam(required = false) String version) {
            np.groupexpenses.user.User u = auth == null || !auth.startsWith("Bearer ") ? null
                    : sessions.findByTokenHash(Hashing.sha256(auth.substring(7))).filter(s -> s.getRevokedAt() == null)
                            .flatMap(s -> users.findById(s.getUserId())).orElse(null);
            if (u != null) remember(u, build, version);
            return settings.version(u == null ? null : u.getPhone());
        }

        /** Remembers the app version on this person's phone, for admin Users. Writes only when it changed or every 10 minutes. */
        private void remember(np.groupexpenses.user.User u, Integer build, String version) {
            String v = version == null || version.isBlank() ? null : version.trim().length() > 30 ? version.trim().substring(0, 30) : version.trim();
            boolean changed = build != null && (!build.equals(u.getAppBuild()) || !java.util.Objects.equals(v, u.getAppVersion()));
            boolean stale = u.getAppSeenAt() == null || u.getAppSeenAt().isBefore(Instant.now().minusSeconds(600));
            if (!changed && !stale) return;
            if (build != null) {
                u.setAppBuild(build);
                u.setAppVersion(v);
            }
            u.setAppSeenAt(Instant.now());
            users.save(u);
        }
    }

    @Entity(name = "AppSetting")
    @Table(name = "app_setting")
    @Getter @Setter @NoArgsConstructor
    public static class Setting {
        @Id
        @Column(length = 60)
        private String settingKey;
        @Column(length = 500)
        private String settingValue;
        private Instant updatedAt;
    }

    public interface Repo extends JpaRepository<Setting, String> {}
}
