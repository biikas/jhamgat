package np.groupexpenses.sms;

/**
 * Sends a text message. The current implementation ({@link LogOnlySmsSender}) only records it in sms_log.
 * To go live, add a Sparrow SMS implementation (mark it @Primary or make LogOnlySmsSender conditional) that
 * calls the provider and updates the same log row with status SENT/FAILED and the provider reference.
 */
public interface SmsSender {
    void send(String phone, String message, String purpose);
}
