package np.groupexpenses.profile;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.activity.ActivityService;
import np.groupexpenses.auth.RecentAuth;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.file.FileService;
import np.groupexpenses.file.StoredFile;
import np.groupexpenses.payment.PaymentClaim;
import np.groupexpenses.payment.PaymentRepos.ClaimRepository;
import jakarta.persistence.EntityManager;
import jakarta.persistence.PersistenceContext;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.web.multipart.MultipartFile;

import java.time.Instant;
import java.util.*;

@Service
@RequiredArgsConstructor
public class ProfileService {
    private final ReceivingProfileRepository repo;
    private final FileService files;
    private final ActivityService activity;
    private final ClaimRepository claims;
    @PersistenceContext
    private EntityManager em;

    public record ProfileInput(String providerLabel, String recipientName, String accountIdentifier, Long qrFileId,
                               boolean makeDefault, boolean confirmNameMismatch) {}

    public Map<String, Object> view(ReceivingProfile p) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", p.getId());
        m.put("providerLabel", p.getProviderLabel());
        m.put("recipientName", p.getRecipientName());
        m.put("accountIdentifier", p.getAccountIdentifier());
        m.put("qrPayload", p.getQrPayload());
        m.put("qrFileId", p.getQrFileId());
        m.put("decodeStatus", p.getDecodeStatus());
        m.put("decodedName", p.getDecodedName());
        m.put("isDefault", p.isDefault());
        m.put("sourceLabel", p.getQrFileId() == null ? "Entered manually · not verified" : "Uploaded by owner · not verified");
        m.put("createdAt", p.getCreatedAt());
        m.put("retired", p.getRetiredAt() != null);
        return m;
    }

    public List<Map<String, Object>> list(Long userId) {
        return repo.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId).stream().map(this::view).toList();
    }

    /** Uploads a QR image and previews what we could read. Nothing is saved to the profile yet. */
    public Map<String, Object> decode(Long userId, MultipartFile image) {
        StoredFile f = files.store(userId, StoredFile.Purpose.QR, image);
        QrDecoder.Result r = QrDecoder.decode(files.read(f));
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("fileId", f.getId());
        m.put("status", r.status());
        m.put("payload", r.payload());
        m.put("decodedName", r.name());
        m.put("message", switch (r.status()) {
            case "DECODED" -> "We read this QR. Check the name and details match your account.";
            case "UNSUPPORTED" -> "This QR isn't a payment format we recognise. Friends will see the image as you uploaded it.";
            default -> "We couldn't read a QR in this image. Try a sharper, uncropped screenshot from your banking app.";
        });
        return m;
    }

    @Transactional
    public Map<String, Object> create(Long userId, ProfileInput in) {
        RecentAuth.require();
        ReceivingProfile p = build(userId, in);
        List<ReceivingProfile> existing = repo.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId);
        boolean makeDefault = in.makeDefault() || existing.isEmpty();
        if (makeDefault) existing.forEach(x -> { x.setDefault(false); repo.save(x); });
        p.setDefault(makeDefault);
        p = repo.save(p);
        alertChange(userId, "Payment details added", p.snapshot());
        activity.resolve("PROFILE", userId, "PAYMENT_DETAILS_REQUEST");
        return view(p);
    }

    /** Edits never mutate: the old destination is retired and kept for claims that used it. */
    @Transactional
    public Map<String, Object> replace(Long userId, Long id, ProfileInput in) {
        RecentAuth.require();
        ReceivingProfile old = owned(userId, id);
        ReceivingProfile p = build(userId, in);
        p.setDefault(old.isDefault() || in.makeDefault());
        p = repo.save(p);
        old.setRetiredAt(Instant.now());
        old.setDefault(false);
        old.setReplacedById(p.getId());
        repo.save(old);
        if (p.isDefault()) {
            for (ReceivingProfile x : repo.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId)) {
                if (!x.getId().equals(p.getId()) && x.isDefault()) { x.setDefault(false); repo.save(x); }
            }
        }
        alertChange(userId, "Payment details changed", p.snapshot() + ". Payments already reported keep the old details.");
        return view(p);
    }

    @Transactional
    public void makeDefault(Long userId, Long id) {
        RecentAuth.require();
        ReceivingProfile p = owned(userId, id);
        for (ReceivingProfile x : repo.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId)) {
            x.setDefault(x.getId().equals(p.getId()));
            repo.save(x);
        }
        alertChange(userId, "Default payment details changed", p.snapshot());
    }

    public Map<String, Object> usage(Long userId, Long id) {
        owned(userId, id);
        long pending = claims.findByDestinationProfileIdAndStatusIn(id, PaymentClaim.RESERVING).size();
        return Map.of("pendingClaims", pending,
                "message", pending == 0 ? "No pending payments use these details."
                        : pending + " reported payment(s) used these details. They keep a copy; check your account for them.");
    }

    @Transactional
    public void remove(Long userId, Long id) {
        RecentAuth.require();
        ReceivingProfile p = owned(userId, id);
        p.setRetiredAt(Instant.now());
        boolean wasDefault = p.isDefault();
        p.setDefault(false);
        repo.save(p);
        if (wasDefault) {
            repo.findByUserIdAndRetiredAtIsNullOrderByIdAsc(userId).stream().findFirst().ifPresent(x -> { x.setDefault(true); repo.save(x); });
        }
        alertChange(userId, "Payment details removed", p.snapshot());
    }

    /**
     * App 0.1.39 drops the decode answer: it force-closes its connections when it comes back from the cropper, just
     * as the upload finishes, so the QR is stored here but the screen says "Can't reach Jhamgat" and saves with no QR.
     * Until a fixed app is out, a save with no QR picks up that person's latest QR upload from the last 15 minutes
     * that no payment details use yet.
     */
    private ProfileInput withLostQr(Long userId, ProfileInput in) {
        if (in.qrFileId() != null) return in;
        List<Long> ids = em.createQuery("select f.id from StoredFile f where f.ownerId = :u and f.purpose = :p and f.createdAt > :since"
                        + " and not exists (select 1 from ReceivingProfile r where r.qrFileId = f.id) order by f.id desc", Long.class)
                .setParameter("u", userId).setParameter("p", StoredFile.Purpose.QR)
                .setParameter("since", Instant.now().minusSeconds(15 * 60)).setMaxResults(1).getResultList();
        if (ids.isEmpty()) return in;
        return new ProfileInput(in.providerLabel(), in.recipientName(), in.accountIdentifier(), ids.get(0), in.makeDefault(), in.confirmNameMismatch());
    }

    private ReceivingProfile build(Long userId, ProfileInput in) {
        in = withLostQr(userId, in);
        if (in.providerLabel() == null || in.providerLabel().isBlank()) throw ApiException.bad("PROVIDER_REQUIRED", "Name the wallet or bank, like eSewa or Khalti.");
        if (in.recipientName() == null || in.recipientName().isBlank()) throw ApiException.bad("NAME_REQUIRED", "Enter the account holder's name as your bank shows it.");
        if (in.qrFileId() == null && (in.accountIdentifier() == null || in.accountIdentifier().isBlank())) {
            throw ApiException.bad("DETAILS_REQUIRED", "Add a QR image or an account / wallet ID so friends can pay you.");
        }
        ReceivingProfile p = new ReceivingProfile();
        p.setUserId(userId);
        p.setProviderLabel(in.providerLabel().trim());
        p.setRecipientName(in.recipientName().trim());
        p.setAccountIdentifier(in.accountIdentifier() == null || in.accountIdentifier().isBlank() ? null : in.accountIdentifier().trim());
        if (in.qrFileId() != null) {
            StoredFile f = files.requireOwned(in.qrFileId(), userId, StoredFile.Purpose.QR);
            QrDecoder.Result r = QrDecoder.decode(files.read(f));
            p.setQrFileId(f.getId());
            p.setQrPayload(r.payload());
            p.setDecodeStatus(r.status());
            p.setDecodedName(r.name());
            if (r.name() != null && !namesMatch(r.name(), in.recipientName()) && !in.confirmNameMismatch()) {
                throw ApiException.conflict("NAME_MISMATCH",
                        "The QR says \"" + r.name() + "\" but you entered \"" + in.recipientName().trim()
                                + "\". Friends will see both. Continue only if this account is yours.",
                        Map.of("decodedName", r.name()));
            }
        }
        return p;
    }

    static boolean namesMatch(String a, String b) {
        String x = a.toLowerCase().replaceAll("[^a-z]", "");
        String y = b.toLowerCase().replaceAll("[^a-z]", "");
        return x.contains(y) || y.contains(x);
    }

    private ReceivingProfile owned(Long userId, Long id) {
        return repo.findById(id).filter(p -> p.getUserId().equals(userId) && p.getRetiredAt() == null)
                .orElseThrow(() -> ApiException.notFound("Payment details"));
    }

    private void alertChange(Long userId, String title, String body) {
        activity.notify(userId, "PAYMENTS", "DESTINATION_CHANGED", title,
                body + " If this wasn't you, sign out other devices and contact support.", null, null, "PROFILE", userId, false);
    }
}
