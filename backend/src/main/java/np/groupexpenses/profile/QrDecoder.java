package np.groupexpenses.profile;

import com.google.zxing.*;
import com.google.zxing.client.j2se.BufferedImageLuminanceSource;
import com.google.zxing.common.HybridBinarizer;

import javax.imageio.ImageIO;
import java.awt.image.BufferedImage;
import java.io.ByteArrayInputStream;
import java.util.HashMap;
import java.util.Map;

/**
 * Reads a QR image and, when it follows the EMVCo merchant-presented format used by NepalPay/Fonepay,
 * extracts the merchant name (tag 59). We only preview; we never claim the details are verified.
 */
public final class QrDecoder {
    private QrDecoder() {}

    public record Result(String status, String payload, String name) {}

    public static Result decode(byte[] image) {
        try {
            BufferedImage img = ImageIO.read(new ByteArrayInputStream(image));
            if (img == null) return new Result("UNREADABLE", null, null);
            BinaryBitmap bitmap = new BinaryBitmap(new HybridBinarizer(new BufferedImageLuminanceSource(img)));
            Map<DecodeHintType, Object> hints = new HashMap<>();
            hints.put(DecodeHintType.TRY_HARDER, Boolean.TRUE);
            hints.put(DecodeHintType.POSSIBLE_FORMATS, java.util.List.of(BarcodeFormat.QR_CODE));
            String text = new MultiFormatReader().decode(bitmap, hints).getText();
            return interpret(text);
        } catch (NotFoundException e) {
            return new Result("UNREADABLE", null, null);
        } catch (Exception e) {
            return new Result("UNREADABLE", null, null);
        }
    }

    public static Result interpret(String text) {
        if (text == null || text.isBlank()) return new Result("UNREADABLE", null, null);
        if (text.startsWith("000201")) {
            Map<String, String> tags = parseTlv(text);
            return new Result("DECODED", text, tags.get("59"));
        }
        if (text.startsWith("SAMPLE-NOT-PAYABLE")) {
            String[] parts = text.split("\\|");
            return new Result("DECODED", text, parts.length > 2 ? parts[2] : null);
        }
        // A web link, contact card or other content is not a payment QR we can describe.
        return new Result("UNSUPPORTED", text, null);
    }

    static Map<String, String> parseTlv(String s) {
        Map<String, String> out = new HashMap<>();
        int i = 0;
        try {
            while (i + 4 <= s.length()) {
                String tag = s.substring(i, i + 2);
                int len = Integer.parseInt(s.substring(i + 2, i + 4));
                if (i + 4 + len > s.length()) break;
                out.put(tag, s.substring(i + 4, i + 4 + len));
                i += 4 + len;
            }
        } catch (NumberFormatException ignored) {
            // Malformed tail; keep what parsed.
        }
        return out;
    }
}
