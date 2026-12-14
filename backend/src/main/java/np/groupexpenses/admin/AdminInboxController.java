package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.chat.Message;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.Group;
import np.groupexpenses.official.OfficialThreads;
import np.groupexpenses.user.User;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.util.*;

/**
 * The Jhamgat inbox: every person's chat with the official account. The team reads replies, answers with text,
 * photos or videos, and can send one message to everyone.
 */
@Controller
@RequestMapping("/admin/inbox")
@RequiredArgsConstructor
public class AdminInboxController {
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final OfficialThreads official;
    private final FileService files;
    private final AdminAuditService audit;

    public record Thread(Group group, User user, Message last, boolean waiting) {}

    @GetMapping
    public String list(@RequestParam(defaultValue = "replies") String show, @RequestParam(required = false) String q, Model model) {
        Long o = official.officialId();
        List<Group> groups = this.q.list("select g from Group g where g.kind = 'DIRECT' and (g.directKey like :a or g.directKey like :b)", Group.class,
                Map.of("a", o + ":%", "b", "%:" + o));
        Map<Long, Long> userOf = new HashMap<>();
        for (Group g : groups) {
            String[] p = g.getDirectKey().split(":");
            userOf.put(g.getId(), Long.valueOf(p[0].equals(String.valueOf(o)) ? p[1] : p[0]));
        }
        Map<Long, User> users = lookups.users(userOf.values());
        Map<Long, Message> last = new HashMap<>();
        if (!groups.isEmpty()) {
            List<Long> ids = groups.stream().map(Group::getId).toList();
            for (Message m : this.q.list("select m from Message m where m.id in (select max(x.id) from Message x where x.groupId in :ids and x.deletedAt is null group by x.groupId)",
                    Message.class, Map.of("ids", ids))) {
                last.put(m.getGroupId(), m);
            }
        }
        String needle = q == null ? "" : q.trim().toLowerCase();
        List<Thread> threads = new ArrayList<>();
        int waiting = 0;
        for (Group g : groups) {
            User u = users.get(userOf.get(g.getId()));
            if (u == null) continue;
            Message m = last.get(g.getId());
            boolean w = m != null && !o.equals(m.getSenderId());
            if (w) waiting++;
            if ("replies".equals(show) && !w) continue;
            if (!needle.isEmpty() && !(u.getName().toLowerCase().contains(needle) || (u.getPhone() != null && u.getPhone().contains(needle)))) continue;
            threads.add(new Thread(g, u, m, w));
        }
        threads.sort(Comparator.comparing((Thread t) -> t.last() == null ? 0L : t.last().getId()).reversed());
        model.addAttribute("threads", threads.size() > 200 ? threads.subList(0, 200) : threads);
        model.addAttribute("total", groups.size());
        model.addAttribute("waiting", waiting);
        model.addAttribute("show", show);
        model.addAttribute("q", q);
        return "admin/inbox";
    }

    @GetMapping("/{gid}")
    public String thread(@PathVariable Long gid, Model model) {
        Group g = q.find(Group.class, gid);
        if (!official.isOfficialThread(g)) throw new AdminNotFound("Chat #" + gid);
        List<Message> msgs = q.list("select m from Message m where m.groupId = :g order by m.id desc", Message.class, Map.of("g", gid), 200);
        Collections.reverse(msgs);
        Long o = official.officialId();
        String[] p = g.getDirectKey().split(":");
        Long uid = Long.valueOf(p[0].equals(String.valueOf(o)) ? p[1] : p[0]);
        model.addAttribute("group", g);
        model.addAttribute("messages", msgs);
        model.addAttribute("person", q.find(User.class, uid));
        model.addAttribute("officialId", o);
        return "admin/inbox-thread";
    }

    private record Media(Long id, Message.Kind kind) {}

    private Media store(MultipartFile file) {
        if (file == null || file.isEmpty()) return null;
        String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
        boolean video = type.startsWith("video/");
        StoredFile f = files.store(official.officialId(), video ? StoredFile.Purpose.CHAT_VIDEO : StoredFile.Purpose.CHAT_IMAGE, file);
        return new Media(f.getId(), video ? Message.Kind.VIDEO : Message.Kind.IMAGE);
    }

    @PostMapping("/{gid}")
    public String reply(@PathVariable Long gid, @RequestParam(required = false) String body, @RequestParam(required = false) MultipartFile file,
                        RedirectAttributes flash) {
        Group g = q.find(Group.class, gid);
        if (!official.isOfficialThread(g)) throw new AdminNotFound("Chat #" + gid);
        try {
            Media media = store(file);
            if (media == null && (body == null || body.isBlank())) throw ApiException.bad("EMPTY", "Write a message or attach a photo or video.");
            if (body != null && body.length() > 2000) throw ApiException.bad("TOO_LONG", "Messages can be up to 2,000 characters.");
            if (media != null) official.post(gid, null, media.id(), media.kind(), body == null || body.isBlank());
            if (body != null && !body.isBlank()) official.post(gid, body, null, null, true);
            audit.log("OFFICIAL_MESSAGE", "GROUP", gid, (media != null ? "[" + media.kind() + "] " : "") + abbreviate(body));
            flash.addFlashAttribute("ok", "Sent.");
        } catch (ApiException e) {
            flash.addFlashAttribute("error", e.getMessage());
        }
        return "redirect:/admin/inbox/" + gid;
    }

    /** One message to everyone on Jhamgat, each in their own Jhamgat chat. */
    @PostMapping("/broadcast")
    public String broadcast(@RequestParam(required = false) String body, @RequestParam(required = false) MultipartFile file,
                            @RequestParam(defaultValue = "false") boolean confirm, RedirectAttributes flash) {
        try {
            if (!confirm) throw ApiException.bad("CONFIRM", "Tick the box to confirm sending to everyone.");
            Media media = store(file);
            if (media == null && (body == null || body.isBlank())) throw ApiException.bad("EMPTY", "Write a message or attach a photo or video.");
            if (body != null && body.length() > 2000) throw ApiException.bad("TOO_LONG", "Messages can be up to 2,000 characters.");
            List<User> people = q.list("select u from User u where u.deletedAt is null and u.suspendedAt is null and u.official = false and u.displayName is not null",
                    User.class, Map.of());
            int sent = 0;
            for (User u : people) {
                Group g = official.ensure(u.getId());
                if (g == null) continue;
                if (media != null) official.post(g.getId(), null, media.id(), media.kind(), body == null || body.isBlank());
                if (body != null && !body.isBlank()) official.post(g.getId(), body, null, null, true);
                sent++;
            }
            audit.log("OFFICIAL_BROADCAST", "USER", null, sent + " people: " + (media != null ? "[" + media.kind() + "] " : "") + abbreviate(body));
            flash.addFlashAttribute("ok", "Sent to " + sent + " people.");
        } catch (ApiException e) {
            flash.addFlashAttribute("error", e.getMessage());
        }
        return "redirect:/admin/inbox?show=all";
    }

    /** Photos, videos and voice notes in Jhamgat chats, for the inbox page. */
    @GetMapping("/file/{messageId}")
    public ResponseEntity<?> file(@PathVariable Long messageId) {
        Message m = q.find(Message.class, messageId);
        if (m == null || m.getImageFileId() == null || !official.isOfficialThread(q.find(Group.class, m.getGroupId()))) throw ApiException.notFound("File");
        StoredFile f = files.get(m.getImageFileId());
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(f.getContentType())).body(files.resource(f));
    }

    private static String abbreviate(String s) {
        if (s == null) return "";
        return s.length() > 120 ? s.substring(0, 120) + "…" : s;
    }
}
