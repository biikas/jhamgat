package np.groupexpenses.file;

import lombok.RequiredArgsConstructor;
import np.groupexpenses.common.ApiException;
import np.groupexpenses.common.Hashing;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.web.multipart.MultipartFile;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;

/** Local-disk storage for dev. Production swaps this for private object storage with signed URLs. */
@Service
@RequiredArgsConstructor
public class FileService {
    private final StoredFileRepository repo;

    @Value("${app.upload.dir:./data/uploads}")
    private String dir;
    @Value("${app.upload.max-bytes:8388608}")
    private long maxBytes;
    @Value("${app.upload.allowed-types:image/jpeg,image/png,image/webp,application/pdf}")
    private List<String> allowedTypes;

    public Map<String, Object> limits() {
        return Map.of("maxBytes", maxBytes, "allowedTypes", allowedTypes);
    }

    public StoredFile store(Long ownerId, StoredFile.Purpose purpose, MultipartFile file) {
        if (file == null || file.isEmpty()) throw ApiException.bad("FILE_INVALID", "That file is empty or couldn't be read.");
        if (file.getSize() > maxBytes) {
            throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE",
                    "That file is larger than " + (maxBytes / 1024 / 1024) + " MB. Crop it or choose a smaller one.");
        }
        String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
        if (!allowedTypes.contains(type)) {
            throw ApiException.bad("FILE_TYPE", "This file type isn't supported. Use a JPG, PNG, WebP or PDF.");
        }
        if (purpose == StoredFile.Purpose.QR && type.equals("application/pdf")) {
            throw ApiException.bad("FILE_TYPE", "Upload the QR as an image (JPG or PNG).");
        }
        if ((purpose == StoredFile.Purpose.AVATAR || purpose == StoredFile.Purpose.POST_IMAGE) && !type.startsWith("image/")) {
            throw ApiException.bad("FILE_TYPE", "Choose a photo (JPG or PNG).");
        }
        try {
            String key = Hashing.randomToken();
            Path root = Path.of(dir);
            Files.createDirectories(root);
            file.transferTo(root.resolve(key).toAbsolutePath());
            StoredFile f = new StoredFile();
            f.setOwnerId(ownerId);
            f.setPurpose(purpose);
            f.setContentType(type);
            f.setSizeBytes(file.getSize());
            f.setStorageKey(key);
            return repo.save(f);
        } catch (IOException e) {
            throw new ApiException(HttpStatus.SERVICE_UNAVAILABLE, "UPLOAD_FAILED",
                    "Upload failed. Your other details are kept; try again.");
        }
    }

    public StoredFile get(Long id) {
        return repo.findById(id).orElseThrow(() -> ApiException.notFound("File"));
    }

    public byte[] read(StoredFile f) {
        try {
            return Files.readAllBytes(Path.of(dir).resolve(f.getStorageKey()));
        } catch (IOException e) {
            throw ApiException.notFound("File");
        }
    }

    public StoredFile requireOwned(Long id, Long ownerId, StoredFile.Purpose purpose) {
        StoredFile f = get(id);
        if (!f.getOwnerId().equals(ownerId) || f.getPurpose() != purpose) throw ApiException.notFound("File");
        return f;
    }
}
