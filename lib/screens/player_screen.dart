import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../controllers/app_controller.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import '../utils/fullscreen_helper.dart';
import '../utils/platform_view_passthrough.dart';
import '../utils/screen_wake_lock.dart';
import '../widgets/channel_card.dart';
import '../widgets/glass.dart';
import '../widgets/epg_sheet.dart';

class PlayerScreen extends StatefulWidget {
  final AppController controller;
  final Channel initialChannel;
  final List<Channel> playlist;

  const PlayerScreen({
    super.key,
    required this.controller,
    required this.initialChannel,
    required this.playlist,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  VideoPlayerController? _video;
  WebViewController? _ytController;
  StreamSource? _activeYouTubeSource;
  late Channel _channel;
  late List<StreamSource> _playableSources;
  late List<StreamSource> _youtubeSources;
  int _sourceIndex = 0;
  int _initToken = 0;

  bool _isLoading = true;
  bool _hasError = false;
  bool _isYouTubeMode = false;
  String _statusBanner = '';
  String _errorMessage = '';

  bool _showControls = true;
  bool _isLandscape = false;
  bool _isLocked = false;
  bool _isMuted = false;
  double _volume = 1.0;
  double _brightnessDim = 0.0; // 0 = bright, 0.72 = dim overlay
  String? _gestureHudText;
  IconData? _gestureHudIcon;

  late AspectMode _aspectMode;
  final Set<String> _triedSourceIds = {};
  Timer? _hideTimer;
  Timer? _hudTimer;
  Timer? _sleepTimer;
  Timer? _ytTimeoutTimer;
  int? _sleepMinutesLeft;
  StreamSubscription<void>? _fullscreenSub;
  bool _appResumed = true;
  bool _wakeAllowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    enablePlatformViewTapPassthrough();
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _aspectMode = widget.controller.defaultAspect;
    _syncWakelock();
    if (kIsWeb) {
      _fullscreenSub = AppFullscreen.listenFullscreenChange((isFull) {
        if (mounted && _isLandscape != isFull) {
          setState(() {
            _isLandscape = isFull;
          });
          _syncWakelock();
        }
      });
    }
    _loadChannel(widget.initialChannel);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    final changed = _appResumed != resumed;
    _appResumed = resumed;
    if (resumed) {
      ScreenWakeLock.reapply();
      if (!_hasError && _wakeAllowed) {
        _video?.play();
      }
    } else if (!_hasError && _wakeAllowed) {
      _video?.pause();
    }
    if (changed) {
      _syncWakelock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fullscreenSub?.cancel();
    _hideTimer?.cancel();
    _hudTimer?.cancel();
    _sleepTimer?.cancel();
    _ytTimeoutTimer?.cancel();
    _disposeVideo();
    ScreenWakeLock.release(this);
    if (kIsWeb) {
      AppFullscreen.toggle(false);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
    super.dispose();
  }

  bool get _shouldKeepScreenOn => _appResumed && _wakeAllowed && !_hasError;

  void _syncWakelock() {
    ScreenWakeLock.update(this, _shouldKeepScreenOn);
  }

  bool get _isBangla => widget.controller.isBangla;

  Future<void> _togglePlayPause() async {
    if (_isYouTubeMode) {
      _ytController
          ?.runJavaScript('window.wtvTogglePlay && window.wtvTogglePlay();');
      return;
    }
    final v = _video;
    if (v == null || !v.value.isInitialized || _hasError) return;
    if (v.value.isPlaying) {
      await v.pause();
    } else {
      try {
        await v.play();
      } catch (_) {
        return;
      }
    }
    if (mounted) setState(() {});
  }

  Future<void> _disposeVideo() async {
    final old = _video;
    _video = null;
    if (old != null) {
      old.removeListener(_onVideoUpdate);
      await old.dispose();
    }
  }

  void _loadChannel(Channel channel) {
    _ytTimeoutTimer?.cancel();
    _triedSourceIds.clear();
    _wakeAllowed = true;
    widget.controller.markWatched(channel.id);
    setState(() {
      _channel = channel;
      _playableSources = channel.playableSources;
      _youtubeSources = channel.sources.where((s) => s.isYouTube).toList();
      _sourceIndex = 0;
      _statusBanner = '';
      _isYouTubeMode = false;
      _activeYouTubeSource = null;
      _ytController = null;
    });

    if (_playableSources.isNotEmpty) {
      _initStream(0, autoFailover: widget.controller.autoFailover);
    } else if (_youtubeSources.isNotEmpty) {
      _startYouTubeSource(_youtubeSources.first);
    } else {
      _disposeVideo();
      setState(() {
        _isLoading = false;
        _hasError = true;
        _errorMessage = _isBangla
            ? 'এই চ্যানেলের জন্য কোনো সরাসরি লিঙ্ক পাওয়া যায়নি।'
            : 'No playable stream available for this channel.';
      });
      _syncWakelock();
    }
  }

  Future<void> _startYouTubeSource(StreamSource source) async {
    await _disposeVideo();
    final vid = source.resolvedYouTubeId;
    final cid = source.channelId;
    if ((vid == null || vid.isEmpty) && (cid == null || cid.isEmpty)) {
      setState(() {
        _isYouTubeMode = false;
        _isLoading = false;
        _hasError = true;
        _errorMessage = _isBangla
            ? 'সঠিক YouTube লাইভ লিঙ্ক পাওয়া যায়নি।'
            : 'Invalid YouTube live stream ID.';
      });
      _syncWakelock();
      return;
    }

    final videoInitJs = (vid != null && vid.isNotEmpty)
        ? "videoId: '$vid',"
        : "playerVars: { autoplay: 1, controls: 0, fs: 0, rel: 0, disablekb: 1, modestbranding: 1, playsinline: 1, iv_load_policy: 3, listType: 'live_stream', list: '$cid' },";

    final varsJs = (vid != null && vid.isNotEmpty)
        ? 'playerVars: { autoplay: 1, controls: 0, fs: 0, rel: 0, disablekb: 1, modestbranding: 1, playsinline: 1, iv_load_policy: 3 },'
        : '';

    final ytCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel(
        'WatchTVBridge',
        onMessageReceived: (msg) {
          if (!mounted || !_isYouTubeMode) return;
          if (msg.message == 'ready') {
            _ytTimeoutTimer?.cancel();
            setState(() {
              _isLoading = false;
              _statusBanner = '';
            });
            _syncYouTubeAudio();
          } else if (msg.message == 'error') {
            _ytTimeoutTimer?.cancel();
            _tryNextAvailableSource(
              source.id,
              fallbackError: _isBangla
                  ? 'এই চ্যানেলটি বাইরের প্লেয়ারে এমবেড ব্লক করে রেখেছে।'
                  : 'This broadcaster blocks playback inside external players.',
            );
          }
        },
      )
      ..loadHtmlString(
        '''
        <!DOCTYPE html>
        <html>
          <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
            <style>
              html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
              #player { position: fixed; inset: 0; width: 100%; height: 100%; pointer-events: none; transform: scale(1.01); }
            </style>
          </head>
          <body>
            <div id="player"></div>
            <script src="https://www.youtube.com/iframe_api"></script>
            <script>
              var wtvPlayer = null;
              function onYouTubeIframeAPIReady() {
                wtvPlayer = new YT.Player('player', {
                  $videoInitJs
                  $varsJs
                  events: {
                    onReady: function(e) {
                      e.target.playVideo();
                      WatchTVBridge.postMessage('ready');
                    },
                    onError: function() {
                      WatchTVBridge.postMessage('error');
                    }
                  }
                });
              }
              window.wtvSetVolume = function(v, muted) {
                if (!wtvPlayer || !wtvPlayer.setVolume) return;
                wtvPlayer.setVolume(Math.round(v * 100));
                if (muted || v === 0) { wtvPlayer.mute(); } else { wtvPlayer.unMute(); }
              };
              window.wtvTogglePlay = function() {
                if (!wtvPlayer || !wtvPlayer.getPlayerState) return;
                var state = wtvPlayer.getPlayerState();
                if (state === 1) { wtvPlayer.pauseVideo(); } else { wtvPlayer.playVideo(); }
              };
            </script>
          </body>
        </html>
        ''',
        baseUrl: 'https://www.youtube.com',
      );

    if (!mounted) return;
    _ytTimeoutTimer?.cancel();
    _triedSourceIds.add(source.id);
    setState(() {
      _isYouTubeMode = true;
      _activeYouTubeSource = source;
      _ytController = ytCtrl;
      _isLoading = true;
      _hasError = false;
    });
    _syncWakelock();
    _ytTimeoutTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted || !_isYouTubeMode || !_isLoading) return;
      _tryNextAvailableSource(
        source.id,
        fallbackError: _isBangla
            ? 'YouTube লাইভ স্ট্রিম সময়মতো চালু হয়নি।'
            : 'YouTube live stream timed out.',
      );
    });
    _scheduleHideControls();
  }

