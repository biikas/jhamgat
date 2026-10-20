package np.groupexpenses.admin;

/** A record requested in the admin panel doesn't exist. Rendered as a friendly 404 page. */
public class AdminNotFound extends RuntimeException {
    public AdminNotFound(String what) { super(what + " was not found."); }
}
