import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

import 'package:watchtv_live/controllers/app_controller.dart';
import 'package:watchtv_live/screens/home_screen.dart';

class _FakeVideoPlayerPlatform extends VideoPlayerPlatform {
  int _nextId = 1;
  final Map<int, StreamController<VideoEvent>> _events = {};
  final List<String> calls = [];

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async {
    calls.add('create:${options.dataSource.uri}');
    final id = _nextId++;
    final ctrl = StreamController<VideoEvent>();
    _events[id] = ctrl;
    Future<void>.microtask(() {
      ctrl.add(VideoEvent(
        eventType: VideoEventType.initialized,
        duration: const Duration(hours: 2),
        size: const Size(1280, 720),
      ));
    });
    return id;
  }

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => _events[playerId]!.stream;

  @override
  Future<void> dispose(int playerId) async {
    calls.add('dispose:$playerId');
    await _events[playerId]?.close();
  }

  @override
  Future<void> play(int playerId) async => calls.add('play:$playerId');

  @override
  Future<void> pause(int playerId) async => calls.add('pause:$playerId');

  @override
  Future<void> setLooping(int playerId, bool looping) async {}

  @override
  Future<void> setVolume(int playerId, double volume) async {}

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> seekTo(int playerId, Duration position) async {}

  @override
  Future<Duration> getPosition(int playerId) async =>
      const Duration(seconds: 1);

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async {}

  @override
  Future<void> setAllowBackgroundPlayback(bool allowBackgroundPlayback) async {}

  @override
  Future<void> setWebOptions(
      int playerId, VideoPlayerWebOptions options) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) =>
      const SizedBox.expand();
}

void main() {
  testWidgets('switching bottom tabs keeps the home player mounted',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final platform = _FakeVideoPlayerPlatform();
    VideoPlayerPlatform.instance = platform;

    final controller = AppController();
    await tester.runAsync(() => controller.bootstrap());

    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: HomeScreen(controller: controller),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 200));

    expect(platform.calls.where((c) => c.startsWith('create:')), hasLength(1));
    expect(find.byType(VideoPlayer), findsOneWidget);

    for (final tab in ['Schedule', 'Favorites', 'Settings', 'Home']) {
      await tester.tap(find.text(tab).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(platform.calls.where((c) => c.startsWith('dispose:')), isEmpty,
          reason: 'leaving to $tab must not dispose the home player');
      expect(find.byType(VideoPlayer), findsOneWidget,
          reason: 'home player widget must stay mounted on $tab');
      expect(platform.calls.where((c) => c.startsWith('create:')), hasLength(1),
          reason: 'home player must not be recreated on $tab');
    }

    expect(platform.calls.any((c) => c.startsWith('play:')), isTrue);
    expect(find.textContaining('Failed'), findsNothing);

    // Pausing and resuming must not trigger a reconnect/failover loop.
    await tester.tap(find.byIcon(Icons.pause_circle_filled_rounded));
    await tester.pump();
    expect(platform.calls.any((c) => c.startsWith('pause:')), isTrue);

    await tester.tap(find.byIcon(Icons.play_circle_filled_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(platform.calls.where((c) => c.startsWith('create:')), hasLength(1));
    expect(platform.calls.where((c) => c.startsWith('dispose:')), isEmpty);
    expect(find.textContaining('Failed'), findsNothing);
    expect(find.textContaining('Stream stopped'), findsNothing);

    // Tapping directly on the player surface must toggle playback.
    final pausesBefore =
        platform.calls.where((c) => c.startsWith('pause:')).length;
    await tester.tap(find.byType(VideoPlayer), warnIfMissed: false);
    await tester.pump();
    expect(
      platform.calls.where((c) => c.startsWith('pause:')).length,
      greaterThan(pausesBefore),
    );
    final playsBefore =
        platform.calls.where((c) => c.startsWith('play:')).length;
    await tester.tap(find.byType(VideoPlayer), warnIfMissed: false);
    await tester.pump();
    expect(
      platform.calls.where((c) => c.startsWith('play:')).length,
      greaterThan(playsBefore),
    );

    await tester.pumpWidget(const SizedBox());
    controller.dispose();
  });
}
