package np.groupexpenses.admin;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.admin.AdminRepos.AdminAuditRepository;
import np.groupexpenses.community.CommunityEntities.*;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.group.Group;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.stereotype.Controller;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.ui.Model;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.servlet.mvc.support.RedirectAttributes;

import java.time.Instant;
import java.util.*;

/** Community moderation: see posts and comments, hide what breaks the rules (the author still sees it, marked hidden). */
@Controller
@RequestMapping("/admin/community")
@RequiredArgsConstructor
public class AdminCommunityController {
    private final AdminQueries q;
    private final AdminLookups lookups;
    private final PostRepository posts;
    private final PostCommentRepository comments;
    private final AdminAuditService audit;
    private final AdminAuditRepository auditLog;
    private final FileService files;
    private final np.groupexpenses.community.CommunityService community;
    private final np.groupexpenses.story.StoryService stories;

    @GetMapping
    public String list(@RequestParam(required = false) String q, @RequestParam(required = false) String visibility,
                       @RequestParam(required = false, defaultValue = "visible") String status, @RequestParam(required = false) Long userId,
                       @RequestParam(defaultValue = "0") int page, Model model) {
        AdminQueries.Filter f = new AdminQueries.Filter();
        Long id = AdminQueries.asLong(q);
        if (id != null) f.and("p.id = :id", "id", id);
        else f.and("(lower(p.body) like :q or lower(p.place) like :q)", "q", AdminQueries.like(q));
        f.and("p.visibility = :v", "v", visibility);
        f.and("p.authorId = :u", "u", userId);
        switch (status) {
            case "hidden" -> f.and("p.hiddenAt is not null and p.deletedAt is null");
            case "deleted" -> f.and("p.deletedAt is not null");
            case "all" -> { }
            default -> f.and("p.hiddenAt is null and p.deletedAt is null");
        }
        Paged<Post> p = this.q.page(Post.class, "p", "from Post p" + f.where(), "p.id desc", f.params(), page);
        model.addAttribute("page", p);
        model.addAttribute("users", lookups.users(AdminLookups.ids(p.items(), Post::getAuthorId)));
        model.addAttribute("groups", lookups.groups(AdminLookups.ids(p.items(), Post::getGroupId)));
        model.addAttribute("q", q);
        model.addAttribute("visibility", visibility);
        model.addAttribute("status", status);
        model.addAttribute("userId", userId);
        Instant d7 = Instant.now().minus(java.time.Duration.ofDays(7));
        model.addAttribute("stats", Map.of(
                "posts", this.q.count("select count(p) from Post p where p.deletedAt is null"),
                "posts7d", this.q.count("select count(p) from Post p where p.createdAt >= :t", Map.of("t", d7)),
                "comments7d", this.q.count("select count(c) from PostComment c where c.createdAt >= :t", Map.of("t", d7)),
                "supports7d", this.q.count("select count(s) from PostSupport s where s.createdAt >= :t", Map.of("t", d7)),
                "hidden", this.q.count("select count(p) from Post p where p.hiddenAt is not null and p.deletedAt is null"),
                "reports", this.q.count("select count(r) from ContentReport r where r.targetType in ('POST','COMMENT') and r.status in :s",
                        Map.of("s", AdminReportsController.OPEN))));
        var official = community.officialAccount();
        model.addAttribute("officialStories", stories.liveOfficial(official.getId()));
        return "admin/community";
    }

    /** A story from the Jhamgat account: everyone with Stories sees it in their story row, for [hours]. */
    @PostMapping("/story")
    public String story(@RequestParam org.springframework.web.multipart.MultipartFile file, @RequestParam(defaultValue = "24") int hours,
                        @RequestParam(required = false) String caption, RedirectAttributes flash) {
        try {
            var account = community.officialAccount();
            String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
            StoredFile f = files.store(account.getId(), type.startsWith("video/") ? StoredFile.Purpose.STORY_VIDEO : StoredFile.Purpose.STORY_IMAGE, file);
            var s = stories.createOfficial(account.getId(), f, hours, caption);
            audit.log("OFFICIAL_STORY", "STORY", s.getId(), s.getMediaType() + " for " + hours + " h" + (s.getCaption() == null ? "" : " · " + s.getCaption()));
            flash.addFlashAttribute("ok", "Story added. Everyone sees it in their story row for " + hours + " hours.");
        } catch (np.groupexpenses.common.ApiException e) {
            flash.addFlashAttribute("error", e.getMessage());
        }
        return "redirect:/admin/community";
    }

    @PostMapping("/story/{id}/delete")
    public String deleteStory(@PathVariable Long id, RedirectAttributes flash) {
        stories.deleteOfficial(community.officialAccount().getId(), id);
        audit.log("OFFICIAL_STORY_DELETED", "STORY", id, null);
        flash.addFlashAttribute("ok", "Story removed.");
        return "redirect:/admin/community";
    }

    /** The story's photo or video, for the admin list. */
    @GetMapping("/story/file/{fileId}")
    public org.springframework.http.ResponseEntity<?> storyFile(@PathVariable Long fileId) {
        StoredFile f = files.get(fileId);
        if (f.getPurpose() != StoredFile.Purpose.STORY_IMAGE && f.getPurpose() != StoredFile.Purpose.STORY_VIDEO) throw np.groupexpenses.common.ApiException.notFound("File");
        return org.springframework.http.ResponseEntity.ok().contentType(org.springframework.http.MediaType.parseMediaType(f.getContentType())).body(files.resource(f));
    }

