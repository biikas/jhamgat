package np.groupexpenses.link;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import javax.imageio.ImageIO;
import java.awt.*;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.net.URI;
import java.nio.charset.Charset;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.security.MessageDigest;
import java.time.Duration;
import java.time.Instant;
import java.util.*;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ConcurrentHashMap;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Link previews for chat messages: the title, description, site and picture of a shared link, like WhatsApp. The
 * server fetches the page (see {@link SafeFetch}), so the people in the chat never contact the linked site themselves,
 * and keeps the result for 3 days (2 hours when there was nothing to show).
 */
@Slf4j
@RestController
@RequestMapping("/api/link-preview")
@RequiredArgsConstructor
public class LinkPreviewController {
    private final LinkPreview.Repo repo;

    @Value("${app.upload.dir:./data/uploads}")
    private String uploadDir;

    private static final Duration KEEP = Duration.ofDays(3), KEEP_EMPTY = Duration.ofHours(2);
    private static final int MAX_HTML = 2 * 1024 * 1024, MAX_IMAGE = 5 * 1024 * 1024;
    private final Map<String, CompletableFuture<LinkPreview>> inFlight = new ConcurrentHashMap<>();
    /** New fetches per person: 60 every 10 minutes. Cached previews don't count. */
    private final Map<Long, Deque<Long>> recent = new ConcurrentHashMap<>();

    @GetMapping
    public ResponseEntity<Map<String, Object>> preview(@Auth Long me, @RequestParam String url) {
        if (url.length() > 2048) return ResponseEntity.noContent().build();
        String clean = normalise(url);
        if (clean == null) return ResponseEntity.noContent().build();
        String hash = sha256(clean);
        LinkPreview p = repo.findById(hash).orElse(null);
        if (p == null || p.getFetchedAt().plus(p.isOk() ? KEEP : KEEP_EMPTY).isBefore(Instant.now())) {
            if (!allow(me)) {
                if (p == null) throw new ApiException(org.springframework.http.HttpStatus.TOO_MANY_REQUESTS, "SLOW_DOWN", "Too many link previews. Try again in a few minutes.");
            } else {
                CompletableFuture<LinkPreview> f = inFlight.computeIfAbsent(hash, h -> CompletableFuture.supplyAsync(() -> fetch(clean, h)));
                try {
                    p = f.get();
                } catch (Exception e) {
                    p = null;
                } finally {
                    inFlight.remove(hash, f);
                }
            }
        }
        if (p == null || !p.isOk()) return ResponseEntity.noContent().build();
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("url", p.getFinalUrl() != null ? p.getFinalUrl() : p.getUrl());
        out.put("title", p.getTitle());
        out.put("description", p.getDescription());
        out.put("siteName", p.getSiteName());
        out.put("image", p.getImageFile() != null ? "/api/link-preview/" + hash + "/image" : null);
        return ResponseEntity.ok().cacheControl(CacheControl.maxAge(Duration.ofHours(1)).cachePrivate()).body(out);
    }