  void _tryNextAvailableSource(String failedId, {String? fallbackError}) {
    _triedSourceIds.add(failedId);
    final total = _playableSources.length + _youtubeSources.length;

    if (widget.controller.autoFailover) {
      for (var i = 0; i < _playableSources.length; i++) {
        final s = _playableSources[i];
        if (!_triedSourceIds.contains(s.id)) {
          setState(() {
            _statusBanner = _isBangla
                ? 'অটো পরের সোর্স (${_triedSourceIds.length + 1}/$total) চেষ্টা হচ্ছে...'
                : 'Auto trying next source (${_triedSourceIds.length + 1}/$total)...';
          });
          _initStream(i, autoFailover: true);
          return;
        }
      }
      for (final yt in _youtubeSources) {
        if (!_triedSourceIds.contains(yt.id)) {
          setState(() {
            _statusBanner = _isBangla
                ? 'অটো YouTube ব্যাকআপ (${_triedSourceIds.length + 1}/$total) চেষ্টা হচ্ছে...'
                : 'Auto trying YouTube backup (${_triedSourceIds.length + 1}/$total)...';
          });
          _startYouTubeSource(yt);
          return;
        }
      }
    }

    setState(() {
      _isLoading = false;
      _hasError = true;
      _statusBanner = '';
      _errorMessage = fallbackError ??
          (_isBangla
              ? 'সব সোর্স চেষ্টা করা হয়েছে, বর্তমানে চালু হয়নি।'
              : 'All available sources failed. Channel may be offline.');
    });
    _syncWakelock();
  }

