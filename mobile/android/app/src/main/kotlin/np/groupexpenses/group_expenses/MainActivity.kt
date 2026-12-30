package np.groupexpenses.group_expenses

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.speech.RecognizerIntent
import com.google.android.gms.common.api.ResolvableApiException
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.LocationSettingsRequest
import com.google.android.gms.location.Priority
import android.graphics.drawable.ColorDrawable
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.VibrationEffect
import android.os.Vibrator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

open class MainActivity : FlutterActivity() {
    private var ringtone: Ringtone? = null
    private var vibrating = false
    private var speechResult: MethodChannel.Result? = null
    private var locationResult: MethodChannel.Result? = null
    private var shareChannel: MethodChannel? = null
    /** Something shared into Jhamgat before Flutter asked for it (cold start). */
    private var pendingShare: Map<String, Any?>? = null

    companion object {
        private const val REQ_SPEECH = 7101
        private const val REQ_LOCATION = 7102
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) pendingShare = readShare(intent)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Android 12+: drop the system splash instantly instead of its default icon fade. Underneath is the
            // window background (drawable/launch_background: same teal, same symbol, same position), followed by
            // Flutter's first frame drawing the same again, so the hand-off is invisible.
            splashScreen.setOnExitAnimationListener { splashView -> splashView.remove() }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Share to Jhamgat: Flutter asks for what was shared at start ("initial"); later shares are pushed ("shared").
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jhamgat/share").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "initial" -> { result.success(pendingShare); pendingShare = null }
                    else -> result.notImplemented()
                }
            }
        }
        // The window starts as the launch drawable to avoid any flash before Flutter's first frame.
        // After the splash, Flutter asks us to switch to the app background so keyboard/resize edges match the UI.
        // The Nepali date block in the notification bar (PatroBlock.kt): the app hands over the next two weeks.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jhamgat/patro").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> { PatroBlock.save(applicationContext, call.arguments as String); result.success(null) }
                "clear" -> { PatroBlock.clear(applicationContext); result.success(null) }
                else -> result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jhamgat/window").setMethodCallHandler { call, result ->
            when (call.method) {
                "setBackgroundColor" -> {
                    val argb = (call.arguments as Number).toLong().toInt()
                    window.setBackgroundDrawable(ColorDrawable(argb))
                    result.success(null)
                }
                // Only while an incoming or ongoing call is on screen: show above the lock screen and wake it.
                // Never for the rest of the app, so chats and money are never visible on a locked phone.
                "showOverLockScreen" -> {
                    setOverLockScreen(call.arguments == true)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Voice search (the phone's own speech recogniser, no microphone permission needed by the app) and the
        // "Turn on location" system dialog when the phone's location is switched off.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jhamgat/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "speech" -> startSpeech(call.argument<String>("prompt"), call.argument<String>("language"), result)
                "enableLocation" -> enableLocation(result)
                else -> result.notImplemented()
            }
        }
        // Incoming call while the app is open: the phone's own ringtone, looping, following the ringer switch
        // (silent = nothing, vibrate = vibration only), like a normal phone call.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jhamgat/ringtone").setMethodCallHandler { call, result ->
            when (call.method) {
                "play" -> { playRingtone(); result.success(null) }
                "stop" -> { stopRingtone(); result.success(null) }
                else -> result.notImplemented()
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun startSpeech(prompt: String?, language: String?, result: MethodChannel.Result) {
        speechResult?.success(null)
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_PROMPT, prompt ?: "Speak now")
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            if (!language.isNullOrBlank()) putExtra(RecognizerIntent.EXTRA_LANGUAGE, language)
        }
        try {
            speechResult = result
            startActivityForResult(intent, REQ_SPEECH)
        } catch (e: ActivityNotFoundException) {
            speechResult = null
            result.error("NO_SPEECH", "This phone has no speech recogniser.", null)
        }
    }

    @Suppress("DEPRECATION")
    private fun enableLocation(result: MethodChannel.Result) {
        val request = LocationRequest.Builder(Priority.PRIORITY_HIGH_ACCURACY, 10_000).build()
        val settings = LocationSettingsRequest.Builder().addLocationRequest(request).setAlwaysShow(true).build()
        LocationServices.getSettingsClient(this).checkLocationSettings(settings)
            .addOnSuccessListener { result.success(true) }
            .addOnFailureListener { e ->
                if (e is ResolvableApiException) {
                    try {
                        locationResult?.success(false)
                        locationResult = result
                        e.startResolutionForResult(this, REQ_LOCATION)
                    } catch (x: Exception) {
                        locationResult = null
                        result.success(false)
                    }
                } else {
                    result.success(false)
                }
            }
    }

    @Deprecated("Deprecated in Java")
    @Suppress("DEPRECATION")
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val shared = readShare(intent)
        if (shared == null) return
        val ch = shareChannel
        if (ch == null) pendingShare = shared else ch.invokeMethod("shared", shared)
    }

    /** Text, links, photos and videos from another app's share sheet. Files are copied into our cache. */
    private fun readShare(intent: Intent?): Map<String, Any?>? {
        if (intent == null) return null
        val action = intent.action
        // An app-icon shortcut: only our own fixed screens, never a route from outside.
        if (action == "np.jhamgat.app.OPEN") {
            val route = intent.getStringExtra("jhamgat_route")
            return if (route in setOf("/assistant", "/expenses/new", "/money/add")) mapOf("route" to route) else null
        }
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return null
        val uris = mutableListOf<Uri>()
        if (action == Intent.ACTION_SEND) {
            @Suppress("DEPRECATION")
            (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))?.let { uris.add(it) }
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.addAll(it) }
        }
        val files = mutableListOf<Map<String, String>>()
        val dir = java.io.File(cacheDir, "shared").apply { mkdirs() }
        for (uri in uris.take(10)) {
            try {
                val mime = contentResolver.getType(uri) ?: intent.type ?: "application/octet-stream"
                if (!mime.startsWith("image/") && !mime.startsWith("video/")) continue
                val ext = android.webkit.MimeTypeMap.getSingleton().getExtensionFromMimeType(mime) ?: if (mime.startsWith("video/")) "mp4" else "jpg"
                val out = java.io.File(dir, "share-${System.currentTimeMillis()}-${files.size}.$ext")
                contentResolver.openInputStream(uri)?.use { input -> out.outputStream().use { input.copyTo(it) } } ?: continue
                files.add(mapOf("path" to out.absolutePath, "mime" to mime))
            } catch (e: Exception) {
                // Unreadable item (revoked permission, cloud file): skip it, send the rest.
            }
        }
        val text = intent.getStringExtra(Intent.EXTRA_TEXT)
        val subject = intent.getStringExtra(Intent.EXTRA_SUBJECT)
        if (text.isNullOrBlank() && files.isEmpty()) return null
        return mapOf("text" to text, "subject" to subject, "files" to files)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        when (requestCode) {
            REQ_SPEECH -> {
                val text = data?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull()
                speechResult?.success(if (resultCode == Activity.RESULT_OK) text else null)
                speechResult = null
            }
            REQ_LOCATION -> {
                locationResult?.success(resultCode == Activity.RESULT_OK)
                locationResult = null
            }
            else -> super.onActivityResult(requestCode, resultCode, data)
        }
    }

    @Suppress("DEPRECATION")
    private fun setOverLockScreen(on: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        } else {
            val flags = android.view.WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                android.view.WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) window.addFlags(flags) else window.clearFlags(flags)
        }
    }

    override fun onStop() {
        // Leaving the app (or the phone locking) always drops the call-only permission.
        if (isFinishing) setOverLockScreen(false)
        super.onStop()
    }

    private fun playRingtone() {
        stopRingtone()
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val mode = audio.ringerMode
        if (mode != AudioManager.RINGER_MODE_SILENT) startVibration()
        if (mode != AudioManager.RINGER_MODE_NORMAL) return
        val uri = RingtoneManager.getActualDefaultRingtoneUri(this, RingtoneManager.TYPE_RINGTONE)
            ?: Uri.parse("android.resource://$packageName/raw/jhamgat_ring")
        val r = RingtoneManager.getRingtone(this, uri)
            ?: RingtoneManager.getRingtone(this, Uri.parse("android.resource://$packageName/raw/jhamgat_ring"))
            ?: return
        r.audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) r.isLooping = true
        r.play()
        ringtone = r
    }

    @Suppress("DEPRECATION")
    private fun startVibration() {
        val v = getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator ?: return
        if (!v.hasVibrator()) return
        val pattern = longArrayOf(0, 800, 1200)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) v.vibrate(VibrationEffect.createWaveform(pattern, 0)) else v.vibrate(pattern, 0)
        vibrating = true
    }

    private fun stopRingtone() {
        ringtone?.stop()
        ringtone = null
        if (vibrating) {
            (getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator)?.cancel()
            vibrating = false
        }
    }

    override fun onDestroy() {
        stopRingtone()
        super.onDestroy()
    }
}
