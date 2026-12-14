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
    /** Videos (official posts from the admin panel only) are MP4 and may be bigger than photos. */
    @Value("${app.upload.video-max-bytes:83886080}")
    private long videoMaxBytes;
    @Value("${app.upload.story-video-max-bytes:52428800}")
    private long storyVideoMaxBytes;

    public Map<String, Object> limits() {
        return Map.of("maxBytes", maxBytes, "allowedTypes", allowedTypes);
    }

    public StoredFile store(Long ownerId, StoredFile.Purpose purpose, MultipartFile file) {
        if (file == null || file.isEmpty()) throw ApiException.bad("FILE_INVALID", "That file is empty or couldn't be read.");
        if (purpose == StoredFile.Purpose.POST_VIDEO) {
            String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
            if (!type.equals("video/mp4")) throw ApiException.bad("FILE_TYPE", "Upload the video as an MP4.");
            if (file.getSize() > videoMaxBytes) {
                throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE", "Videos can be up to " + (videoMaxBytes / 1024 / 1024) + " MB.");
            }
            return save(ownerId, purpose, type, file);
        }
        if (purpose == StoredFile.Purpose.STORY_VIDEO) {
            // Straight from the phone's camera or gallery; the story plays at most 10 seconds of it.
            String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
            if (!List.of("video/mp4", "video/quicktime", "video/3gpp", "video/webm").contains(type)) {
                throw ApiException.bad("FILE_TYPE", "That video type isn't supported. Use an MP4.");
            }
            if (file.getSize() > storyVideoMaxBytes) {
                throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE", "Story videos can be up to " + (storyVideoMaxBytes / 1024 / 1024) + " MB. Choose a shorter clip.");
            }
            return save(ownerId, purpose, type, file);
        }
        if (purpose == StoredFile.Purpose.CHAT_VIDEO) {
            String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
            if (!List.of("video/mp4", "video/quicktime", "video/3gpp", "video/webm").contains(type)) {
                throw ApiException.bad("FILE_TYPE", "That video type isn't supported. Use an MP4.");
            }
            if (file.getSize() > storyVideoMaxBytes) {
                throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE", "Videos in chat can be up to " + (storyVideoMaxBytes / 1024 / 1024) + " MB. Choose a shorter clip.");
            }
            return save(ownerId, purpose, type, file);
        }
        if (purpose == StoredFile.Purpose.CHAT_VOICE) {
            String type = file.getContentType() == null ? "" : file.getContentType().toLowerCase();
            if (!List.of("audio/mp4", "audio/m4a", "audio/x-m4a", "audio/aac", "audio/mpeg", "audio/ogg", "audio/webm", "audio/wav").contains(type)) {
                throw ApiException.bad("FILE_TYPE", "That audio type isn't supported.");
            }
            if (file.getSize() > 10L * 1024 * 1024) {
                throw new ApiException(HttpStatus.PAYLOAD_TOO_LARGE, "FILE_TOO_LARGE", "Voice messages can be up to 10 MB.");
            }
            return save(ownerId, purpose, type, file);
        }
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
        if ((purpose == StoredFile.Purpose.AVATAR || purpose == StoredFile.Purpose.POST_IMAGE || purpose == StoredFile.Purpose.STORY_IMAGE) && !type.startsWith("image/")) {
            throw ApiException.bad("FILE_TYPE", "Choose a photo (JPG or PNG).");
        }
        return save(ownerId, purpose, type, file);
    }

    private StoredFile save(Long ownerId, StoredFile.Purpose purpose, String type, MultipartFile file) {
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

    /** The file on disk, so videos can be sent in parts (HTTP Range) instead of all at once. */
    public org.springframework.core.io.Resource resource(StoredFile f) {
        org.springframework.core.io.FileSystemResource r = new org.springframework.core.io.FileSystemResource(Path.of(dir).resolve(f.getStorageKey()));
        if (!r.exists()) throw ApiException.notFound("File");
        return r;
    }

    public byte[] read(StoredFile f) {
        try {
            return Files.readAllBytes(Path.of(dir).resolve(f.getStorageKey()));
        } catch (IOException e) {
            throw ApiException.notFound("File");
        }
    }

    /** Removes the file from disk and its record (expired stories). */
    public void delete(StoredFile f) {
        try {
            Files.deleteIfExists(Path.of(dir).resolve(f.getStorageKey()));
        } catch (IOException ignored) {
            // Left on disk; the record goes anyway so nobody can read it.
        }
        repo.delete(f);
    }

    public StoredFile requireOwned(Long id, Long ownerId, StoredFile.Purpose purpose) {
        StoredFile f = get(id);
        if (!f.getOwnerId().equals(ownerId) || f.getPurpose() != purpose) throw ApiException.notFound("File");
        return f;
    }
}