  void _syncYouTubeAudio() {
    if (!_isYouTubeMode || _ytController == null) return;
    _ytController!.runJavaScript(
        'window.wtvSetVolume && window.wtvSetVolume($_volume, $_isMuted);');
  }

  void _zapChannel(int delta) {
    if (widget.playlist.length < 2) return;
    final idx = widget.playlist.indexWhere((c) => c.id == _channel.id);
    final nextIdx = idx < 0
        ? 0
        : (idx + delta + widget.playlist.length) % widget.playlist.length;
    _loadChannel(widget.playlist[nextIdx]);
    _showHud(Icons.tv_rounded, widget.playlist[nextIdx].displayName(_isBangla));
  }

  void _onVideoUpdate() {
    final v = _video;
    if (v == null || !mounted) return;
    if (v.value.hasError && !_hasError && !_isLoading) {
      _handlePlaybackFailure(v.value.errorDescription ?? 'Playback error');
    }
    _syncWakelock();
  }

  Future<void> _initStream(int index, {required bool autoFailover}) async {
    if (index < 0 || index >= _playableSources.length) return;
    _ytTimeoutTimer?.cancel();
    _triedSourceIds.add(_playableSources[index].id);
    final token = ++_initToken;
    setState(() {
      _sourceIndex = index;
      _isYouTubeMode = false;
      _activeYouTubeSource = null;
      _ytController = null;
      _isLoading = true;
      _hasError = false;
      _errorMessage = '';
    });
    _syncWakelock();

    await _disposeVideo();
    final source = _playableSources[index];
    final uri = Uri.parse(source.url!.trim());

    final headers = <String, String>{
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      'Accept': '*/*',
      'Accept-Language': 'en-US,en;q=0.9,bn;q=0.8',
      'Referer': '${uri.scheme}://${uri.host}/',
      'Origin': '${uri.scheme}://${uri.host}',
    };

    final video = VideoPlayerController.networkUrl(
      uri,
      formatHint:
          uri.path.toLowerCase().endsWith('.m3u8') ? null : VideoFormat.hls,
      httpHeaders: kIsWeb ? const {} : headers,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: false),
    );
    _video = video;
    video.addListener(_onVideoUpdate);

