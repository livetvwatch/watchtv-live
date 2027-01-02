import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../controllers/app_controller.dart';
import '../models/channel.dart';
import '../services/update_service.dart';
import '../utils/app_helpers.dart';
import '../utils/fullscreen_helper.dart';
import '../utils/platform_view_passthrough.dart';
import '../utils/screen_wake_lock.dart';
import '../widgets/channel_card.dart';
import '../widgets/epg_sheet.dart';
import '../widgets/featured_carousel.dart';
import '../widgets/glass.dart';
import '../widgets/vertical_scroll_pass_through.dart';
import 'schedule_screen.dart';
import 'settings_screen.dart';
import 'splash_screen.dart';

class HomeScreen extends StatefulWidget {
  final AppController controller;
  final Channel? initialAutoPlayChannel;

  const HomeScreen({
    super.key,
    required this.controller,
    this.initialAutoPlayChannel,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final _searchCtrl = TextEditingController();
  final _searchFocus = FocusNode();
  final _searchDebounce = ValueNotifier<bool>(false);
  final _scrollCtrl = ScrollController();
  final _favSearchCtrl = TextEditingController();
  final _favSearchFocus = FocusNode();
  final _favScrollCtrl = ScrollController();

  CategoryId _category = CategoryId.all;
  String _countryFilter = 'ALL';
  int _tabIndex = 0;

  VideoPlayerController? _homeVideo;
  WebViewController? _homeYtController;
  Channel? _homePlayingChannel;
  List<Channel> _homePlaylist = [];
  bool _homeIsYouTubeMode = false;
  bool _homeIsLoading = false;
  bool _homeHasError = false;
  String _homeErrorMessage = '';
  bool _homeIsMuted = kIsWeb;
  double _homeVolume = 1.0;
  StreamSource? _homeActiveSource;
  StreamSource? _homeActiveYtSource;
  int _homeInitToken = 0;
  bool _homeReconnecting = false;
  bool? _homeLastIsPlaying;
  bool _homeLastHasError = false;
  final ValueNotifier<bool> _homeShowControlsNotifier =
      ValueNotifier<bool>(true);
  final ValueNotifier<bool> _showScrollTopNotifier = ValueNotifier<bool>(false);
  final ValueNotifier<bool> _showFavScrollTopNotifier =
      ValueNotifier<bool>(false);
  DateTime _lastControlInteraction = DateTime.fromMillisecondsSinceEpoch(0);
  Timer? _homeHideTimer;
  bool _appResumed = true;
  final Set<String> _triedSourceIds = {};
  final GlobalKey _homeVideoKey = GlobalKey();
  StreamSubscription<void>? _fullscreenSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _appResumed = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (kIsWeb) {
      _fullscreenSub = AppFullscreen.listenFullscreenChange((isFull) {
        if (mounted && _homeIsFullscreen != isFull) {
          setState(() {
            _homeIsFullscreen = isFull;
          });
          _syncWakelock();
        }
      });
    }
    _scrollCtrl.addListener(_onFeedScroll);
    enablePlatformViewTapPassthrough();
    _favScrollCtrl.addListener(_onFavFeedScroll);
    widget.controller.registerHomePlayback(
      onPause: _pauseHomeForPushedRoute,
      onResume: _resumeHomeForPushedRoute,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final startup =
          widget.initialAutoPlayChannel ?? _ctrl.defaultStartupChannel;
      if (startup != null && _homePlayingChannel == null) {
        _playOnHomeScreen(startup, _ctrl.allChannels);
      }
      unawaited(
        UpdateService.checkAndPromptOnStartup(
          context,
          isBangla: _ctrl.isBangla,
        ),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final resumed = state == AppLifecycleState.resumed;
    final changed = _appResumed != resumed;
    _appResumed = resumed;
    if (resumed) {
      ScreenWakeLock.reapply();
    }
    if (changed) {
      _syncWakelock();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _fullscreenSub?.cancel();
    _homeHideTimer?.cancel();
    if (kIsWeb && _homeIsFullscreen) {
      AppFullscreen.toggle(false);
    }
    _searchCtrl.dispose();
    _searchFocus.dispose();
    _favSearchCtrl.dispose();
    _favSearchFocus.dispose();
    _scrollCtrl.removeListener(_onFeedScroll);
    _scrollCtrl.dispose();
    _favScrollCtrl.removeListener(_onFavFeedScroll);
    _favScrollCtrl.dispose();
    _homeShowControlsNotifier.dispose();
    _showScrollTopNotifier.dispose();
    _showFavScrollTopNotifier.dispose();
    widget.controller.unregisterHomePlayback();
    _disposeHomeVideo();
    ScreenWakeLock.release(this);
    super.dispose();
  }

  /// Whether the Home player is actively playing.
  ///
  /// The Home controller keeps running even while the Schedule/Settings tab or
  /// the full player screen is on top, so keep the display awake for as long
  /// as that playback is active rather than only while the tab is visible.
  bool get _shouldKeepScreenOn {
    if (!_appResumed) return false;
    if (_homeIsYouTubeMode) {
      return _homeYtController != null && !_homeHasError;
    }
    final v = _homeVideo;
    return v != null &&
        v.value.isInitialized &&
        v.value.isPlaying &&
        !v.value.hasError;
  }

  void _syncWakelock() {
    ScreenWakeLock.update(this, _shouldKeepScreenOn);
  }

  bool get _homeIsActivelyPlaying {
    if (_homeIsLoading || _homeHasError) return false;
    if (_homeIsYouTubeMode) return _homeYtController != null;
    final v = _homeVideo;
    return v != null &&
        v.value.isInitialized &&
        v.value.isPlaying &&
        !v.value.hasError;
  }

  void _onFeedScroll() {
    if (!_scrollCtrl.hasClients) return;
    final show = _scrollCtrl.offset > 550;
    if (_showScrollTopNotifier.value != show) {
      _showScrollTopNotifier.value = show;
    }
  }

  void _scrollToTop() {
    if (!_scrollCtrl.hasClients) return;
    HapticFeedback.selectionClick();
    _scrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  void _onFavFeedScroll() {
    if (!_favScrollCtrl.hasClients) return;
    final show = _favScrollCtrl.offset > 550;
    if (_showFavScrollTopNotifier.value != show) {
      _showFavScrollTopNotifier.value = show;
    }
  }

  void _scrollFavToTop() {
    if (!_favScrollCtrl.hasClients) return;
    HapticFeedback.selectionClick();
    _favScrollCtrl.animateTo(
      0,
      duration: const Duration(milliseconds: 360),
      curve: Curves.easeOutCubic,
    );
  }

  void _scheduleHideHomeControls() {
    _homeHideTimer?.cancel();
    _homeHideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && _homeIsActivelyPlaying) {
        _homeShowControlsNotifier.value = false;
      }
    });
  }

  void _onHomeUserInteraction() {
    final wasHidden = !_homeShowControlsNotifier.value;
    if (wasHidden) {
      _homeShowControlsNotifier.value = true;
    }
    final now = DateTime.now();
    if (wasHidden ||
        now.difference(_lastControlInteraction).inMilliseconds > 500) {
      _lastControlInteraction = now;
      _scheduleHideHomeControls();
    }
  }

  void _onHomePointerDown() {
    if (_homeShowControlsNotifier.value) {
      _lastControlInteraction = DateTime.now();
      _scheduleHideHomeControls();
    }
  }

  void _onHomePlayerTap() {
    if (_homeIsYouTubeMode) {
      _homeHideTimer?.cancel();
      _homeShowControlsNotifier.value = true;
      _lastControlInteraction = DateTime.now();
      _scheduleHideHomeControls();
      _homeYtController?.runJavaScript(
          'window.wtvToggleHomePlay && window.wtvToggleHomePlay();');
      return;
    }
    _homeHideTimer?.cancel();
    _homeShowControlsNotifier.value = true;
    _lastControlInteraction = DateTime.now();
    _toggleHomePlayPause();
  }

  AppController get _ctrl => widget.controller;

  bool get _isBn => _ctrl.isBangla;

  Future<void> _disposeHomeVideo() async {
    final old = _homeVideo;
    _homeVideo = null;
    _homeLastIsPlaying = null;
    _homeLastHasError = false;
    _syncWakelock();
    if (old != null) {
      old.removeListener(_onHomeVideoUpdate);
      await old.dispose();
    }
  }

  void _onHomeVideoUpdate() {
    final v = _homeVideo;
    if (!mounted || v == null) return;
    final playing = v.value.isPlaying;
    final hasError = v.value.hasError;
    if (hasError) {
      if (!_homeLastHasError) {
        _homeLastHasError = true;
        _homeLastIsPlaying = playing;
        _homeHideTimer?.cancel();
        setState(() {
          _homeIsLoading = false;
          _homeHasError = true;
          _homeShowControlsNotifier.value = true;
          _homeErrorMessage = _isBn
              ? 'স্ট্রিম বন্ধ হয়ে গেছে। আবার চালু করতে প্লে চাপুন।'
              : 'Stream stopped. Tap play to reconnect.';
        });
      }
      _syncWakelock();
      return;
    }
    _homeLastHasError = false;
    if (_homeLastIsPlaying != playing) {
      _homeLastIsPlaying = playing;
      if (playing) {
        _scheduleHideHomeControls();
      } else {
        _homeHideTimer?.cancel();
        _homeShowControlsNotifier.value = true;
      }
      setState(() {});
    }
    _syncWakelock();
  }

  void _playOnHomeScreen(Channel channel, List<Channel> playlist) {
    widget.controller.markWatched(channel.id);
    _homePlaylist = playlist;
    _homeActiveSource = null;
    _homeActiveYtSource = null;
    _homeLastIsPlaying = null;
    _homeLastHasError = false;
    _homeReconnecting = false;
    _triedSourceIds.clear();
    _homeHideTimer?.cancel();
    setState(() {
      _homePlayingChannel = channel;
      _homeIsLoading = true;
      _homeHasError = false;
      _homeErrorMessage = '';
      _homeShowControlsNotifier.value = true;
      _homeIsYouTubeMode = false;
      _homeYtController = null;
    });

    final playable = channel.playableSources;
    final ytSources = channel.sources.where((s) => s.isYouTube).toList();

    if (playable.isNotEmpty) {
      _initHomeStream(playable.first);
    } else if (ytSources.isNotEmpty) {
      _initHomeYouTube(ytSources.first);
    } else {
      _disposeHomeVideo();
      setState(() {
        _homeIsLoading = false;
        _homeHasError = true;
        _homeErrorMessage =
            _isBn ? 'এই চ্যানেলের কোনো লিঙ্ক নেই' : 'No stream available';
      });
    }
  }

  Future<void> _initHomeStream(StreamSource source) async {
    _homeActiveSource = source;
    _homeActiveYtSource = null;
    final token = ++_homeInitToken;
    if (mounted) {
      setState(() {
        _homeIsLoading = true;
        _homeHasError = false;
        _homeErrorMessage = '';
        _homeLastHasError = false;
      });
    }
    await _disposeHomeVideo();
    if (!mounted || token != _homeInitToken) return;

    _triedSourceIds.add(source.id);
    await _tryInitHomeStream(source, token);

    if (_homeHasError && _ctrl.autoFailover) {
      final playable = _homePlayingChannel?.playableSources ?? [];
      for (final s in playable) {
        if (_triedSourceIds.contains(s.id)) continue;
        _triedSourceIds.add(s.id);
        if (!mounted || _homeInitToken != token) return;
        setState(() {
          _homeActiveSource = s;
          _homeErrorMessage = _isBn
              ? 'অটো পরের সোর্স চেষ্টা হচ্ছে...'
              : 'Auto trying next source...';
        });
        await _tryInitHomeStream(s, token);
        if (!_homeHasError) break;
      }
    }
  }

  Future<void> _tryInitHomeStream(StreamSource source, int token) async {
    var url = source.url?.trim();
    if (url == null || url.isEmpty) {
      if (mounted && _homeInitToken == token) {
        setState(() {
          _homeIsLoading = false;
          _homeHasError = true;
          _homeErrorMessage =
              _isBn ? 'স্ট্রিম चालू করা যায়নি' : 'Failed to connect stream';
        });
      }
      return;
    }

    if (url.contains('tv.roserhari.com')) {
      final freshUrl = await widget.controller.repo.fetchFreshRoserhariUrl(url);
      if (freshUrl != null && freshUrl.isNotEmpty) {
        url = freshUrl;
      }
    }

    final uri = Uri.parse(url);
    final isRoserhari = url.contains('tv.roserhari.com');
    final headers = <String, String>{
      'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      'Accept': '*/*',
      'Referer': isRoserhari ? 'https://tv.roserhari.com/' : '${uri.scheme}://${uri.host}/',
      'Origin': isRoserhari ? 'https://tv.roserhari.com' : '${uri.scheme}://${uri.host}',
    };
    final video = VideoPlayerController.networkUrl(uri, httpHeaders: headers);
    _homeVideo = video;
    _homeLastIsPlaying = null;
    video.addListener(_onHomeVideoUpdate);
    try {
      await video.initialize().timeout(const Duration(seconds: 12));
      if (!mounted || _homeInitToken != token || _homeVideo != video) return;
      await video.setVolume(_homeIsMuted ? 0 : _homeVolume);
      await video.play();
      if (!mounted || _homeInitToken != token || _homeVideo != video) return;
      if (mounted) {
        setState(() {
          _homeIsLoading = false;
          _homeHasError = false;
          _homeErrorMessage = '';
        });
      }
      _scheduleHideHomeControls();
      _syncWakelock();
    } catch (_) {
      if (!mounted || _homeInitToken != token || _homeVideo != video) return;
      if (mounted) {
        setState(() {
          _homeIsLoading = false;
          _homeHasError = true;
          _homeErrorMessage =
              _isBn ? 'স্ট্রিম চালু করা যায়নি' : 'Failed to connect stream';
        });
      }
    }
  }

  Future<void> _initHomeYouTube(StreamSource source) async {
    _homeActiveSource = null;
    _homeActiveYtSource = source;
    _triedSourceIds.add(source.id);
    final token = ++_homeInitToken;
    await _disposeHomeVideo();
    if (!mounted || token != _homeInitToken) return;
    final vid = source.resolvedYouTubeId;
    if (vid == null || vid.isEmpty) {
      setState(() {
        _homeIsLoading = false;
        _homeHasError = true;
        _homeErrorMessage = 'Invalid YouTube ID';
      });
      return;
    }
    final ytCtrl = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..loadHtmlString('''
        <!DOCTYPE html>
        <html>
          <head>
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
              html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #000; overflow: hidden; }
              #player { position: fixed; inset: 0; width: 100%; height: 100%; pointer-events: none; }
            </style>
          </head>
          <body>
            <div id="player"></div>
            <script src="https://www.youtube.com/iframe_api"></script>
            <script>
              var player;
              function onYouTubeIframeAPIReady() {
                player = new YT.Player('player', {
                  videoId: '$vid',
                  playerVars: { autoplay: 1, controls: 0, fs: 0, rel: 0, modestbranding: 1 },
                  events: { onReady: function(e) { e.target.playVideo(); } }
                });
              }
              window.wtvToggleHomePlay = function() {
                if (!player || !player.getPlayerState) return;
                var state = player.getPlayerState();
                if (state === 1) { player.pauseVideo(); } else { player.playVideo(); }
              };
            </script>
          </body>
        </html>
      ''', baseUrl: 'https://www.youtube.com');

    setState(() {
      _homeIsYouTubeMode = true;
      _homeYtController = ytCtrl;
      _homeIsLoading = false;
    });
    _scheduleHideHomeControls();
    _syncWakelock();
  }

  bool _homeIsFullscreen = false;

  Future<void> _toggleHomeFullscreen() async {
    final v = _homeVideo;
    final wasPlaying = v != null && v.value.isInitialized && v.value.isPlaying;
    final next = !_homeIsFullscreen;
    _homeHideTimer?.cancel();
    setState(() {
      _homeIsFullscreen = next;
      _homeShowControlsNotifier.value = true;
    });
    _syncWakelock();
    _scheduleHideHomeControls();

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

    if (wasPlaying && mounted && _homeVideo == v) {
      // Wait for the fullscreen/inline rebuild to finish; browsers pause
      // <video> elements when they are reparented in the DOM on web.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || _homeVideo != v) return;
      try {
        await v.play();
      } catch (_) {}
      if (kIsWeb) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (!mounted || _homeVideo != v) return;
        if (!v.value.isPlaying && !v.value.hasError) {
          try {
            await v.play();
          } catch (_) {}
        }
      }
      if (mounted && _homeVideo == v) setState(() {});
    }
  }

  Future<void> _toggleHomePlayPause() async {
    if (_homeIsYouTubeMode) return;
    final v = _homeVideo;
    if (_homeHasError || (v != null && v.value.hasError)) {
      await _reconnectHomeStream();
      return;
    }
    if (v == null || !v.value.isInitialized) return;
    if (v.value.isPlaying) {
      await v.pause();
      if (mounted && _homeVideo == v) {
        _homeHideTimer?.cancel();
        _homeShowControlsNotifier.value = true;
      }
      _syncWakelock();
      return;
    }
    await _resumeHomeVideo(v);
  }

  Future<void> _resumeHomeVideo(VideoPlayerController v) async {
    try {
      await v.play();
    } catch (_) {
      // A transient platform play() failure (common right after a pause on
      // live HLS) should not immediately fail over to another source. Retry
      // the same video once before reloading only the active source.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      if (!mounted || _homeVideo != v) return;
      try {
        await v.play();
      } catch (_) {
        if (mounted && _homeVideo == v) {
          await _reloadCurrentHomeSource();
        }
        return;
      }
    }
    if (!mounted || _homeVideo != v) return;
    setState(() {});
    _scheduleHideHomeControls();
    _syncWakelock();
  }

  Future<void> _reloadCurrentHomeSource() async {
    final ch = _homePlayingChannel;
    if (ch == null) return;
    final source = _homeActiveSource;
    if (source == null) {
      _playOnHomeScreen(ch, _homePlaylist);
      return;
    }
    // Reconnect the same source from the live edge instead of skipping to a
    // backup stream, which may be offline.
    _triedSourceIds
      ..clear()
      ..add(source.id);
    await _initHomeStream(source);
  }

  void _pauseHomeForPushedRoute() {
    final v = _homeVideo;
    if (v != null && v.value.isInitialized && v.value.isPlaying) {
      v.pause();
      _homeHideTimer?.cancel();
      _homeShowControlsNotifier.value = true;
    }
  }

  void _resumeHomeForPushedRoute() {
    final v = _homeVideo;
    if (v == null || !v.value.isInitialized || v.value.hasError) return;
    if (!v.value.isPlaying) {
      unawaited(_resumeHomeVideo(v));
    }
  }

  Future<void> _reconnectHomeStream() async {
    if (_homeReconnecting) return;
    final ch = _homePlayingChannel;
    if (ch == null) return;
    final source = _homeActiveSource;
    if (_homeIsYouTubeMode || source == null) {
      _playOnHomeScreen(ch, _homePlaylist);
      return;
    }
    _homeReconnecting = true;
    try {
      // If auto-failover is enabled, try next source; otherwise retry same source
      final autoFailover = _ctrl.autoFailover;
      if (autoFailover) {
        final playable = ch.playableSources;
        // Try next available source
        for (var i = 0; i < playable.length; i++) {
          final s = playable[i];
          if (_triedSourceIds.contains(s.id)) continue;
          _triedSourceIds.add(s.id);
          setState(() {
            _homeActiveSource = s;
            _homeErrorMessage = _isBn
                ? 'অটো পরের সোর্স চেষ্টা হচ্ছে...'
                : 'Auto trying next source...';
          });
          await _tryInitHomeStream(s, _homeInitToken);
          return;
        }
        // No more sources
        setState(() {
          _homeIsLoading = false;
          _homeHasError = true;
          _homeErrorMessage = _isBn
              ? 'সব সোর্স চেষ্টা করা হয়েছে, বর্তমানে চালু হয়নি।'
              : 'All available sources failed. Channel may be offline.';
        });
      } else {
        // No auto-failover: retry the same source
        await _initHomeStream(source);
      }
    } finally {
      _homeReconnecting = false;
    }
  }

  void _playFromFavorites(Channel channel, List<Channel> items) {
    setState(() => _tabIndex = 0);
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(0);
    _playOnHomeScreen(channel, items);
  }

  StreamSource? get _homeCurrentSource =>
      _homeIsYouTubeMode ? _homeActiveYtSource : _homeActiveSource;

  List<StreamSource> get _homePlayableSourcesList {
    final ch = _homePlayingChannel;
    if (ch == null) return const [];
    return [
      ...ch.playableSources,
      ...ch.sources.where((s) => s.isYouTube),
    ];
  }

  void _selectHomeSource(StreamSource source) {
    _homeHideTimer?.cancel();
    _homeShowControlsNotifier.value = true;
    _lastControlInteraction = DateTime.now();
    _triedSourceIds.clear();
    _homeReconnecting = false;
    if (source.isYouTube) {
      _initHomeYouTube(source);
    } else {
      _initHomeStream(source);
    }
    _syncWakelock();
  }

  void _showHomeSourceSheet() {
    final ch = _homePlayingChannel;
    if (ch == null) return;
    _homeHideTimer?.cancel();
    _homeShowControlsNotifier.value = true;
    _lastControlInteraction = DateTime.now();
    final playable = ch.playableSources;
    final ytSources = ch.sources.where((s) => s.isYouTube).toList();
    final activeId = _homeCurrentSource?.id;
    final isBn = _isBn;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (sheetContext) => SafeArea(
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
                isBn ? 'স্ট্রিম সোর্স বেছে নিন' : 'Select Stream Source',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (playable.isEmpty && ytSources.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Text(
                          isBn
                              ? 'এই চ্যানেলের জন্য কোনো সোর্স পাওয়া যায়নি।'
                              : 'No sources available for this channel.',
                          style: const TextStyle(color: Colors.white54),
                        ),
                      ),
                    ...List.generate(playable.length, (i) {
                      final source = playable[i];
                      final active =
                          !_homeIsYouTubeMode && activeId == source.id;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          active
                              ? Icons.check_circle_rounded
                              : Icons.live_tv_rounded,
                          color: active ? AppColors.accent : Colors.white54,
                        ),
                        title: Text(
                          source.name,
                          style: TextStyle(
                            color: active ? Colors.white : Colors.white70,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        subtitle: (source.quality != null &&
                                source.quality!.isNotEmpty)
                            ? Text(
                                source.quality!,
                                style: const TextStyle(
                                  color: Colors.white38,
                                  fontSize: 12,
                                ),
                              )
                            : null,
                        trailing: active
                            ? const Text(
                                'LIVE',
                                style: TextStyle(
                                  color: AppColors.accent,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : null,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _selectHomeSource(source);
                        },
                      );
                    }),
                    ...ytSources.map((source) {
                      final active =
                          _homeIsYouTubeMode && activeId == source.id;
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          active
                              ? Icons.check_circle_rounded
                              : Icons.smart_display_rounded,
                          color: active ? AppColors.accent : Colors.redAccent,
                        ),
                        title: Text(
                          source.name,
                          style: TextStyle(
                            color: active ? Colors.white : Colors.white70,
                            fontWeight:
                                active ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        subtitle: const Text(
                          'YouTube Live',
                          style: TextStyle(
                            color: Colors.white38,
                            fontSize: 12,
                          ),
                        ),
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _selectHomeSource(source);
                        },
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  SliderThemeData get _homeVolumeSliderTheme => SliderThemeData(
        trackHeight: 6,
        trackShape: const RoundedRectSliderTrackShape(),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 9,
          elevation: 2,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 18),
        activeTrackColor: AppColors.accent,
        inactiveTrackColor: Colors.white24,
        thumbColor: Colors.white,
        overlayColor: AppColors.accent.withValues(alpha: 0.18),
      );

  void _showHomeScheduleSheet() {
    final ch = _homePlayingChannel;
    if (ch == null) return;
    _scheduleHideHomeControls();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.62),
      constraints: const BoxConstraints(maxWidth: 680),
      builder: (_) => EpgSheet(channel: ch, isBangla: _isBn),
    );
  }

  Widget _buildHomeScheduleButton({bool large = false}) {
    return TextButton.icon(
      onPressed: _showHomeScheduleSheet,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.12),
        padding: EdgeInsets.symmetric(
          horizontal: large ? 10 : 8,
          vertical: 4,
        ),
        minimumSize: const Size(0, 28),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(999),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
        ),
      ),
      icon: Icon(
        Icons.schedule_rounded,
        size: large ? 16 : 14,
      ),
      label: Text(
        _isBn ? 'সময়সূচি' : 'Schedule',
        style: TextStyle(
          fontSize: large ? 12 : 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _buildHomeSourceButton({bool compact = false}) {
    final current = _homeCurrentSource;
    if (current == null) return const SizedBox.shrink();
    final count = _homePlayableSourcesList.length;
    return TextButton.icon(
      onPressed: _showHomeSourceSheet,
      style: TextButton.styleFrom(
        foregroundColor: Colors.white,
        backgroundColor: Colors.white.withValues(alpha: 0.08),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        minimumSize: const Size(0, 30),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(9),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
        ),
      ),
      icon: const Icon(Icons.alt_route_rounded, size: 15),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              current.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                height: 1.1,
              ),
            ),
          ),
          if (count > 1)
            const Icon(Icons.arrow_drop_down_rounded,
                size: 16, color: Colors.white70),
        ],
      ),
    );
  }

  Widget _buildHomeErrorActions({required bool isBn, bool fullscreen = false}) {
    final hasMultiple = _homePlayableSourcesList.length > 1;
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () {
            if (fullscreen) _scheduleHideHomeControls();
            _retryHomeStream();
          },
          icon: const Icon(Icons.refresh_rounded, size: 16),
          label: Text(isBn ? 'পুনরায় চেষ্টা করুন' : 'Retry'),
        ),
        if (hasMultiple)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: const BorderSide(color: AppColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: _showHomeSourceSheet,
            icon: const Icon(Icons.alt_route_rounded, size: 16),
            label: Text(isBn ? 'সোর্স বদলান' : 'Change Source'),
          ),
      ],
    );
  }

  void _toggleHomeMute() {
    setState(() {
      _homeIsMuted = !_homeIsMuted;
      _homeVideo?.setVolume(_homeIsMuted ? 0 : _homeVolume);
    });
  }

  void _retryHomeStream() {
    final ch = _homePlayingChannel;
    if (ch == null) return;
    final playable = ch.playableSources;
    if (_ctrl.autoFailover &&
        playable.isNotEmpty &&
        playable.every((s) => _triedSourceIds.contains(s.id))) {
      _triedSourceIds.clear();
      _initHomeStream(playable.first);
      return;
    }
    _reconnectHomeStream();
  }

  void _jumpToCategory(CategoryId cat) {
    setState(() {
      _tabIndex = 0;
      _category = cat;
      _countryFilter = 'ALL';
      _searchCtrl.clear();
    });
    _syncWakelock();
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        0,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _resetFilters() {
    setState(() {
      _category = CategoryId.all;
      _countryFilter = 'ALL';
      _searchCtrl.clear();
    });
  }

  List<Channel> _filteredChannels() {
    final q = _searchCtrl.text.trim().toLowerCase();
    return _ctrl.allChannels.where((ch) {
      if (_tabIndex == 2 && !_ctrl.isFavorite(ch.id)) return false;
      if (_tabIndex == 0) {
        if (_countryFilter != 'ALL' &&
            ch.country.toUpperCase() != _countryFilter) {
          return false;
        }
        if (_category != CategoryId.all) {
          if (_category == CategoryId.favorites) {
            if (!_ctrl.isFavorite(ch.id)) return false;
          } else if (ch.category != _category) {
            return false;
          }
        }
      }
      if (q.isEmpty) return true;
      return ch.name.toLowerCase().contains(q) ||
          ch.nameBn.toLowerCase().contains(q) ||
          ch.country.toLowerCase().contains(q) ||
          ch.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
  }

  void _debounceSearch() {
    if (_searchDebounce.value) return;
    _searchDebounce.value = true;
    Timer(const Duration(milliseconds: 150), () {
      if (mounted) {
        setState(() {
          _filteredChannels();
        });
      }
      _searchDebounce.value = false;
    });
  }

  bool _isSonyTenChannel(Channel ch) {
    final text = '${ch.id} ${ch.name}'.toLowerCase();
    return text.contains('sony') && text.contains('ten');
  }

  List<Channel> _categoryRail(CategoryId cat) {
    final channels = _ctrl.allChannels.where((ch) => ch.category == cat);
    if (cat == CategoryId.sports) {
      return channels.where((ch) => !_isSonyTenChannel(ch)).take(10).toList();
    }
    return channels.take(10).toList();
  }

  Widget _buildCategoryChip(CategoryId cat, bool isBn) {
    final selected = _category == cat;
    return ChoiceChip(
      avatar: Icon(
        cat.icon,
        size: 16,
        color: selected ? Colors.white : Colors.white70,
      ),
      label: Text(cat.label(isBn)),
      selected: selected,
      onSelected: (_) {
        if (!selected) {
          HapticFeedback.selectionClick();
          setState(() => _category = cat);
        }
      },
      selectedColor: AppColors.accent.withValues(alpha: 0.92),
      backgroundColor: Colors.white.withValues(alpha: 0.08),
      disabledColor: Colors.white.withValues(alpha: 0.05),
      showCheckmark: false,
      elevation: 0,
      pressElevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      labelStyle: TextStyle(
        color: selected ? Colors.white : Colors.white70,
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
      ),
      side: BorderSide(
        color: selected
            ? Colors.white.withValues(alpha: 0.38)
            : Colors.white.withValues(alpha: 0.16),
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
      ),
    );
  }

  Widget _buildCountryChip(String code, bool isBn) {
    final active = _countryFilter == code;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _countryFilter = code),
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? null : Colors.white.withValues(alpha: 0.08),
          gradient: active
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppColors.accent.withValues(alpha: 0.92),
                    AppColors.accent.withValues(alpha: 0.60),
                  ],
                )
              : null,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active
                ? Colors.white.withValues(alpha: 0.38)
                : Colors.white.withValues(alpha: 0.16),
          ),
          boxShadow: active
              ? [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.35),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: Text(
          code == 'ALL' ? (isBn ? 'সব দেশ' : 'All Regions') : code,
          style: TextStyle(
            color: active ? Colors.white : Colors.white60,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildSearchField(bool isBn) {
    return SizedBox(
      height: 40,
      child: TextField(
        controller: _searchCtrl,
        focusNode: _searchFocus,
        onChanged: (_) {
          _searchDebounce.value = !_searchDebounce.value;
          _debounceSearch();
        },
        style: const TextStyle(color: Colors.white, fontSize: 13.5),
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: _tabIndex == 2
              ? (isBn ? 'প্রিয় চ্যানেল খুঁজুন...' : 'Search favorites...')
              : (isBn ? 'চ্যানেল খুঁজুন...' : 'Search channels...'),
          hintStyle: const TextStyle(color: Colors.white38, fontSize: 13.5),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Colors.white54,
            size: 19,
          ),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 36, minHeight: 36),
          suffixIcon: _searchCtrl.text.isEmpty
              ? null
              : IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  onPressed: () {
                    _searchCtrl.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.close_rounded, color: Colors.white54),
                ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.08),
          isDense: true,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
              color: Colors.white.withValues(alpha: 0.16),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.accent, width: 1.4),
          ),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 0, horizontal: 10),
        ),
      ),
    );
  }

  Widget _buildHomeInlinePlayer({
    required double height,
    required double radius,
    bool liquidGlass = false,
  }) {
    Widget controlBar({
      required bool isTop,
      required EdgeInsets padding,
      required Widget child,
    }) {
      final bar = Container(
        padding: padding,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: isTop ? Alignment.topCenter : Alignment.bottomCenter,
            end: isTop ? Alignment.bottomCenter : Alignment.topCenter,
            colors: liquidGlass
                ? const [
                    Color(0xC7070B14),
                    Color(0x66070B14),
                    Colors.transparent,
                  ]
                : [
                    Colors.black.withValues(alpha: 0.85),
                    Colors.transparent,
                  ],
          ),
          border: liquidGlass
              ? Border(
                  bottom: isTop
                      ? BorderSide(
                          color: Colors.white.withValues(alpha: 0.12),
                        )
                      : BorderSide.none,
                  top: isTop
                      ? BorderSide.none
                      : BorderSide(
                          color: Colors.white.withValues(alpha: 0.10),
                        ),
                )
              : null,
        ),
        child: child,
      );
      return bar;
    }

    final Widget content = Listener(
      onPointerHover: (_) => _onHomeUserInteraction(),
      onPointerMove: (_) => _onHomeUserInteraction(),
      onPointerDown: (_) => _onHomePointerDown(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onHomePlayerTap,
        child: Stack(
          children: [
            Positioned.fill(
              child: _homeIsLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.accent))
                  : _homeHasError
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _homeErrorMessage,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 13,
                                  ),
                                ),
                                if (_homeCurrentSource != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    '${_isBn ? 'সোর্স' : 'Source'}: ${_homeCurrentSource!.name}',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 11.5,
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                _buildHomeErrorActions(isBn: _isBn),
                              ],
                            ),
                          ),
                        )
                      : _homeIsYouTubeMode && _homeYtController != null
                          ? WebViewWidget(controller: _homeYtController!)
                          : _homeVideo != null &&
                                  _homeVideo!.value.isInitialized
                              ? IgnorePointer(
                                  child: RepaintBoundary(
                                    child: Center(
                                      child: AspectRatio(
                                        aspectRatio:
                                            _homeVideo!.value.aspectRatio > 0
                                                ? _homeVideo!.value.aspectRatio
                                                : 16 / 9,
                                        child: VideoPlayer(
                                          _homeVideo!,
                                          key: _homeVideoKey,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              : const Center(
                                  child: CircularProgressIndicator(
                                      color: AppColors.accent)),
            ),
            if (liquidGlass)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius - 4),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withValues(alpha: 0.09),
                          Colors.transparent,
                          Colors.white.withValues(alpha: 0.035),
                        ],
                        stops: const [0.0, 0.32, 1.0],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.16),
                        width: 1,
                      ),
                    ),
                  ),
                ),
              ),
            ValueListenableBuilder<bool>(
              valueListenable: _homeShowControlsNotifier,
              builder: (context, showControls, child) => AnimatedOpacity(
                opacity: showControls || _homeHasError ? 1 : 0,
                duration: const Duration(milliseconds: 180),
                child: IgnorePointer(
                  ignoring: !showControls && !_homeHasError,
                  child: child!,
                ),
              ),
              child: Stack(
                children: [
                  // Top bar overlay
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: controlBar(
                      isTop: true,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      child: Row(
                        children: [
                          ChannelLogo(
                            logoUrl: _homePlayingChannel!.logo,
                            name: _homePlayingChannel!.name,
                            accentColor: _homePlayingChannel!.parsedColor,
                            size: 32,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _homePlayingChannel!.displayName(_isBn),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                if (_homePlayingChannel!.currentProgram != null)
                                  Text(
                                    _homePlayingChannel!.currentProgram!
                                        .displayTitle(_isBn),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.7),
                                      fontSize: 11,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildHomeScheduleButton(),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: Colors.red.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'LIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  // Bottom control overlay bar
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: controlBar(
                      isTop: false,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: _homeVideo != null &&
                                    _homeVideo!.value.isPlaying
                                ? 'Pause'
                                : 'Play',
                            iconSize: 28,
                            color: Colors.white,
                            onPressed: _toggleHomePlayPause,
                            icon: Icon(
                              _homeVideo != null && _homeVideo!.value.isPlaying
                                  ? Icons.pause_circle_filled_rounded
                                  : Icons.play_circle_filled_rounded,
                              color: AppColors.accent,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: _buildHomeSourceButton(compact: true),
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: _homeIsMuted ? 'Unmute' : 'Mute',
                                iconSize: 20,
                                color: Colors.white70,
                                onPressed: _toggleHomeMute,
                                icon: Icon(
                                  _homeIsMuted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                ),
                              ),
                              SizedBox(
                                width: 128,
                                height: 36,
                                child: SliderTheme(
                                  data: _homeVolumeSliderTheme,
                                  child: Slider(
                                    value: _homeIsMuted ? 0.0 : _homeVolume,
                                    min: 0.0,
                                    max: 1.0,
                                    onChanged: (val) {
                                      _scheduleHideHomeControls();
                                      setState(() {
                                        _homeVolume = val;
                                        _homeIsMuted = val == 0.0;
                                      });
                                      _homeVideo?.setVolume(val);
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                icon: const Icon(Icons.fullscreen_rounded,
                                    color: Colors.white),
                                tooltip: 'Full Screen',
                                onPressed: _toggleHomeFullscreen,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    if (liquidGlass) {
      return Container(
        height: height,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.36),
              Colors.white.withValues(alpha: 0.12),
              AppColors.accent.withValues(alpha: 0.26),
              Colors.white.withValues(alpha: 0.18),
            ],
            stops: const [0.0, 0.36, 0.72, 1.0],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.30),
            width: 1,
          ),
          boxShadow: kIsWeb
              ? const []
              : [
                  BoxShadow(
                    color: AppColors.accent.withValues(alpha: 0.24),
                    blurRadius: 30,
                    spreadRadius: 1,
                    offset: const Offset(0, 10),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.48),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
        ),
        clipBehavior: Clip.hardEdge,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - 4),
          child: ColoredBox(
            color: const Color(0xE6070B14),
            child: content,
          ),
        ),
      );
    }

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.black,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.18),
          width: 1,
        ),
        boxShadow: kIsWeb
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.55),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
                BoxShadow(
                  color: AppColors.accent.withValues(alpha: 0.18),
                  blurRadius: 28,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }

  Widget _buildRecommendedPanel({
    required List<Channel> channels,
    required bool isDesktop,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xCC0D1424),
        borderRadius: BorderRadius.circular(isDesktop ? 20 : 16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 16,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    _isBn ? 'রেকমেন্ডেড চ্যানেল' : 'Recommended',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  '${channels.length}',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.48),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: Colors.white.withValues(alpha: 0.08),
          ),
          Expanded(
            child: channels.isEmpty
                ? Center(
                    child: Text(
                      _isBn ? 'আর কোনো চ্যানেল নেই' : 'No more channels',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 12,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                    itemCount: channels.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 4),
                    itemBuilder: (context, index) {
                      final ch = channels[index];
                      return _RecommendedChannelTile(
                        channel: ch,
                        isBangla: _isBn,
                        isFavorite: _ctrl.isFavorite(ch.id),
                        isSelected: ch.id == _homePlayingChannel?.id,
                        onTap: () => _playOnHomeScreen(ch, channels),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeHeroSplit({
    required List<Channel> items,
    required bool isDesktop,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        const gap = 20.0;
        final leftFlex = isDesktop ? 7 : 13;
        final rightFlex = isDesktop ? 3 : 7;
        final leftWidth = (width - gap) * leftFlex / (leftFlex + rightFlex);
        const glassFrame = 4.0;
        final playerHeight =
            ((leftWidth - glassFrame * 2) * 9 / 16) + glassFrame * 2;
        return SizedBox(
          height: playerHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: leftFlex,
                child: _buildHomeInlinePlayer(
                  height: playerHeight,
                  radius: isDesktop ? 22 : 20,
                  liquidGlass: true,
                ),
              ),
              const SizedBox(width: gap),
              Expanded(
                flex: rightFlex,
                child: _buildRecommendedPanel(
                  channels: items,
                  isDesktop: isDesktop,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildFavoritesOverlay(BuildContext context) {
    final isBn = _isBn;
    final screenSize = MediaQuery.of(context).size;
    final screenWidth = screenSize.width;
    final isDesktop = screenWidth >= AppBreakpoints.desktop;
    final contentWidth =
        screenWidth.clamp(0.0, AppBreakpoints.maxContentWidth).toDouble();
    final gutter = isDesktop ? AppBreakpoints.desktopGutter : 16.0;
    final crossAxisCount = isDesktop
        ? ((contentWidth - gutter * 2 + 14) / 200).floor().clamp(4, 7).toInt()
        : (screenWidth >= 600 ? 4 : 3);
    final gridSpacing = isDesktop ? 14.0 : 12.0;
    final gridTileWidth =
        (contentWidth - gutter * 2 - gridSpacing * (crossAxisCount - 1)) /
            crossAxisCount;
    final gridCompact = gridTileWidth < 118;
    final gridAspectRatio =
        isDesktop ? 1.10 : (screenWidth >= 600 ? 1.0 : 0.92);
    final listSidePad = isDesktop
        ? ((contentWidth - 960) / 2).clamp(gutter, contentWidth / 2).toDouble()
        : 16.0;

    final query = _favSearchCtrl.text.trim().toLowerCase();
    final items = _ctrl.favoriteChannels.where((ch) {
      if (query.isEmpty) return true;
      return ch.name.toLowerCase().contains(query) ||
          ch.nameBn.toLowerCase().contains(query) ||
          ch.country.toLowerCase().contains(query) ||
          ch.tags.any((t) => t.toLowerCase().contains(query));
    }).toList();

    return AppBackground(
      child: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.accent,
          onRefresh: _ctrl.refreshPlaylist,
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop
                    ? AppBreakpoints.maxContentWidth
                    : double.infinity,
              ),
              child: CustomScrollView(
                controller: _favScrollCtrl,
                physics: const AlwaysScrollableScrollPhysics(),
                scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                slivers: [
                  SliverAppBar(
                    floating: true,
                    pinned: false,
                    snap: true,
                    scrolledUnderElevation: 0,
                    backgroundColor: Colors.transparent,
                    surfaceTintColor: Colors.transparent,
                    elevation: 0,
                    flexibleSpace: const GlassBarBackground(
                      blur: 0,
                      tint: Color(0xD9070B14),
                    ),
                    centerTitle: false,
                    titleSpacing: isDesktop ? gutter : 12,
                    title: Row(
                      children: [
                        const Icon(Icons.favorite_rounded,
                            color: AppColors.accent, size: 26),
                        if (isDesktop) ...[
                          const SizedBox(width: 10),
                          Text(
                            isBn ? 'প্রিয় চ্যানেল' : 'Favorites',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.5,
                            ),
                          ),
                          if (items.isNotEmpty) ...[
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceElevated,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: Text(
                                '${items.length}',
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 28),
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 440),
                                child: _buildFavoritesSearchField(isBn),
                              ),
                            ),
                          ),
                        ] else ...[
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 96),
                            child: Text(
                              isBn ? 'প্রিয় চ্যানেল' : 'Favorites',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: _buildFavoritesSearchField(isBn)),
                        ],
                      ],
                    ),
                    actions: [
                      IconButton(
                        tooltip: _ctrl.useListView ? 'Grid view' : 'List view',
                        onPressed: _ctrl.toggleListView,
                        padding: isDesktop ? null : EdgeInsets.zero,
                        constraints: isDesktop
                            ? null
                            : const BoxConstraints.tightFor(
                                width: 36, height: 36),
                        icon: Icon(
                          _ctrl.useListView
                              ? Icons.grid_view_rounded
                              : Icons.view_agenda_outlined,
                          color: Colors.white70,
                        ),
                      ),
                      TextButton(
                        onPressed: _ctrl.toggleLanguage,
                        style: isDesktop
                            ? null
                            : TextButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                minimumSize: const Size(34, 36),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                        child: Text(
                          isBn ? 'EN' : 'বাংলা',
                          style: const TextStyle(
                              color: Colors.white, fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: isBn ? 'রিফ্রেশ' : 'Sync Playlist',
                        padding: isDesktop ? null : EdgeInsets.zero,
                        constraints: isDesktop
                            ? null
                            : const BoxConstraints.tightFor(
                                width: 36, height: 36),
                        onPressed: _ctrl.syncing
                            ? null
                            : () async {
                                final count = await _ctrl.refreshPlaylist();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      isBn
                                          ? '$count টি চ্যানেল আপডেট হয়েছে।'
                                          : 'Synced $count channels.',
                                    ),
                                  ),
                                );
                              },
                        icon: _ctrl.syncing
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppColors.accent,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded,
                                color: Colors.white70),
                      ),
                    ],
                  ),
                  if (items.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.tv_off_rounded,
                                  color: Colors.white38, size: 42),
                              const SizedBox(height: 10),
                              Text(
                                isBn
                                    ? 'এখনো কোনো প্রিয় চ্যানেল নেই।'
                                    : 'No favorite channels saved yet.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                    color: Colors.white60, fontSize: 14),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else if (_ctrl.useListView)
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                          listSidePad, 0, listSidePad, isDesktop ? 48 : 108),
                      sliver: SliverList.separated(
                        itemCount: items.length,
                        addAutomaticKeepAlives: false,
                        separatorBuilder: (_, __) =>
                            SizedBox(height: isDesktop ? 12 : 10),
                        itemBuilder: (context, index) {
                          final ch = items[index];
                          return ChannelListTile(
                            channel: ch,
                            isBangla: isBn,
                            isFavorite: _ctrl.isFavorite(ch.id),
                            onTap: () => _playFromFavorites(ch, items),
                            onToggleFavorite: () => _ctrl.toggleFavorite(ch.id),
                          );
                        },
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                          gutter, 0, gutter, isDesktop ? 48 : 108),
                      sliver: SliverGrid(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final ch = items[index];
                            return ChannelCard(
                              channel: ch,
                              isBangla: isBn,
                              isFavorite: _ctrl.isFavorite(ch.id),
                              compact: gridCompact,
                              onTap: () => _playFromFavorites(ch, items),
                              onToggleFavorite: () =>
                                  _ctrl.toggleFavorite(ch.id),
                            );
                          },
                          childCount: items.length,
                          addAutomaticKeepAlives: false,
                        ),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          mainAxisSpacing: isDesktop ? 14 : 12,
                          crossAxisSpacing: isDesktop ? 14 : 12,
                          childAspectRatio: gridAspectRatio,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFavoritesSearchField(bool isBn) {
    return SizedBox(
      height: 40,
      child: TextField(
        controller: _favSearchCtrl,
        focusNode: _favSearchFocus,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(color: Colors.white, fontSize: 13.5),
        textAlignVertical: TextAlignVertical.center,
        decoration: InputDecoration(
          hintText: isBn ? 'প্রিয় চ্যানেল খুঁজুন...' : 'Search favorites...',
          hintStyle: const TextStyle(color: Colors.white38, fontSize: 13.5),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: Colors.white54,
            size: 19,
          ),
          prefixIconConstraints:
              const BoxConstraints(minWidth: 36, minHeight: 36),
          suffixIcon: _favSearchCtrl.text.isEmpty
              ? null
              : IconButton(
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  onPressed: () {
                    _favSearchCtrl.clear();
                    setState(() {});
                  },
                  icon: const Icon(Icons.close_rounded, color: Colors.white54),
                ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.08),
          isDense: true,
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
              color: Colors.white.withValues(alpha: 0.16),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.accent, width: 1.4),
          ),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 0, horizontal: 10),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _ctrl,
      builder: (context, _) {
        final isBn = _ctrl.isBangla;

        if (_homeIsFullscreen && _homePlayingChannel != null) {
          return PopScope(
            canPop: false,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) {
                _toggleHomeFullscreen();
              }
            },
            child: Scaffold(
              backgroundColor: Colors.black,
              body: Listener(
                onPointerHover: (_) => _onHomeUserInteraction(),
                onPointerMove: (_) => _onHomeUserInteraction(),
                onPointerDown: (_) => _onHomePointerDown(),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _onHomePlayerTap,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: _homeIsLoading
                            ? const Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.accent))
                            : _homeHasError
                                ? Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(_homeErrorMessage,
                                            style: const TextStyle(
                                                color: Colors.white70)),
                                        if (_homeCurrentSource != null) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            '${isBn ? 'সোর্স' : 'Source'}: ${_homeCurrentSource!.name}',
                                            style: const TextStyle(
                                                color: Colors.white54,
                                                fontSize: 12),
                                          ),
                                        ],
                                        const SizedBox(height: 10),
                                        _buildHomeErrorActions(
                                            isBn: isBn, fullscreen: true),
                                      ],
                                    ),
                                  )
                                : _homeIsYouTubeMode &&
                                        _homeYtController != null
                                    ? WebViewWidget(
                                        controller: _homeYtController!)
                                    : _homeVideo != null &&
                                            _homeVideo!.value.isInitialized
                                        ? IgnorePointer(
                                            child: Center(
                                              child: AspectRatio(
                                                aspectRatio: _homeVideo!
                                                            .value.aspectRatio >
                                                        0
                                                    ? _homeVideo!
                                                        .value.aspectRatio
                                                    : 16 / 9,
                                                child: VideoPlayer(
                                                  _homeVideo!,
                                                  key: _homeVideoKey,
                                                ),
                                              ),
                                            ),
                                          )
                                        : const Center(
                                            child: CircularProgressIndicator(
                                                color: AppColors.accent)),
                      ),
                      ValueListenableBuilder<bool>(
                        valueListenable: _homeShowControlsNotifier,
                        builder: (context, showControls, child) =>
                            AnimatedOpacity(
                          opacity: showControls || _homeHasError ? 1 : 0,
                          duration: const Duration(milliseconds: 180),
                          child: IgnorePointer(
                            ignoring: !showControls && !_homeHasError,
                            child: child!,
                          ),
                        ),
                        child: Stack(
                          children: [
                            Positioned(
                              top: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 10),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.85),
                                      Colors.transparent
                                    ],
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    ChannelLogo(
                                      logoUrl: _homePlayingChannel!.logo,
                                      name: _homePlayingChannel!.name,
                                      accentColor:
                                          _homePlayingChannel!.parsedColor,
                                      size: 36,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        _homePlayingChannel!.displayName(isBn),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    _buildHomeScheduleButton(large: true),
                                  ],
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: 0,
                              left: 0,
                              right: 0,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.bottomCenter,
                                    end: Alignment.topCenter,
                                    colors: [
                                      Colors.black.withValues(alpha: 0.85),
                                      Colors.transparent
                                    ],
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      iconSize: 32,
                                      color: Colors.white,
                                      onPressed: () {
                                        _scheduleHideHomeControls();
                                        _toggleHomePlayPause();
                                      },
                                      icon: Icon(
                                        _homeVideo != null &&
                                                _homeVideo!.value.isPlaying
                                            ? Icons.pause_circle_filled_rounded
                                            : Icons.play_circle_filled_rounded,
                                        color: AppColors.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Align(
                                        alignment: Alignment.centerLeft,
                                        child: _buildHomeSourceButton(),
                                      ),
                                    ),
                                    IconButton(
                                      iconSize: 24,
                                      color: Colors.white,
                                      onPressed: () {
                                        _scheduleHideHomeControls();
                                        _toggleHomeMute();
                                      },
                                      icon: Icon(_homeIsMuted
                                          ? Icons.volume_off_rounded
                                          : Icons.volume_up_rounded),
                                    ),
                                    SizedBox(
                                      width: 180,
                                      height: 40,
                                      child: SliderTheme(
                                        data: _homeVolumeSliderTheme,
                                        child: Slider(
                                          value:
                                              _homeIsMuted ? 0.0 : _homeVolume,
                                          min: 0.0,
                                          max: 1.0,
                                          onChanged: (val) {
                                            _scheduleHideHomeControls();
                                            setState(() {
                                              _homeVolume = val;
                                              _homeIsMuted = val == 0.0;
                                            });
                                            _homeVideo?.setVolume(val);
                                          },
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    IconButton(
                                      icon: const Icon(
                                          Icons.fullscreen_exit_rounded,
                                          color: Colors.white,
                                          size: 28),
                                      tooltip: 'Exit Full Screen',
                                      onPressed: _toggleHomeFullscreen,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final items = _filteredChannels();
        final screenSize = MediaQuery.of(context).size;
        final screenWidth = screenSize.width;
        final screenHeight = screenSize.height;
        final isDesktop = screenWidth >= AppBreakpoints.desktop;
        // Keep the classic mobile layout on phones (portrait and landscape);
        // use the split player + recommendations layout on tablet/desktop.
        final useSplitHome =
            screenWidth >= 600 && screenSize.shortestSide >= 500;
        final contentWidth =
            screenWidth.clamp(0.0, AppBreakpoints.maxContentWidth).toDouble();
        final gutter = isDesktop ? AppBreakpoints.desktopGutter : 16.0;
        final crossAxisCount = isDesktop
            ? ((contentWidth - gutter * 2 + 14) / 200)
                .floor()
                .clamp(4, 7)
                .toInt()
            : (screenWidth >= 600 ? 4 : 3);
        final gridSpacing = isDesktop ? 14.0 : 12.0;
        final gridTileWidth =
            (contentWidth - gutter * 2 - gridSpacing * (crossAxisCount - 1)) /
                crossAxisCount;
        final gridCompact = gridTileWidth < 118;
        final gridAspectRatio =
            isDesktop ? 1.10 : (screenWidth >= 600 ? 1.0 : 0.92);
        // Every inline player uses the rounded, inset liquid-glass card.
        // Phones get a slightly tighter side inset than tablet/desktop.
        const liquidGlassFrame = 4.0;
        final inlinePlayerSideInset = useSplitHome ? gutter : 12.0;
        final inlinePlayerWidth = (contentWidth - inlinePlayerSideInset * 2)
            .clamp(0.0, double.infinity)
            .toDouble();
        final rawInlinePlayerHeight =
            ((inlinePlayerWidth - liquidGlassFrame * 2) * 9 / 16) +
                liquidGlassFrame * 2;
        final maxInlinePlayerHeight =
            (screenHeight * 0.68).clamp(160.0, 2000.0);
        final inlinePlayerHeight = isDesktop
            ? rawInlinePlayerHeight
                .clamp(160.0, maxInlinePlayerHeight)
                .toDouble()
            : rawInlinePlayerHeight;
        final listSidePad = isDesktop
            ? ((contentWidth - 960) / 2)
                .clamp(gutter, contentWidth / 2)
                .toDouble()
            : 16.0;
        final countries = _ctrl.availableCountries;
        final recent = _ctrl.recentChannels;
        final isBrowsingHome = _tabIndex == 0 &&
            _searchCtrl.text.trim().isEmpty &&
            _category == CategoryId.all &&
            _countryFilter == 'ALL';

        final sportsRail = _categoryRail(CategoryId.sports);
        final newsRail = _categoryRail(CategoryId.news);
        final entertainmentRail = _categoryRail(CategoryId.entertainment);

        final Widget feedContent = SafeArea(
          bottom: false,
          child: RefreshIndicator(
            color: AppColors.accent,
            onRefresh: _ctrl.refreshPlaylist,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop
                      ? AppBreakpoints.maxContentWidth
                      : double.infinity,
                ),
                child: CustomScrollView(
                  controller: _scrollCtrl,
                  physics: const AlwaysScrollableScrollPhysics(),
                  scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                  slivers: [
                    SliverAppBar(
                      floating: true,
                      pinned: false,
                      snap: true,
                      scrolledUnderElevation: 0,
                      backgroundColor: Colors.transparent,
                      surfaceTintColor: Colors.transparent,
                      elevation: 0,
                      flexibleSpace: const GlassBarBackground(
                        blur: 0,
                        tint: Color(0xD9070B14),
                      ),
                      centerTitle: false,
                      titleSpacing: isDesktop ? gutter : 12,
                      title: Row(
                        children: [
                          if (_tabIndex == 2)
                            const Icon(Icons.favorite_rounded,
                                color: AppColors.accent, size: 26)
                          else
                            const WatchTvBrandMark(size: 32),
                          if (isDesktop) ...[
                            const SizedBox(width: 10),
                            Text(
                              _tabIndex == 2
                                  ? (isBn ? 'প্রিয় চ্যানেল' : 'Favorites')
                                  : 'WatchTV',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.5,
                              ),
                            ),
                            if (_tabIndex == 2 && items.isNotEmpty) ...[
                              const SizedBox(width: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Text(
                                  '${items.length}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 28),
                            Expanded(
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 440),
                                  child: _buildSearchField(isBn),
                                ),
                              ),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 96),
                              child: Text(
                                _tabIndex == 2
                                    ? (isBn ? 'প্রিয় চ্যানেল' : 'Favorites')
                                    : 'WatchTV',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: _buildSearchField(isBn)),
                          ],
                        ],
                      ),
                      actions: [
                        IconButton(
                          tooltip:
                              _ctrl.useListView ? 'Grid view' : 'List view',
                          onPressed: _ctrl.toggleListView,
                          padding: isDesktop ? null : EdgeInsets.zero,
                          constraints: isDesktop
                              ? null
                              : const BoxConstraints.tightFor(
                                  width: 36, height: 36),
                          icon: Icon(
                            _ctrl.useListView
                                ? Icons.grid_view_rounded
                                : Icons.view_agenda_outlined,
                            color: Colors.white70,
                          ),
                        ),
                        TextButton(
                          onPressed: _ctrl.toggleLanguage,
                          style: isDesktop
                              ? null
                              : TextButton.styleFrom(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  minimumSize: const Size(34, 36),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                          child: Text(
                            isBn ? 'EN' : 'বাংলা',
                            style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600),
                          ),
                        ),
                        IconButton(
                          tooltip: isBn ? 'রিফ্রেশ' : 'Sync Playlist',
                          padding: isDesktop ? null : EdgeInsets.zero,
                          constraints: isDesktop
                              ? null
                              : const BoxConstraints.tightFor(
                                  width: 36, height: 36),
                          onPressed: _ctrl.syncing
                              ? null
                              : () async {
                                  final count = await _ctrl.refreshPlaylist();
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        isBn
                                            ? '$count টি চ্যানেল আপডেট হয়েছে।'
                                            : 'Synced $count channels.',
                                      ),
                                    ),
                                  );
                                },
                          icon: _ctrl.syncing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: AppColors.accent,
                                  ),
                                )
                              : const Icon(Icons.refresh_rounded,
                                  color: Colors.white70),
                        ),
                      ],
                    ),
                    // Keep the inline player mounted in the same slot for every
                    // tab so switching to Schedule/Favorites/Settings never tears
                    // down the underlying video surface or platform view.
                    if (_homePlayingChannel != null && useSplitHome)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 12),
                          child: _buildHomeHeroSplit(
                            items: items,
                            isDesktop: isDesktop,
                          ),
                        ),
                      )
                    else if (_homePlayingChannel != null)
                      SliverPersistentHeader(
                        pinned: !isDesktop,
                        delegate: _InlinePlayerHeaderDelegate(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              inlinePlayerSideInset,
                              6,
                              inlinePlayerSideInset,
                              12,
                            ),
                            child: _buildHomeInlinePlayer(
                              height: inlinePlayerHeight,
                              radius: isDesktop ? 22 : (useSplitHome ? 20 : 26),
                              liquidGlass: true,
                            ),
                          ),
                          extent: inlinePlayerHeight + 18,
                        ),
                      ),
                    if (_tabIndex == 0)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 14),
                          child: isDesktop
                              ? Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final cat in CategoryId.values)
                                      _buildCategoryChip(cat, isBn),
                                  ],
                                )
                              : SizedBox(
                                  height: 40,
                                  child: ListView.builder(
                                    scrollDirection: Axis.horizontal,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 16),
                                    itemCount: CategoryId.values.length,
                                    itemBuilder: (_, index) =>
                                        VerticalScrollPassThrough(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          right: index <
                                                  CategoryId.values.length - 1
                                              ? 8
                                              : 0,
                                        ),
                                        child: _buildCategoryChip(
                                          CategoryId.values[index],
                                          isBn,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ),
                    if (isBrowsingHome) ...[
                      if (isDesktop)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 24),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 5,
                                  child: FeaturedCarousel(
                                    channels: _ctrl.featuredChannels,
                                    isBangla: isBn,
                                    isFavorite: _ctrl.isFavorite,
                                    onPlay: (ch) => _playOnHomeScreen(
                                        ch, _ctrl.allChannels),
                                    onToggleFavorite: _ctrl.toggleFavorite,
                                    desktop: true,
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 3,
                                  child: _DesktopHeroPanel(
                                    title: recent.isNotEmpty
                                        ? (isBn
                                            ? 'আবার দেখা শুরু করুন'
                                            : 'Continue Watching')
                                        : (isBn
                                            ? 'জনপ্রিয় চ্যানেল'
                                            : 'Top Picks'),
                                    channels: (recent.isNotEmpty
                                            ? recent
                                            : _ctrl.featuredChannels)
                                        .take(4)
                                        .toList(),
                                    isBangla: isBn,
                                    onPlay: (ch) => _playOnHomeScreen(
                                      ch,
                                      recent.isNotEmpty
                                          ? recent
                                          : _ctrl.allChannels,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 22),
                            child: FeaturedCarousel(
                              channels: _ctrl.featuredChannels,
                              isBangla: isBn,
                              isFavorite: _ctrl.isFavorite,
                              onPlay: (ch) =>
                                  _playOnHomeScreen(ch, _ctrl.allChannels),
                              onToggleFavorite: _ctrl.toggleFavorite,
                              desktop: false,
                            ),
                          ),
                        ),
                      if (recent.isNotEmpty && !isDesktop)
                        SliverToBoxAdapter(
                          child: _HorizontalChannelRail(
                            isDesktop: isDesktop,
                            gutter: gutter,
                            title: isBn
                                ? 'আবার দেখা শুরু করুন'
                                : 'Continue Watching',
                            channels: recent.take(10).toList(),
                            isBangla: isBn,
                            isFavorite: _ctrl.isFavorite,
                            onPlay: (ch) => _playOnHomeScreen(ch, recent),
                            onToggleFavorite: _ctrl.toggleFavorite,
                          ),
                        ),
                      if (sportsRail.isNotEmpty)
                        SliverToBoxAdapter(
                          child: _HorizontalChannelRail(
                            isDesktop: isDesktop,
                            gutter: gutter,
                            title: isBn ? 'লাইভ খেলাধুলা' : 'Live Sports',
                            actionLabel: isBn ? 'সব দেখুন' : 'See all',
                            onAction: () => _jumpToCategory(CategoryId.sports),
                            channels: sportsRail,
                            isBangla: isBn,
                            isFavorite: _ctrl.isFavorite,
                            onPlay: (ch) => _playOnHomeScreen(ch, sportsRail),
                            onToggleFavorite: _ctrl.toggleFavorite,
                          ),
                        ),
                      if (newsRail.isNotEmpty)
                        SliverToBoxAdapter(
                          child: _HorizontalChannelRail(
                            isDesktop: isDesktop,
                            gutter: gutter,
                            title: isBn ? 'সংবাদ ও আপডেট' : 'Breaking News',
                            actionLabel: isBn ? 'সব দেখুন' : 'See all',
                            onAction: () => _jumpToCategory(CategoryId.news),
                            channels: newsRail,
                            isBangla: isBn,
                            isFavorite: _ctrl.isFavorite,
                            onPlay: (ch) => _playOnHomeScreen(ch, newsRail),
                            onToggleFavorite: _ctrl.toggleFavorite,
                          ),
                        ),
                      if (entertainmentRail.isNotEmpty)
                        SliverToBoxAdapter(
                          child: _HorizontalChannelRail(
                            isDesktop: isDesktop,
                            gutter: gutter,
                            title: isBn ? 'বিনোদন ও নাটক' : 'Entertainment',
                            actionLabel: isBn ? 'সব দেখুন' : 'See all',
                            onAction: () =>
                                _jumpToCategory(CategoryId.entertainment),
                            channels: entertainmentRail,
                            isBangla: isBn,
                            isFavorite: _ctrl.isFavorite,
                            onPlay: (ch) =>
                                _playOnHomeScreen(ch, entertainmentRail),
                            onToggleFavorite: _ctrl.toggleFavorite,
                          ),
                        ),
                    ],
                    if (_tabIndex == 0)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    isBrowsingHome
                                        ? (isBn
                                            ? 'সব চ্যানেল'
                                            : 'Browse All Channels')
                                        : _category.label(isBn),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const Spacer(),
                                  Text(
                                    '${items.length}',
                                    style: TextStyle(
                                      color:
                                          Colors.white.withValues(alpha: 0.48),
                                      fontSize: 13,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures()
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              SizedBox(
                                height: 32,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  itemCount: countries.length,
                                  itemBuilder: (_, idx) =>
                                      VerticalScrollPassThrough(
                                    child: Padding(
                                      padding: EdgeInsets.only(
                                        right: idx < countries.length - 1
                                            ? (isDesktop ? 8 : 6)
                                            : 0,
                                      ),
                                      child: _buildCountryChip(
                                        countries[idx],
                                        isBn,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    if (items.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.tv_off_rounded,
                                    color: Colors.white38, size: 42),
                                const SizedBox(height: 10),
                                Text(
                                  _tabIndex == 2
                                      ? (isBn
                                          ? 'এখনো কোনো প্রিয় চ্যানেল নেই।'
                                          : 'No favorite channels saved yet.')
                                      : (isBn
                                          ? 'এই ফিল্টারে কোনো চ্যানেল পাওয়া যায়নি।'
                                          : 'No channels match your current filters.'),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                      color: Colors.white60, fontSize: 14),
                                ),
                                if (_tabIndex == 0) ...[
                                  const SizedBox(height: 14),
                                  OutlinedButton(
                                    onPressed: _resetFilters,
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: Colors.white,
                                      side: const BorderSide(
                                          color: AppColors.border),
                                    ),
                                    child: Text(isBn
                                        ? 'সব ফিল্টার রিসেট'
                                        : 'Reset Filters'),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      )
                    else if (_ctrl.useListView)
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                            listSidePad, 0, listSidePad, isDesktop ? 48 : 108),
                        sliver: SliverList.separated(
                          itemCount: items.length,
                          addAutomaticKeepAlives: false,
                          separatorBuilder: (_, __) =>
                              SizedBox(height: isDesktop ? 12 : 10),
                          itemBuilder: (context, index) {
                            final ch = items[index];
                            return ChannelListTile(
                              channel: ch,
                              isBangla: isBn,
                              isFavorite: _ctrl.isFavorite(ch.id),
                              onTap: () => _playOnHomeScreen(ch, items),
                              onToggleFavorite: () =>
                                  _ctrl.toggleFavorite(ch.id),
                            );
                          },
                        ),
                      )
                    else
                      SliverPadding(
                        padding: EdgeInsets.fromLTRB(
                            gutter, 0, gutter, isDesktop ? 48 : 108),
                        sliver: SliverGrid(
                          delegate: SliverChildBuilderDelegate(
                            (context, index) {
                              final ch = items[index];
                              return ChannelCard(
                                channel: ch,
                                isBangla: isBn,
                                isFavorite: _ctrl.isFavorite(ch.id),
                                compact: gridCompact,
                                onTap: () => _playOnHomeScreen(ch, items),
                                onToggleFavorite: () =>
                                    _ctrl.toggleFavorite(ch.id),
                              );
                            },
                            childCount: items.length,
                            addAutomaticKeepAlives: false,
                          ),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: crossAxisCount,
                            mainAxisSpacing: isDesktop ? 14 : 12,
                            crossAxisSpacing: isDesktop ? 14 : 12,
                            childAspectRatio: gridAspectRatio,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );

        final feedActive = _tabIndex == 0;
        final Widget mainContent = _ctrl.loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.accent))
            : Stack(
                fit: StackFit.expand,
                children: [
                  // Keep the home feed (and its inline player) mounted under
                  // the other tabs. Unmounting the player widget pauses the
                  // video surface and breaks the stream when returning Home.
                  // Inactive tabs are covered by an opaque page on top.
                  IgnorePointer(
                    ignoring: !feedActive,
                    child: ExcludeSemantics(
                      excluding: !feedActive,
                      child: feedContent,
                    ),
                  ),
                  if (!feedActive)
                    Positioned.fill(
                      child: _tabIndex == 2
                          ? _buildFavoritesOverlay(context)
                          : AppBackground(
                              child: _tabIndex == 1
                                  ? ScheduleScreen(controller: _ctrl)
                                  : SettingsScreen(controller: _ctrl),
                            ),
                    ),
                ],
              );

        return Scaffold(
          backgroundColor: AppColors.canvas,
          appBar: (_tabIndex == 1 || _tabIndex == 3)
              ? AppBar(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  scrolledUnderElevation: 0,
                  flexibleSpace: const GlassBarBackground(),
                  titleSpacing: gutter,
                  title: Text(
                    _tabIndex == 1
                        ? (isBn ? 'সময়সূচি' : 'Schedule')
                        : (isBn ? 'সেটিংস' : 'Settings'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: _ctrl.toggleLanguage,
                      child: Text(
                        isBn ? 'EN' : 'বাংলা',
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.w600),
                      ),
                    ),
                    IconButton(
                      tooltip: isBn ? 'রিফ্রেশ' : 'Sync Playlist',
                      onPressed: _ctrl.syncing
                          ? null
                          : () async {
                              final count = await _ctrl.refreshPlaylist();
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    isBn
                                        ? '$count টি চ্যানেল আপডেট হয়েছে।'
                                        : 'Synced $count channels.',
                                  ),
                                ),
                              );
                            },
                      icon: _ctrl.syncing
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.accent,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded,
                              color: Colors.white70),
                    ),
                  ],
                )
              : null,
          floatingActionButton: (_tabIndex == 0 || _tabIndex == 2)
              ? ValueListenableBuilder<bool>(
                  valueListenable: _tabIndex == 2
                      ? _showFavScrollTopNotifier
                      : _showScrollTopNotifier,
                  builder: (context, show, child) => IgnorePointer(
                    ignoring: !show,
                    child: AnimatedOpacity(
                      opacity: show ? 1 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: child,
                    ),
                  ),
                  child: FloatingActionButton.small(
                    heroTag: 'scroll-to-top',
                    tooltip: isBn ? 'উপরে যান' : 'Back to top',
                    backgroundColor: const Color(0xE6141D30),
                    foregroundColor: Colors.white,
                    elevation: 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: Colors.white.withValues(alpha: 0.18),
                      ),
                    ),
                    onPressed: _tabIndex == 2 ? _scrollFavToTop : _scrollToTop,
                    child: const Icon(Icons.keyboard_arrow_up_rounded),
                  ),
                )
              : null,
          bottomNavigationBar: GlassBarBackground(
            blur: 0,
            tint: const Color(0xE0070B14),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: 0.12),
              ),
            ),
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop ? 760 : double.infinity,
                ),
                child: NavigationBar(
                  backgroundColor: Colors.transparent,
                  surfaceTintColor: Colors.transparent,
                  elevation: 0,
                  height: 68,
                  indicatorColor: AppColors.accent.withValues(alpha: 0.24),
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (idx) {
                    if (idx != 0) _searchFocus.unfocus();
                    if (idx != 2) _favSearchFocus.unfocus();
                    setState(() => _tabIndex = idx);
                    _syncWakelock();
                  },
                  destinations: [
                    NavigationDestination(
                      icon: const Icon(Icons.home_outlined),
                      selectedIcon: const Icon(Icons.home_rounded),
                      label: isBn ? 'হোম' : 'Home',
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.schedule_outlined),
                      selectedIcon: const Icon(Icons.schedule_rounded),
                      label: isBn ? 'সময়সূচি' : 'Schedule',
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.favorite_border_rounded),
                      selectedIcon: const Icon(Icons.favorite_rounded),
                      label: isBn ? 'প্রিয়' : 'Favorites',
                    ),
                    NavigationDestination(
                      icon: const Icon(Icons.settings_outlined),
                      selectedIcon: const Icon(Icons.settings_rounded),
                      label: isBn ? 'সেটিংস' : 'Settings',
                    ),
                  ],
                ),
              ),
            ),
          ),
          body: mainContent,
        );
      },
    );
  }
}

class _InlinePlayerHeaderDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final double extent;

  _InlinePlayerHeaderDelegate({required this.child, required this.extent});

  @override
  Widget build(
      BuildContext context, double shrinkOffset, bool overlapsContent) {
    return child;
  }

  @override
  double get maxExtent => extent;

  @override
  double get minExtent => extent;

  @override
  bool shouldRebuild(covariant _InlinePlayerHeaderDelegate oldDelegate) {
    return oldDelegate.child != child;
  }
}

class _HorizontalChannelRail extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final List<Channel> channels;
  final bool isBangla;
  final bool Function(String id) isFavorite;
  final ValueChanged<Channel> onPlay;
  final ValueChanged<String> onToggleFavorite;
  final bool isDesktop;
  final double gutter;

  const _HorizontalChannelRail({
    required this.title,
    this.actionLabel,
    this.onAction,
    required this.channels,
    required this.isBangla,
    required this.isFavorite,
    required this.onPlay,
    required this.onToggleFavorite,
    this.isDesktop = false,
    this.gutter = 16,
  });

  @override
  Widget build(BuildContext context) {
    final cardWidth = isDesktop ? 130.0 : 112.0;
    final railHeight = isDesktop ? 142.0 : 122.0;
    return Padding(
      padding: EdgeInsets.only(bottom: isDesktop ? 24 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Row(
              children: [
                Container(
                  width: 3,
                  height: isDesktop ? 16 : 14,
                  decoration: BoxDecoration(
                    color: AppColors.accent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: isDesktop ? 17.5 : 15.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const Spacer(),
                if (actionLabel != null && onAction != null)
                  TextButton(
                    onPressed: onAction,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFFDA4AF),
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          actionLabel!,
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(width: 1),
                        const Icon(Icons.chevron_right_rounded, size: 16),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: railHeight,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              scrollCacheExtent: const ScrollCacheExtent.pixels(300),
              addAutomaticKeepAlives: false,
              padding: EdgeInsets.symmetric(horizontal: gutter),
              itemCount: channels.length,
              itemBuilder: (context, index) {
                final ch = channels[index];
                final gap = index < channels.length - 1
                    ? (isDesktop ? 12.0 : 10.0)
                    : 0.0;
                return VerticalScrollPassThrough(
                  child: Padding(
                    padding: EdgeInsets.only(right: gap),
                    child: SizedBox(
                      width: cardWidth,
                      child: ChannelRailCard(
                        channel: ch,
                        isBangla: isBangla,
                        isFavorite: isFavorite(ch.id),
                        onTap: () => onPlay(ch),
                        onToggleFavorite: () => onToggleFavorite(ch.id),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopHeroPanel extends StatelessWidget {
  final String title;
  final List<Channel> channels;
  final bool isBangla;
  final ValueChanged<Channel> onPlay;

  const _DesktopHeroPanel({
    required this.title,
    required this.channels,
    required this.isBangla,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      height: 255,
      borderRadius: 24,
      blur: 0,
      padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Row(
              children: [
                const Icon(Icons.play_circle_outline_rounded,
                    color: AppColors.accent, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: channels.isEmpty
                ? Center(
                    child: Text(
                      isBangla ? 'কোনো চ্যানেল নেই' : 'No channels yet',
                      style: const TextStyle(
                          color: Colors.white38, fontSize: 12.5),
                    ),
                  )
                : ListView.separated(
                    padding: EdgeInsets.zero,
                    itemCount: channels.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 2),
                    itemBuilder: (context, idx) {
                      final ch = channels[idx];
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onPlay(ch),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 4),
                          child: Row(
                            children: [
                              ChannelLogo(
                                logoUrl: ch.logo,
                                name: ch.name,
                                accentColor: ch.parsedColor,
                                size: 38,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      ch.displayName(isBangla),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 1),
                                    Text(
                                      ch.currentProgram
                                              ?.displayTitle(isBangla) ??
                                          '${ch.country} · ${ch.category.label(isBangla)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white54,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              const Icon(Icons.play_arrow_rounded,
                                  color: AppColors.accent, size: 22),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecommendedChannelTile extends StatelessWidget {
  final Channel channel;
  final bool isBangla;
  final bool isFavorite;
  final bool isSelected;
  final VoidCallback onTap;

  const _RecommendedChannelTile({
    required this.channel,
    required this.isBangla,
    required this.isFavorite,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isSelected
          ? AppColors.accent.withValues(alpha: 0.16)
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected
              ? AppColors.accent.withValues(alpha: 0.65)
              : Colors.transparent,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              ChannelLogo(
                logoUrl: channel.logo,
                name: channel.name,
                accentColor: channel.parsedColor,
                size: 36,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      channel.displayName(isBangla),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isSelected ? AppColors.accent : Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      channel.currentProgram?.displayTitle(isBangla) ??
                          channel.category.label(isBangla),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (isSelected)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    size: 16,
                    color: AppColors.accent,
                  ),
                )
              else if (isFavorite)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: Icon(
                    Icons.favorite_rounded,
                    size: 14,
                    color: AppColors.accent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
