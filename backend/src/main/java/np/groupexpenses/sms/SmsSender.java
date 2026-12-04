package np.groupexpenses.sms;

/**
 * Sends a text message and records it in sms_log. {@link SparrowSmsSender} delivers through Sparrow SMS when
 * app.sms.sparrow.token is set, and otherwise only logs the message.
 */
public interface SmsSender {
    void send(String phone, String message, String purpose);

    /** True when messages really go out (a provider is configured), false when they are only logged. */
    default boolean isLive() { return false; }
}