    /** A post from the official Jhamgat account, for everyone's news feed. */
    @PostMapping("/official")
    public String official(@RequestParam(required = false) String body,
                           @RequestParam(required = false) org.springframework.web.multipart.MultipartFile photo,
                           @RequestParam(required = false) org.springframework.web.multipart.MultipartFile video, RedirectAttributes flash) {
        try {
            var account = community.officialAccount();
            Long imageId = photo == null || photo.isEmpty() ? null : files.store(account.getId(), StoredFile.Purpose.POST_IMAGE, photo).getId();
            Long videoId = video == null || video.isEmpty() ? null : files.store(account.getId(), StoredFile.Purpose.POST_VIDEO, video).getId();
            Post p = community.createOfficial(body, imageId, videoId);
            String what = p.getBody() == null ? (videoId != null ? "(video)" : "(photo)") : p.getBody().length() > 120 ? p.getBody().substring(0, 120) + "…" : p.getBody();
            audit.log("OFFICIAL_POST", "POST", p.getId(), (videoId != null ? "[video] " : "") + what);
            flash.addFlashAttribute("ok", "Published. It's in everyone's news feed now.");
            return "redirect:/admin/community/" + p.getId();
        } catch (np.groupexpenses.common.ApiException e) {
            flash.addFlashAttribute("error", e.getMessage());
            return "redirect:/admin/community";
        }
    }

    @GetMapping("/{id}")
    public String detail(@PathVariable Long id, Model model) {
        Post p = posts.findById(id).orElseThrow(() -> new AdminNotFound("Post #" + id));
        List<PostComment> cs = q.list("select c from PostComment c where c.postId = :p order by c.id", PostComment.class, Map.of("p", id));
        Set<Long> userIds = new HashSet<>(AdminLookups.ids(cs, PostComment::getAuthorId));
        userIds.add(p.getAuthorId());
        model.addAttribute("post", p);
        model.addAttribute("comments", cs);
        model.addAttribute("group", q.find(Group.class, p.getGroupId()));
        model.addAttribute("users", lookups.users(userIds));
        model.addAttribute("reports", q.list("select r from ContentReport r where (r.targetType = 'POST' and r.targetId = :p) "
                + "or (r.targetType = 'COMMENT' and r.targetId in (select c.id from PostComment c where c.postId = :p)) order by r.id desc",
                np.groupexpenses.support.SupportEntities.ContentReport.class, Map.of("p", id)));
        model.addAttribute("history", auditLog.findTop20ByTargetTypeAndTargetIdOrderByIdDesc("POST", id));
        return "admin/post";
    }

    @GetMapping("/{id}/image")
    public ResponseEntity<byte[]> image(@PathVariable Long id) {
        Post p = posts.findById(id).orElseThrow(() -> new AdminNotFound("Post #" + id));
        if (p.getImageFileId() == null) throw new AdminNotFound("Photo");
        StoredFile f = files.get(p.getImageFileId());
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(f.getContentType())).cacheControl(CacheControl.noStore()).body(files.read(f));
    }

    /** The video of an official post, for the admin page's player (ranges, so it can seek). */
    @GetMapping("/{id}/video")
    public ResponseEntity<org.springframework.core.io.Resource> video(@PathVariable Long id) {
        Post p = posts.findById(id).orElseThrow(() -> new AdminNotFound("Post #" + id));
        if (p.getVideoFileId() == null) throw new AdminNotFound("Video");
        StoredFile f = files.get(p.getVideoFileId());
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(f.getContentType())).cacheControl(CacheControl.noStore()).body(files.resource(f));
    }

    @PostMapping("/{id}/hide")
    @Transactional
    public String hide(@PathVariable Long id, @RequestParam String reason, RedirectAttributes flash) {
        Post p = posts.findById(id).orElseThrow(() -> new AdminNotFound("Post #" + id));
        if (reason == null || reason.isBlank()) {
            flash.addFlashAttribute("error", "Write why you're hiding it. The reason is kept in the audit log.");
            return "redirect:/admin/community/" + id;
        }
        p.setHiddenAt(Instant.now());
        p.setHiddenReason(reason.trim());
        posts.save(p);
        audit.log("POST_HIDDEN", "POST", id, reason.trim());
        flash.addFlashAttribute("ok", "Post hidden. Only its author can still see it, marked as hidden.");
        return "redirect:/admin/community/" + id;
    }

    @PostMapping("/{id}/unhide")
    @Transactional
    public String unhide(@PathVariable Long id, RedirectAttributes flash) {
        Post p = posts.findById(id).orElseThrow(() -> new AdminNotFound("Post #" + id));
        p.setHiddenAt(null);
        p.setHiddenReason(null);
        posts.save(p);
        audit.log("POST_UNHIDDEN", "POST", id, null);
        flash.addFlashAttribute("ok", "Post visible again.");
        return "redirect:/admin/community/" + id;
    }

    @PostMapping("/comments/{cid}/hide")
    @Transactional
    public String hideComment(@PathVariable Long cid, @RequestParam(defaultValue = "false") boolean unhide, RedirectAttributes flash) {
        PostComment c = comments.findById(cid).orElseThrow(() -> new AdminNotFound("Comment #" + cid));
        c.setHiddenAt(unhide ? null : Instant.now());
        comments.save(c);
        posts.recountComments(c.getPostId());
        audit.log(unhide ? "COMMENT_UNHIDDEN" : "COMMENT_HIDDEN", "POST", c.getPostId(), "Comment #" + cid);
        flash.addFlashAttribute("ok", unhide ? "Comment visible again." : "Comment hidden.");
        return "redirect:/admin/community/" + c.getPostId();
    }
}
