import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../core/api.dart';
import '../../core/theme.dart';

/// A video in a post (official Jhamgat posts). Nothing downloads until it's tapped: the poster photo shows first,
/// then the video streams from the API (signed in, in parts). Tap to pause, sound on/off, full screen.
class PostVideo extends StatefulWidget {
  const PostVideo({super.key, required this.api, required this.videoFileId, this.posterFileId, this.maxHeight = 420});
  final Api api;
  final int videoFileId;
  final int? posterFileId;
  final double maxHeight;

  @override
  State<PostVideo> createState() => _PostVideoState();
}

class _PostVideoState extends State<PostVideo> {
  VideoPlayerController? video;
  bool loading = false;
  bool failed = false;
  bool muted = false;

  @override
  void dispose() {
    video?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (video != null) {
      final v = video!;
      v.value.isPlaying ? v.pause() : v.play();
      setState(() {});
      return;
    }
    setState(() {
      loading = true;
      failed = false;
    });
    final v = VideoPlayerController.networkUrl(Uri.parse(widget.api.fileUrl(widget.videoFileId)), httpHeaders: widget.api.authHeaders);
    try {
      await v.initialize();
      v.addListener(() {
        if (mounted) setState(() {});
      });
      await v.play();
      if (!mounted) {
        v.dispose();
        return;
      }
      setState(() {
        video = v;
        loading = false;
      });
    } catch (_) {
      v.dispose();
      if (mounted) {
        setState(() {
          loading = false;
          failed = true;
        });
      }
    }
  }

  void _mute() {
    muted = !muted;
    video?.setVolume(muted ? 0 : 1);
    setState(() {});
  }

  Future<void> _fullScreen() async {
    final v = video;
    if (v == null) return;
    await Navigator.push(context, MaterialPageRoute(fullscreenDialog: true, builder: (_) => _FullScreenVideo(video: v)));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final v = video;
    final ready = v != null && v.value.isInitialized;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: Colors.black,
        constraints: BoxConstraints(maxHeight: widget.maxHeight, minHeight: 180),
        width: double.infinity,
        child: Stack(alignment: Alignment.center, children: [
          if (ready)
            GestureDetector(onTap: _start, child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)))
          else
            GestureDetector(
              onTap: loading ? null : _start,
              child: widget.posterFileId != null
                  // The whole poster, never cropped (a tall video's poster keeps its shape, with black at the sides).
                  ? Image.network(widget.api.fileUrl(widget.posterFileId!), headers: widget.api.authHeaders, width: double.infinity, fit: BoxFit.contain,
                      errorBuilder: (c, e, s) => const SizedBox(height: 220))
                  : const SizedBox(height: 220, width: double.infinity),
            ),
          if (!ready || !v.value.isPlaying)
            IgnorePointer(
              ignoring: ready,
              child: GestureDetector(
                onTap: _start,
                child: Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), shape: BoxShape.circle),
                  child: loading
                      ? const Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
                      : Icon(failed ? Icons.refresh_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 42),
                ),
              ),
            ),
          if (failed)
            Positioned(
              bottom: 12,
              child: Text("Couldn't play the video. Tap to try again.", style: T.cap.copyWith(color: Colors.white)),
            ),
          if (ready) ...[
            Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(v, allowScrubbing: true, colors: const VideoProgressColors(playedColor: C.accentBright))),
            Positioned(
              right: 4,
              bottom: 6,
              child: Row(children: [
                IconButton(
                  tooltip: muted ? 'Sound on' : 'Sound off',
                  onPressed: _mute,
                  icon: Icon(muted ? Icons.volume_off_rounded : Icons.volume_up_rounded, color: Colors.white),
                ),
                IconButton(tooltip: 'Full screen', onPressed: _fullScreen, icon: const Icon(Icons.fullscreen_rounded, color: Colors.white)),
              ]),
            ),
          ],
        ]),
      ),
    );
  }
}

class _FullScreenVideo extends StatefulWidget {
  const _FullScreenVideo({required this.video});
  final VideoPlayerController video;

  @override
  State<_FullScreenVideo> createState() => _FullScreenVideoState();
}

class _FullScreenVideoState extends State<_FullScreenVideo> {
  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    widget.video.addListener(_tick);
  }

  void _tick() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.video.removeListener(_tick);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.video;
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(children: [
          Center(
            child: GestureDetector(
              onTap: () => v.value.isPlaying ? v.pause() : v.play(),
              child: AspectRatio(aspectRatio: v.value.aspectRatio, child: VideoPlayer(v)),
            ),
          ),
          if (!v.value.isPlaying)
            const Center(child: IgnorePointer(child: Icon(Icons.play_circle_fill_rounded, color: Colors.white70, size: 72))),
          Positioned(left: 0, right: 0, bottom: 0, child: VideoProgressIndicator(v, allowScrubbing: true, colors: const VideoProgressColors(playedColor: C.accentBright))),
          Positioned(top: 4, left: 4, child: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white))),
        ]),
      ),
    );
  }
}
