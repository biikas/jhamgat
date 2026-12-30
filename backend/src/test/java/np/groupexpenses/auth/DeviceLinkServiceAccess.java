package np.groupexpenses.auth;

/** Test access to package-private helpers. */
public final class DeviceLinkServiceAccess {
    private DeviceLinkServiceAccess() {}
    public static String desktopName(String ua) { return DeviceLinkService.desktopName(ua); }
}
