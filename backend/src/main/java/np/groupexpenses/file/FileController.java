package np.groupexpenses.file;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Auth;
import np.groupexpenses.chat.MessageRepository;
import np.groupexpenses.expense.ExpenseAccess;
import np.groupexpenses.expense.Repos.ExpenseRepository;
import np.groupexpenses.group.GroupAccess;
import np.groupexpenses.group.MembershipRepository;
import np.groupexpenses.group.Membership;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import np.groupexpenses.profile.ReceivingProfileRepository;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;
import org.springframework.web.multipart.MultipartFile;

import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;

@RestController
@RequestMapping("/api/files")
@RequiredArgsConstructor
public class FileController {
    private final FileService files;
    private final ExpenseRepository expenses;
    private final ExpenseAccess expenseAccess;
    private final ClaimRepository claims;
    private final ReceivingProfileRepository profiles;
    private final MembershipRepository memberships;
    private final MessageRepository messages;
    private final GroupAccess access;
    private final np.groupexpenses.community.CommunityService community;
    private final np.groupexpenses.story.StoryService stories;

    @GetMapping("/limits")
    public Map<String, Object> limits() { return files.limits(); }

    @PostMapping
    public Map<String, Object> upload(@Auth Long userId, @RequestParam("file") MultipartFile file, @RequestParam("purpose") String purpose) {
        StoredFile.Purpose p = StoredFile.Purpose.valueOf(purpose);
        StoredFile f = files.store(userId, p, file);
        return Map.of("id", f.getId(), "contentType", f.getContentType(), "size", f.getSizeBytes());
    }

    @GetMapping("/{id}")
    public ResponseEntity<?> get(@Auth Long userId, @PathVariable Long id) {
        StoredFile f = files.get(id);
        if (!canRead(userId, f)) throw ApiException.notFound("File");
        // Videos stream: the player asks for byte ranges and Spring answers 206 Partial Content.
        if (f.getPurpose() == StoredFile.Purpose.POST_VIDEO || f.getPurpose() == StoredFile.Purpose.STORY_VIDEO) {
            return ResponseEntity.ok().contentType(MediaType.parseMediaType(f.getContentType()))
                    .cacheControl(CacheControl.maxAge(java.time.Duration.ofDays(1)).cachePrivate()).body(files.resource(f));
        }
        // A new photo gets a new file id, so a profile photo can be cached; everything else is private and never cached.
        // Story photos never change either and are gone within a day.
        CacheControl cache = f.getPurpose() == StoredFile.Purpose.AVATAR
                ? CacheControl.maxAge(java.time.Duration.ofDays(7)).cachePrivate()
                : f.getPurpose() == StoredFile.Purpose.STORY_IMAGE ? CacheControl.maxAge(java.time.Duration.ofDays(1)).cachePrivate() : CacheControl.noStore();
        return ResponseEntity.ok().contentType(MediaType.parseMediaType(f.getContentType()))
                .cacheControl(cache).body(files.read(f));
    }

    /** Receipts: people who can see the bill. Proofs: sender and recipient only. QR: people who share a group or a claim. */
    private boolean canRead(Long userId, StoredFile f) {
        if (f.getOwnerId().equals(userId)) return true;
        return switch (f.getPurpose()) {
            case RECEIPT -> expenses.findByReceiptFileId(f.getId()).stream()
                    .anyMatch(e -> expenseAccess.canView(e, userId));
            case PROOF -> claims.findByProofFileId(f.getId()).stream()
                    .anyMatch(c -> userId.equals(c.getSenderId()) || userId.equals(c.getRecipientId()));
            case QR -> profiles.existsByQrFileId(f.getId()) && sharesGroup(userId, f.getOwnerId());
            // Profile photos: anyone who shares a group (or a payment) with the person, like their name…
            // …and anyone who sees their posts (contacts, and the verified Jhamgat account for everyone).
            case AVATAR -> sharesGroup(userId, f.getOwnerId()) || community.seesPostsOf(userId, f.getOwnerId());
            // Community photos: whoever can see the post (public posts: everyone signed in).
            case POST_IMAGE -> community.canViewImage(userId, f.getId());
            case POST_VIDEO -> community.canViewVideo(userId, f.getId());
            // Comment photos: whoever can see the post the comment is on.
            case COMMENT_IMAGE -> community.canViewCommentImage(userId, f.getId());
            // Story photos and videos: the people it's shared with, until it expires.
            case STORY_IMAGE, STORY_VIDEO -> stories.canViewFile(userId, f.getId());
            case CHAT_IMAGE -> messages.findByImageFileId(f.getId()).stream()
                    .anyMatch(m -> access.membership(m.getGroupId(), userId)
                            .filter(x -> x.isActive() && !m.getCreatedAt().isBefore(x.getJoinedAt())).isPresent());
        };
    }

    private boolean sharesGroup(Long a, Long b) {
        Set<Long> ga = memberships.findByUserId(a).stream().filter(Membership::isActive).map(Membership::getGroupId).collect(Collectors.toSet());
        return memberships.findByUserId(b).stream().filter(Membership::isActive).anyMatch(m -> ga.contains(m.getGroupId()))
                || claims.existsBySenderIdAndRecipientId(a, b);
    }
}