    try {
      await video.initialize().timeout(const Duration(seconds: 14));
      if (!mounted || token != _initToken || _video != video) {
        await video.dispose();
        return;
      }
      await video.setVolume(_isMuted ? 0 : _volume);
      await video.play();
      setState(() {
        _isLoading = false;
        _hasError = false;
        _statusBanner = '';
      });
      _syncWakelock();
      _scheduleHideControls();
    } catch (_) {
      if (!mounted || token != _initToken || _video != video) return;
      if (autoFailover) {
        _tryNextAvailableSource(source.id);
      } else {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _statusBanner = '';
          _errorMessage = _isBangla
              ? 'স্ট্রিম চালু করা যায়নি। অন্য সোর্স চেষ্টা করুন।'
              : 'Could not connect to stream. Try another source.';
        });
        _syncWakelock();
      }
    }
  }

  void _handlePlaybackFailure(String reason) {
    final currentId = _isYouTubeMode
        ? _activeYouTubeSource?.id
        : (_playableSources.isNotEmpty
            ? _playableSources[_sourceIndex].id
            : null);
    if (currentId != null && widget.controller.autoFailover) {
      _tryNextAvailableSource(currentId, fallbackError: reason);
    } else {
      setState(() {
        _isLoading = false;
        _hasError = true;
        _errorMessage = reason;
      });
      _syncWakelock();
    }
  }

  void _scheduleHideControls() {
    _hideTimer?.cancel();
    if (_isLocked) return;
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !_hasError && !_isLoading) {
        setState(() => _showControls = false);
      }
    });
  }

  void _onUserPointerInteraction() {
    if (_isLocked) return;
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    _scheduleHideControls();
  }

  void _showHud(IconData icon, String text) {
    _hudTimer?.cancel();
    setState(() {
      _gestureHudIcon = icon;
      _gestureHudText = text;
    });
    _hudTimer = Timer(const Duration(milliseconds: 1100), () {
      if (mounted) {
        setState(() {
          _gestureHudIcon = null;
          _gestureHudText = null;
        });
      }
    });
  }

  void _onVerticalDrag(DragUpdateDetails details, double width, double height) {
    if (_isLocked) return;
    final delta = -(details.delta.dy / (height * 0.85));
    final isLeft = details.localPosition.dx < width / 2;

    if (isLeft) {
      final nextDim = (_brightnessDim - delta).clamp(0.0, 0.72);
      setState(() => _brightnessDim = nextDim);
      final pct = (((0.72 - nextDim) / 0.72) * 100).round();
      _showHud(Icons.brightness_6_rounded, '$pct%');
    } else {
      final nextVol = (_volume + delta).clamp(0.0, 1.0);
      setState(() {
        _volume = nextVol;
        _isMuted = nextVol == 0;
      });
      _video?.setVolume(nextVol);
      _syncYouTubeAudio();
      _showHud(
        nextVol == 0 ? Icons.volume_off_rounded : Icons.volume_up_rounded,
        '${(nextVol * 100).round()}%',
      );
    }
  }

  void _cycleAspect() {
    final values = AspectMode.values;
    final next = values[(_aspectMode.index + 1) % values.length];
    setState(() => _aspectMode = next);
    _showHud(Icons.aspect_ratio_rounded, next.label(_isBangla));
    _scheduleHideControls();
  }

  Future<void> _toggleFullscreen() async {
    final next = !_isLandscape;
    setState(() => _isLandscape = next);
    _syncWakelock();

    if (kIsWeb) {
      await AppFullscreen.toggle(next);
    }
    if (next) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.portraitUp,
        DeviceOrientation.portraitDown,
      ]);
    }
    _scheduleHideControls();
  }

  void _toggleMute() {
    final next = !_isMuted;
    setState(() => _isMuted = next);
    _video?.setVolume(next ? 0 : _volume);
    _syncYouTubeAudio();
    _showHud(
      next ? Icons.volume_off_rounded : Icons.volume_up_rounded,
      next ? (_isBangla ? 'মিউট' : 'Muted') : '${(_volume * 100).round()}%',
    );
    _scheduleHideControls();
  }

  void _setSleepTimer(int? minutes) {
    _sleepTimer?.cancel();
    if (minutes == null) {
      setState(() => _sleepMinutesLeft = null);
      return;
    }
    setState(() => _sleepMinutesLeft = minutes);
    _sleepTimer = Timer(Duration(minutes: minutes), () {
      if (!mounted) return;
      _video?.pause();
      _wakeAllowed = false;
      _syncWakelock();
      setState(() => _sleepMinutesLeft = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_isBangla
              ? 'স্লিপ টাইমার শেষ, ভিডিও বন্ধ হয়েছে।'
              : 'Sleep timer ended. Playback paused.'),
        ),
      );
    });
    _showHud(Icons.bedtime_rounded, '${minutes}m');
  }

  Future<void> _openYouTube(StreamSource source) async {
    final uri = source.youTubeUri;
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _showSleepSheet() {
    const options = <int?>[null, 15, 30, 45, 60];
    _showStyledSheet(
      title: _isBangla ? 'স্লিপ টাইমার' : 'Sleep Timer',
      children: options.map((m) {
        final active = _sleepMinutesLeft == m;
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(
            m == null ? Icons.timer_off_rounded : Icons.bedtime_rounded,
            color: active ? AppColors.accent : Colors.white54,
          ),
          title: Text(
            m == null
                ? (_isBangla ? 'বন্ধ' : 'Off')
                : (_isBangla ? '$m মিনিট পরে বন্ধ' : 'Stop after $m minutes'),
            style: TextStyle(
              color: active ? Colors.white : Colors.white70,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
          trailing: active
              ? const Icon(Icons.check_rounded, color: AppColors.accent)
              : null,
          onTap: () {
            Navigator.of(context).pop();
            _setSleepTimer(m);
          },
        );
      }).toList(),
    );
  }

  void _showSourceSheet() {
    _showStyledSheet(
      title: _isBangla ? 'স্ট্রিম সোর্স বেছে নিন' : 'Select Stream Source',
      children: [
        ...List.generate(_playableSources.length, (i) {
          final s = _playableSources[i];
          final active = i == _sourceIndex;
          return ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              active ? Icons.check_circle_rounded : Icons.live_tv_rounded,
              color: active ? AppColors.accent : Colors.white54,
            ),
            title: Text(
              s.name,
              style: TextStyle(
                color: active ? Colors.white : Colors.white70,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
            subtitle: s.quality != null
                ? Text(s.quality!,
                    style: const TextStyle(color: Colors.white38, fontSize: 12))
                : null,
            onTap: () {
              Navigator.of(context).pop();
              _initStream(i, autoFailover: false);
            },
          );
        }),
        ..._youtubeSources.map(
          (yt) {
            final active = _isYouTubeMode && _activeYouTubeSource?.id == yt.id;
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                active
                    ? Icons.check_circle_rounded
                    : Icons.smart_display_rounded,
                color: active ? AppColors.accent : Colors.redAccent,
              ),
              title: Text(
                yt.name,
                style: TextStyle(
                  color: active ? Colors.white : Colors.white70,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
              subtitle: const Text('Inline YouTube Live',
                  style: TextStyle(color: Colors.white38, fontSize: 12)),
              onTap: () {
                Navigator.of(context).pop();
                _startYouTubeSource(yt);
              },
            );
          },
        ),
      ],
    );
  }

  void _showQuickZapSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => SafeArea(
        child: GlassSheet(
          height: MediaQuery.of(context).size.height * 0.65,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _isBangla ? 'দ্রুত চ্যানেল পরিবর্তন' : 'Quick Channel Switcher',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: widget.playlist.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, idx) {
                    final ch = widget.playlist[idx];
                    final active = ch.id == _channel.id;
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      tileColor: active
                          ? AppColors.accent.withValues(alpha: 0.16)
                          : AppColors.surfaceElevated,
                      leading: ChannelLogo(
                        logoUrl: ch.logo,
                        name: ch.name,
                        accentColor: ch.parsedColor,
                        size: 38,
                      ),
                      title: Text(
                        ch.displayName(_isBangla),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight:
                              active ? FontWeight.w700 : FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                      subtitle: Text(
                        ch.currentProgram?.displayTitle(_isBangla) ??
                            '${ch.country} · ${ch.category.label(_isBangla)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white54, fontSize: 12),
                      ),
                      trailing: active
                          ? const Text(
                              'ON',
                              style: TextStyle(
                                color: AppColors.accent,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                              ),
                            )
                          : const Icon(Icons.play_arrow_rounded,
                              color: Colors.white54),
                      onTap: () {
                        Navigator.of(context).pop();
                        _loadChannel(ch);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStreamInfoSheet() {
    final v = _video;
    final src =
        _playableSources.isNotEmpty ? _playableSources[_sourceIndex] : null;
    final size = v?.value.size;
    _showStyledSheet(
      title: _isBangla ? 'স্ট্রিম তথ্য' : 'Stream Details',
      children: [
        _InfoRow(label: 'Channel', value: _channel.name),
        _InfoRow(label: 'Source', value: src?.name ?? 'None'),
        _InfoRow(
          label: 'Resolution',
          value: (size != null && size.width > 0)
              ? '${size.width.round()} × ${size.height.round()}'
              : 'Auto',
        ),
        _InfoRow(label: 'Aspect Mode', value: _aspectMode.label(_isBangla)),
        _InfoRow(
            label: 'Timezone',
            value: _channel.country == 'IN' ? 'IST (UTC+5:30)' : 'BST (UTC+6)'),
        _InfoRow(label: 'URL', value: src?.url ?? 'N/A', mono: true),
      ],
    );
  }

  void _showStyledSheet(
      {required String title, required List<Widget> children}) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (_) => SafeArea(
        child: GlassSheet(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildVideoContent() {
    if (_isYouTubeMode && _ytController != null && !_hasError) {
      return IgnorePointer(child: WebViewWidget(controller: _ytController!));
    }
    final v = _video;
    if (v == null || !v.value.isInitialized || _hasError) {
      return const SizedBox.shrink();
    }

    switch (_aspectMode) {
      case AspectMode.fill:
        return SizedBox.expand(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: v.value.size.width,
              height: v.value.size.height,
              child: VideoPlayer(v),
            ),
          ),
        );
      case AspectMode.ratio16x9:
        return Center(
            child: AspectRatio(aspectRatio: 16 / 9, child: VideoPlayer(v)));
      case AspectMode.ratio4x3:
        return Center(
            child: AspectRatio(aspectRatio: 4 / 3, child: VideoPlayer(v)));
      case AspectMode.fit:
        return Center(
          child: AspectRatio(
            aspectRatio: v.value.aspectRatio > 0 ? v.value.aspectRatio : 16 / 9,
            child: VideoPlayer(v),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final show = _channel.currentProgram;
    final progress = show != null
        ? EpgProgressHelper.progress(
            startTime: show.startTime,
            endTime: show.endTime,
            country: _channel.country,
          )
        : 0.0;

    return PopScope(
      canPop: !_isLandscape && !_isLocked,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _isLocked) {
          _showHud(Icons.lock_rounded,
              _isBangla ? 'আগে আনলক করুন' : 'Unlock controls first');
        } else if (!didPop && _isLandscape) {
          _toggleFullscreen();
        }
      },
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final isFav = widget.controller.isFavorite(_channel.id);
          final width = MediaQuery.sizeOf(context).width;
          final isDesktop = width >= AppBreakpoints.desktop;
          final description = _channel.displayDescription(_isBangla);

          return Scaffold(
            backgroundColor: AppColors.canvas,
            body: Column(
              children: [
                _buildPlayerStage(context),
                if (!_isLandscape)
                  Expanded(
                    child: isDesktop
                        ? Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1120),
                              child: ListView(
                                padding:
                                    const EdgeInsets.fromLTRB(24, 20, 24, 32),
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 3,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            _buildChannelHeader(isFav),
                                            if (description.isNotEmpty) ...[
                                              const SizedBox(height: 16),
                                              Text(
                                                description,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withValues(alpha: 0.68),
                                                  fontSize: 14,
                                                  height: 1.6,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 28),
                                      Expanded(
                                        flex: 2,
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            if (show != null) ...[
                                              _buildNowPlayingCard(
                                                  show, progress),
                                              const SizedBox(height: 16),
                                            ],
                                            _buildActionButtons(),
                                            if (_youtubeSources.isNotEmpty) ...[
                                              const SizedBox(height: 14),
                                              _buildYouTubeButton(),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          )
                        : ListView(
                            padding: const EdgeInsets.all(18),
                            children: [
                              _buildChannelHeader(isFav),
                              if (show != null) ...[
                                const SizedBox(height: 18),
                                _buildNowPlayingCard(show, progress),
                              ],
                              const SizedBox(height: 16),
                              _buildActionButtons(),
                              if (_youtubeSources.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                _buildYouTubeButton(),
                              ],
                              if (description.isNotEmpty) ...[
                                const SizedBox(height: 18),
                                Text(
                                  description,
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.68),
                                    fontSize: 13.5,
                                    height: 1.55,
                                  ),
                                ),
                              ],
                            ],
                          ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildChannelHeader(bool isFav) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        ChannelLogo(
          logoUrl: _channel.logo,
          name: _channel.name,
          accentColor: _channel.parsedColor,
          size: 50,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _channel.displayName(_isBangla),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${_channel.country} · ${_channel.category.label(_isBangla)} · ${_playableSources.length} HLS',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.58),
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: () => widget.controller.toggleFavorite(_channel.id),
          icon: Icon(
            isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: isFav ? AppColors.accent : Colors.white70,
          ),
        ),
      ],
    );
  }

  Widget _buildNowPlayingCard(EpgProgram show, double progress) {
    return GlassSurface(
      padding: const EdgeInsets.all(14),
      radius: 18,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                _isBangla ? 'এখন চলছে' : 'Now Playing',
                style: const TextStyle(
                  color: AppColors.accent,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              Text(
                '${show.startTime}–${show.endTime}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.5),
                  fontSize: 11.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            show.displayTitle(_isBangla),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 3,
              backgroundColor: Colors.white12,
              color: AppColors.accent,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons() {
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _ActionChipButton(
          icon: Icons.tune_rounded,
          label: _isBangla ? 'সোর্স' : 'Sources',
          onTap: _showSourceSheet,
        ),
        _ActionChipButton(
          icon: Icons.schedule_rounded,
          label: _isBangla ? 'সূচি' : 'TV Guide',
          onTap: () => showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            barrierColor: Colors.black.withValues(alpha: 0.62),
            constraints: const BoxConstraints(maxWidth: 680),
            builder: (_) => EpgSheet(channel: _channel, isBangla: _isBangla),
          ),
        ),
        _ActionChipButton(
          icon: Icons.list_rounded,
          label: _isBangla ? 'চ্যানেল' : 'Switch',
          onTap: _showQuickZapSheet,
        ),
        _ActionChipButton(
          icon: Icons.bedtime_rounded,
          label: _sleepMinutesLeft != null
              ? '${_sleepMinutesLeft}m'
              : (_isBangla ? 'টাইমার' : 'Sleep'),
          onTap: _showSleepSheet,
        ),
        _ActionChipButton(
          icon: Icons.info_outline_rounded,
          label: _isBangla ? 'তথ্য' : 'Info',
          onTap: _showStreamInfoSheet,
        ),
      ],
    );
  }

  Widget _buildYouTubeButton() {
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.14),
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(44),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
      ),
      onPressed: () => _openYouTube(_youtubeSources.first),
      icon: const Icon(Icons.open_in_new_rounded, size: 18),
      label: Text(
        _isBangla ? 'YouTube-এ লাইভ দেখুন' : 'Open Official YouTube Live',
      ),
    );
  }

  Widget _buildPlayerStage(BuildContext context) {
    final topPadding = _isLandscape ? 0.0 : MediaQuery.of(context).padding.top;
    final size = MediaQuery.of(context).size;
    final isDesktopStage =
        !_isLandscape && size.width >= AppBreakpoints.desktop;
    double stageWidth;
    double stageHeight;
    if (_isLandscape) {
      stageWidth = size.width;
      stageHeight = size.height;
    } else if (isDesktopStage) {
      final maxWidth = (size.width - 48).clamp(320.0, 1120.0).toDouble();
      final maxHeight = size.height * 0.62;
      final desiredHeight = maxWidth * 9 / 16;
      stageHeight = desiredHeight > maxHeight ? maxHeight : desiredHeight;
      stageWidth = stageHeight * 16 / 9;
    } else {
      stageWidth = size.width;
      stageHeight = size.width * 9 / 16;
    }

    if (isDesktopStage) {
      return Container(
        color: AppColors.canvas,
        padding: EdgeInsets.only(top: topPadding + 12),
        child: Center(
          child: Container(
            width: stageWidth,
            height: stageHeight,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.5),
                  blurRadius: 36,
                  offset: const Offset(0, 18),
                ),
              ],
            ),
            clipBehavior: Clip.antiAlias,
            child: _buildStageSurface(stageWidth, stageHeight),
          ),
        ),
      );
    }

    return Container(
      color: Colors.black,
      padding: EdgeInsets.only(top: topPadding),
      child: _buildStageSurface(stageWidth, stageHeight),
    );
  }

  Widget _buildStageSurface(double stageWidth, double stageHeight) {
    return Listener(
      onPointerHover: (_) => _onUserPointerInteraction(),
      onPointerMove: (_) => _onUserPointerInteraction(),
      onPointerDown: (_) => _onUserPointerInteraction(),
      child: GestureDetector(
        onTap: () {
          if (_isLocked) {
            setState(() => _showControls = true);
            _scheduleHideControls();
            return;
          }
          _hideTimer?.cancel();
          if (!_showControls) {
            setState(() => _showControls = true);
          }
          _scheduleHideControls();
          _togglePlayPause();
        },
        onDoubleTap: _isLocked ? null : _cycleAspect,
        onVerticalDragUpdate: (details) =>
            _onVerticalDrag(details, stageWidth, stageHeight),
        child: SizedBox(
          width: double.infinity,
          height: stageHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(child: _buildVideoContent()),
              if (_brightnessDim > 0)
                IgnorePointer(
                  child: Container(
                      color: Colors.black.withValues(alpha: _brightnessDim)),
                ),
              if (_isLoading)
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const CircularProgressIndicator(color: AppColors.accent),
                      if (_statusBanner.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            _statusBanner,
                            style: const TextStyle(
                                color: Colors.white70, fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
                ),
              if (_hasError)
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            color: AppColors.accent, size: 36),
                        const SizedBox(height: 8),
                        Text(
                          _errorMessage,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          children: [
                            if (_playableSources.isNotEmpty)
                              FilledButton(
                                style: FilledButton.styleFrom(
                                    backgroundColor: AppColors.accent),
                                onPressed: () => _initStream(
                                  (_sourceIndex + 1) % _playableSources.length,
                                  autoFailover: false,
                                ),
                                child: Text(
                                    _isBangla ? 'আবার চেষ্টা' : 'Next Source'),
                              ),
                            if (_youtubeSources.isNotEmpty)
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white),
                                onPressed: () =>
                                    _openYouTube(_youtubeSources.first),
                                child: const Text('YouTube Live'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              if (_gestureHudText != null)
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_gestureHudIcon != null) ...[
                          Icon(_gestureHudIcon, color: Colors.white, size: 20),
                          const SizedBox(width: 8),
                        ],
                        Text(
                          _gestureHudText!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              AnimatedOpacity(
                opacity: _showControls || _hasError ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: !_showControls && !_hasError,
                  child: _isLocked
                      ? Align(
                          alignment: Alignment.centerLeft,
                          child: Padding(
                            padding: const EdgeInsets.only(left: 14),
                            child: IconButton.filled(
                              style: IconButton.styleFrom(
                                backgroundColor:
                                    Colors.black.withValues(alpha: 0.65),
                              ),
                              onPressed: () {
                                setState(() => _isLocked = false);
                                _scheduleHideControls();
                              },
                              icon: const Icon(Icons.lock_open_rounded,
                                  color: Colors.white),
                            ),
                          ),
                        )
                      : DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.7),
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.75),
                              ],
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  IconButton(
                                    onPressed: () {
                                      if (_isLandscape) {
                                        _toggleFullscreen();
                                      } else {
                                        Navigator.of(context).pop();
                                      }
                                    },
                                    icon: const Icon(Icons.arrow_back_rounded,
                                        color: Colors.white),
                                  ),
                                  Expanded(
                                    child: Text(
                                      _channel.displayName(_isBangla),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14.5,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Lock Controls',
                                    onPressed: () =>
                                        setState(() => _isLocked = true),
                                    icon: const Icon(Icons.lock_outline_rounded,
                                        color: Colors.white, size: 20),
                                  ),
                                  IconButton(
                                    tooltip: 'Switch Channel',
                                    onPressed: _showQuickZapSheet,
                                    icon: const Icon(
                                        Icons.playlist_play_rounded,
                                        color: Colors.white),
                                  ),
                                  IconButton(
                                    tooltip: 'Aspect Ratio',
                                    onPressed: _cycleAspect,
                                    icon: const Icon(Icons.aspect_ratio_rounded,
                                        color: Colors.white, size: 20),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Previous Channel',
                                    onPressed: () => _zapChannel(-1),
                                    icon: const Icon(
                                        Icons.skip_previous_rounded,
                                        color: Colors.white),
                                  ),
                                  IconButton(
                                    tooltip: 'Next Channel',
                                    onPressed: () => _zapChannel(1),
                                    icon: const Icon(Icons.skip_next_rounded,
                                        color: Colors.white),
                                  ),
                                  const Text(
                                    'LIVE',
                                    style: TextStyle(
                                      color: AppColors.accent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _playableSources.isNotEmpty
                                          ? _playableSources[_sourceIndex].name
                                          : '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          color: Colors.white70,
                                          fontSize: 11.5),
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: _toggleMute,
                                    icon: Icon(
                                      _isMuted
                                          ? Icons.volume_off_rounded
                                          : Icons.volume_up_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                  IconButton(
                                    onPressed: _toggleFullscreen,
                                    icon: Icon(
                                      _isLandscape
                                          ? Icons.fullscreen_exit_rounded
                                          : Icons.fullscreen_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionChipButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      radius: 14,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: Colors.white70),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  final bool mono;

  const _InfoRow({required this.label, required this.value, this.mono = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 96,
            child: Text(label,
                style: const TextStyle(color: Colors.white54, fontSize: 12.5)),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontFamily: mono ? 'monospace' : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
