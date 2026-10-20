package np.groupexpenses.auth;

/** Request-scoped holder of the current session, set by {@link AuthInterceptor}. */
public final class AuthContext {
    private static final ThreadLocal<AuthSession> CURRENT = new ThreadLocal<>();

    private AuthContext() {}

    static void set(AuthSession s) { CURRENT.set(s); }
    static void clear() { CURRENT.remove(); }

    public static AuthSession session() { return CURRENT.get(); }
}
