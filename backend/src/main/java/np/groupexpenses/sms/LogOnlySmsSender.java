package np.groupexpenses.sms;

import lombok.RequiredArgsConstructor;
import lombok.extern.slf4j.Slf4j;
import org.springframework.stereotype.Component;

/** Placeholder until Sparrow SMS is integrated: writes the message to sms_log and sends nothing. */
@Slf4j
@Component
@RequiredArgsConstructor
public class LogOnlySmsSender implements SmsSender {
    private final SmsLogRepository logs;

    @Override
    public void send(String phone, String message, String purpose) {
        SmsLog row = new SmsLog();
        row.setPhone(phone);
        row.setMessage(message);
        row.setPurpose(purpose);
        row.setProvider("LOG_ONLY");
        row.setStatus("LOGGED");
        logs.save(row);
        log.info("SMS logged (not sent) to {} for {}", phone, purpose);
    }
}