    @GetMapping("/{hash}/image")
    public ResponseEntity<byte[]> image(@Auth Long me, @PathVariable String hash) throws IOException {
        if (!hash.matches("[0-9a-f]{64}")) throw ApiException.notFound("Picture");
        LinkPreview p = repo.findById(hash).filter(x -> x.getImageFile() != null).orElseThrow(() -> ApiException.notFound("Picture"));
        Path f = dir().resolve(p.getImageFile());
        if (!Files.exists(f)) throw ApiException.notFound("Picture");
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(p.getImageType()))
                .cacheControl(CacheControl.maxAge(Duration.ofDays(1)).cachePrivate())
                .header("X-Content-Type-Options", "nosniff")
                .body(Files.readAllBytes(f));
    }

    private boolean allow(Long me) {
        long now = System.currentTimeMillis();
        Deque<Long> q = recent.computeIfAbsent(me, k -> new ArrayDeque<>());
        synchronized (q) {
            while (!q.isEmpty() && q.peekFirst() < now - 600_000) q.pollFirst();
            if (q.size() >= 60) return false;
            q.addLast(now);
            return true;
        }
    }

    /** The URL without its #fragment, scheme and host in lower case. Null if it isn't a link we'd fetch. */
    static String normalise(String url) {
        try {
            URI u = SafeFetch.check(url);
            return u.getScheme().toLowerCase(Locale.ROOT) + "://" + u.getRawAuthority().toLowerCase(Locale.ROOT)
                    + (u.getRawPath() == null || u.getRawPath().isEmpty() ? "/" : u.getRawPath())
                    + (u.getRawQuery() == null ? "" : "?" + u.getRawQuery());
        } catch (Exception e) {
            return null;
        }
    }

    private LinkPreview fetch(String url, String hash) {
        LinkPreview p = repo.findById(hash).orElseGet(LinkPreview::new);
        p.setUrlHash(hash);
        p.setUrl(cut(url, 2048));
        p.setOk(false);
        p.setTitle(null);
        p.setDescription(null);
        p.setSiteName(null);
        p.setFetchedAt(Instant.now());
        long deadline = System.currentTimeMillis() + 8000;
        try {
            SafeFetch.Response r = SafeFetch.get(URI.create(url), "text/html,application/xhtml+xml;q=0.9,image/*;q=0.8,*/*;q=0.5", MAX_HTML, deadline);
            p.setFinalUrl(cut(r.uri().toString(), 2048));
            String site = r.uri().getHost().replaceFirst("^www\\.", "");
            if (r.status() >= 400) {
                return save(p);
            }
            if (r.type().startsWith("image/")) {
                // A link straight to a picture: the picture is the preview.
                if (!r.truncated() && storeImage(p, r.body(), r.type())) {
                    p.setTitle(cut(fileName(r.uri()), 300));
                    p.setSiteName(cut(site, 120));
                    p.setOk(true);
                }
                return save(p);
            }
            if (!r.type().contains("html")) return save(p);
            String html = new String(r.body(), charset(r));
            Map<String, String> meta = metas(html);
            String title = first(meta, "og:title", "twitter:title");
            if (title == null) {
                Matcher t = TITLE.matcher(html);
                if (t.find()) title = t.group(1);
            }
            String desc = first(meta, "og:description", "twitter:description", "description");
            String siteName = first(meta, "og:site_name", "application-name");
            String image = first(meta, "og:image:secure_url", "og:image", "og:image:url", "twitter:image", "twitter:image:src");
            p.setTitle(cut(clean(title), 300));
            p.setDescription(cut(clean(desc), 600));
            p.setSiteName(cut(clean(siteName != null ? siteName : site), 120));
            if (image != null) {
                try {
                    URI img = r.uri().resolve(clean(image).replace(" ", "%20"));
                    SafeFetch.Response ir = SafeFetch.get(img, "image/avif,image/webp,image/png,image/jpeg,image/gif;q=0.9,*/*;q=0.5", MAX_IMAGE,
                            Math.max(deadline, System.currentTimeMillis() + 5000));
                    if (ir.status() == 200 && !ir.truncated() && ir.type().startsWith("image/")) storeImage(p, ir.body(), ir.type());
                } catch (Exception e) {
                    log.debug("link preview picture for {} failed: {}", url, e.toString());
                }
            }
            p.setOk(p.getTitle() != null && !p.getTitle().isBlank() || p.getImageFile() != null);
        } catch (Exception e) {
            log.debug("link preview for {} failed: {}", url, e.toString());
        }
        return save(p);
    }

    private LinkPreview save(LinkPreview p) {
        try {
            return repo.save(p);
        } catch (Exception e) {
            return p;
        }
    }

    /** Pictures are shrunk to 720 px wide JPEG when Java can read them; others (WebP) are kept as they are if small. */
    private boolean storeImage(LinkPreview p, byte[] data, String type) {
        try {
            byte[] out = data;
            String outType = type;
            BufferedImage src = type.equals("image/svg+xml") ? null : ImageIO.read(new ByteArrayInputStream(data));
            if (src != null && !type.equals("image/gif")) {
                int w = src.getWidth(), h = src.getHeight();
                if (w < 2 || h < 2 || (long) w * h > 40_000_000L) return false;
                double k = Math.min(1, 720.0 / w);
                int nw = Math.max(1, (int) Math.round(w * k)), nh = Math.max(1, (int) Math.round(h * k));
                BufferedImage dst = new BufferedImage(nw, nh, BufferedImage.TYPE_INT_RGB);
                Graphics2D g = dst.createGraphics();
                g.setColor(Color.WHITE);
                g.fillRect(0, 0, nw, nh);
                g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR);
                g.drawImage(src, 0, 0, nw, nh, null);
                g.dispose();
                ByteArrayOutputStream bos = new ByteArrayOutputStream();
                ImageIO.write(dst, "jpg", bos);
                out = bos.toByteArray();
                outType = "image/jpeg";
            } else if (!Set.of("image/webp", "image/gif", "image/png", "image/jpeg", "image/avif").contains(type) || data.length > 1_500_000) {
                return false;
            }
            Files.createDirectories(dir());
            String name = p.getUrlHash() + ".img";
            Files.write(dir().resolve(name), out);
            p.setImageFile(name);
            p.setImageType(outType);
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    private Path dir() {
        return Path.of(uploadDir).toAbsolutePath().resolve("link-previews");
    }

    private static final Pattern META = Pattern.compile("<meta\\s[^>]*>", Pattern.CASE_INSENSITIVE);
    private static final Pattern ATTR = Pattern.compile("([a-zA-Z:_-]+)\\s*=\\s*(\"([^\"]*)\"|'([^']*)'|([^\\s\"'>]+))");
    private static final Pattern TITLE = Pattern.compile("<title[^>]*>([\\s\\S]{1,500}?)</title>", Pattern.CASE_INSENSITIVE);
    private static final Pattern CHARSET = Pattern.compile("charset\\s*=\\s*[\"']?([A-Za-z0-9_-]+)", Pattern.CASE_INSENSITIVE);

    private static Map<String, String> metas(String html) {
        Map<String, String> out = new HashMap<>();
        Matcher m = META.matcher(html.length() > 2_000_000 ? html.substring(0, 2_000_000) : html);
        while (m.find()) {
            Map<String, String> a = new HashMap<>();
            Matcher am = ATTR.matcher(m.group());
            while (am.find()) a.put(am.group(1).toLowerCase(Locale.ROOT), am.group(3) != null ? am.group(3) : am.group(4) != null ? am.group(4) : am.group(5));
            String key = a.getOrDefault("property", a.get("name"));
            String content = a.get("content");
            if (key != null && content != null && !content.isBlank()) out.putIfAbsent(key.toLowerCase(Locale.ROOT), content);
        }
        return out;
    }

    private static Charset charset(SafeFetch.Response r) {
        Matcher m = CHARSET.matcher(r.headers().getOrDefault("content-type", ""));
        String name = m.find() ? m.group(1) : null;
        if (name == null) {
            String head = new String(r.body(), 0, Math.min(r.body().length, 4096), StandardCharsets.ISO_8859_1);
            Matcher hm = CHARSET.matcher(head);
            if (hm.find()) name = hm.group(1);
        }
        try {
            return name == null ? StandardCharsets.UTF_8 : Charset.forName(name);
        } catch (Exception e) {
            return StandardCharsets.UTF_8;
        }
    }

    private static String first(Map<String, String> m, String... keys) {
        for (String k : keys) if (m.containsKey(k)) return m.get(k);
        return null;
    }

    private static final Pattern ENTITY = Pattern.compile("&(#x[0-9a-fA-F]{1,6}|#[0-9]{1,7}|[a-zA-Z]{2,8});");
    private static final Map<String, String> NAMED = Map.of("amp", "&", "lt", "<", "gt", ">", "quot", "\"", "apos", "'", "nbsp", " ",
            "mdash", "—", "ndash", "–", "hellip", "…", "rsquo", "’");

    public static String clean(String s) {
        if (s == null) return null;
        Matcher m = ENTITY.matcher(s);
        StringBuilder sb = new StringBuilder();
        while (m.find()) {
            String e = m.group(1), rep;
            try {
                rep = e.startsWith("#x") ? new String(Character.toChars(Integer.parseInt(e.substring(2), 16)))
                        : e.startsWith("#") ? new String(Character.toChars(Integer.parseInt(e.substring(1))))
                        : NAMED.getOrDefault(e.toLowerCase(Locale.ROOT), m.group());
            } catch (Exception ex) {
                rep = m.group();
            }
            m.appendReplacement(sb, Matcher.quoteReplacement(rep));
        }
        m.appendTail(sb);
        String out = sb.toString().replaceAll("<[^>]{0,200}>", "").replaceAll("\\s+", " ").strip();
        return out.isEmpty() ? null : out;
    }

    private static String fileName(URI u) {
        String p = u.getPath() == null ? "" : u.getPath();
        String n = p.substring(p.lastIndexOf('/') + 1);
        return n.isEmpty() ? u.getHost() : n;
    }

    private static String cut(String s, int n) {
        if (s == null) return null;
        return s.length() <= n ? s : s.substring(0, n - 1) + "…";
    }

    static String sha256(String s) {
        try {
            return HexFormat.of().formatHex(MessageDigest.getInstance("SHA-256").digest(s.getBytes(StandardCharsets.UTF_8)));
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }
}
