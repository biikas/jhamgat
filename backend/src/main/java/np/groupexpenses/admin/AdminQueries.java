package np.groupexpenses.admin;

import jakarta.persistence.EntityManager;
import jakarta.persistence.TypedQuery;
import lombok.RequiredArgsConstructor;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

import java.util.*;

/** Small JPQL helpers for the read-only admin screens. */
@Service
@RequiredArgsConstructor
@Transactional(readOnly = true)
public class AdminQueries {
    public static final int PAGE_SIZE = 25;

    private final EntityManager em;

    public long count(String jpql, Map<String, ?> params) {
        Object r = query(jpql, Object.class, params).getSingleResult();
        return r == null ? 0 : ((Number) r).longValue();
    }

    public long count(String jpql) { return count(jpql, Map.of()); }

    public <T> List<T> list(String jpql, Class<T> type, Map<String, ?> params, int limit) {
        TypedQuery<T> q = query(jpql, type, params);
        if (limit > 0) q.setMaxResults(limit);
        return q.getResultList();
    }

    public <T> List<T> list(String jpql, Class<T> type, Map<String, ?> params) { return list(jpql, type, params, 0); }

    public List<Object[]> rows(String jpql, Map<String, ?> params) { return list(jpql, Object[].class, params, 0); }

    /**
     * {@code from} is everything after SELECT, starting with "from Entity alias ...", without ORDER BY.
     * {@code alias} is the selected entity alias, {@code order} the ORDER BY clause.
     */
    public <T> Paged<T> page(Class<T> type, String alias, String from, String order, Map<String, ?> params, int page) {
        int p = Math.max(0, page);
        long total = count("select count(" + alias + ") " + from, params);
        List<T> items = query("select " + alias + " " + from + " order by " + order, type, params)
                .setFirstResult(p * PAGE_SIZE).setMaxResults(PAGE_SIZE).getResultList();
        return new Paged<>(items, p, PAGE_SIZE, total);
    }

    /** id → value for "select key, value from ... where key in :ids group by key" style queries. */
    public Map<Long, Long> longMap(String jpql, Collection<Long> ids) {
        Map<Long, Long> out = new HashMap<>();
        if (ids.isEmpty()) return out;
        for (Object[] r : rows(jpql, Map.of("ids", ids))) out.put((Long) r[0], r[1] == null ? 0 : ((Number) r[1]).longValue());
        return out;
    }

    public <T> T find(Class<T> type, Long id) { return id == null ? null : em.find(type, id); }

    private <T> TypedQuery<T> query(String jpql, Class<T> type, Map<String, ?> params) {
        TypedQuery<T> q = em.createQuery(jpql, type);
        params.forEach(q::setParameter);
        return q;
    }

    /** Builder for optional filters: {@code where("lower(u.phone) like :q", "q", like(q))}. */
    public static final class Filter {
        private final StringBuilder where = new StringBuilder();
        private final Map<String, Object> params = new LinkedHashMap<>();

        public Filter and(String clause) {
            where.append(where.isEmpty() ? " where " : " and ").append(clause);
            return this;
        }

        public Filter and(String clause, String name, Object value) {
            if (value == null || (value instanceof String s && s.isBlank())) return this;
            params.put(name, value);
            return and(clause);
        }

        public String where() { return where.toString(); }

        public Map<String, Object> params() { return params; }
    }

    public static String like(String q) {
        return q == null || q.isBlank() ? null : "%" + q.trim().toLowerCase(Locale.ROOT) + "%";
    }

    public static Long asLong(String q) {
        if (q == null) return null;
        try { return Long.parseLong(q.trim().replaceFirst("^#", "")); } catch (NumberFormatException e) { return null; }
    }
}
