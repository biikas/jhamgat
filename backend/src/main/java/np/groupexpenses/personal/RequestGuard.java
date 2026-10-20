package np.groupexpenses.personal;

import com.fasterxml.jackson.databind.MapperFeature;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.SerializationFeature;
import com.fasterxml.jackson.databind.json.JsonMapper;
import com.fasterxml.jackson.datatype.jsr310.JavaTimeModule;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Hashing;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.function.Supplier;

import static np.groupexpenses.personal.PersonalEntities.Request;
import static np.groupexpenses.personal.PersonalEntities.RequestRepository;

/**
 * Runs one money write exactly once per (owner, scope, request id), in one database transaction.
 * The request row is inserted first, so a concurrent retry with the same key waits on the unique index,
 * then replays the committed result. Same key with a different payload is IDEMPOTENCY_CONFLICT.
 */
@Component
public class RequestGuard {
    private static final ObjectMapper CANONICAL = JsonMapper.builder()
            .addModule(new JavaTimeModule())
            .configure(MapperFeature.SORT_PROPERTIES_ALPHABETICALLY, true)
            .configure(SerializationFeature.ORDER_MAP_ENTRIES_BY_KEYS, true)
            .configure(SerializationFeature.WRITE_DATES_AS_TIMESTAMPS, false)
            .build();

    private final RequestRepository requests;
    private final TransactionTemplate tx;

    public RequestGuard(RequestRepository requests, PlatformTransactionManager tm) {
        this.requests = requests;
        this.tx = new TransactionTemplate(tm);
    }

    public record Outcome(Long ref, boolean replayed) {}

    public Outcome run(Long owner, String scope, String requestId, Object payload, Supplier<Long> work) {
        MoneyAccess.requestId(requestId);
        String hash = hash(payload);
        try {
            return tx.execute(st -> {
                var existing = requests.findByOwnerIdAndScopeAndClientRequestId(owner, scope, requestId);
                if (existing.isPresent()) return replay(existing.get(), hash);
                Request r = new Request();
                r.setOwnerId(owner);
                r.setScope(scope);
                r.setClientRequestId(requestId);
                r.setPayloadHash(hash);
                requests.saveAndFlush(r);
                r.setResultRef(work.get());
                requests.save(r);
                return new Outcome(r.getResultRef(), false);
            });
        } catch (DataIntegrityViolationException race) {
            // Another request with this key committed first: answer with its result.
            Outcome o = tx.execute(st -> requests.findByOwnerIdAndScopeAndClientRequestId(owner, scope, requestId)
                    .map(r -> replay(r, hash)).orElse(null));
            if (o == null) throw race;
            return o;
        }
    }

    /** Runs a write in its own transaction without request tracking (used for derived housekeeping). */
    public <T> T inTransaction(Supplier<T> work) {
        return tx.execute(st -> work.get());
    }

    private static Outcome replay(Request r, String hash) {
        if (!r.getPayloadHash().equals(hash)) {
            throw ApiException.conflict("IDEMPOTENCY_CONFLICT",
                    "This request was already used for different details. Nothing new was saved.");
        }
        return new Outcome(r.getResultRef(), true);
    }

    /** SHA-256 of the canonical JSON of the payload, without the request id itself. */
    @SuppressWarnings("unchecked")
    static String hash(Object payload) {
        try {
            Map<String, Object> m = payload instanceof Map<?, ?> p ? new LinkedHashMap<>((Map<String, Object>) p)
                    : CANONICAL.convertValue(payload, LinkedHashMap.class);
            m.remove("clientRequestId");
            return Hashing.sha256(CANONICAL.writeValueAsString(m));
        } catch (Exception e) {
            throw new IllegalStateException("Couldn't hash request", e);
        }
    }
}
