import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:http/http.dart' as http;
import '../models/channel.dart';
import '../services/channel_repository.dart';
import '../services/m3u_parser.dart';
import '../services/prefs_service.dart';

enum AspectMode {
  fit,
  fill,
  ratio16x9,
  ratio4x3;

  String label(bool isBangla) {
    switch (this) {
      case AspectMode.fit:
        return isBangla ? 'ফিট' : 'Fit';
      case AspectMode.fill:
        return isBangla ? 'ফুল স্ক্রিন' : 'Fill';
      case AspectMode.ratio16x9:
        return '16:9';
      case AspectMode.ratio4x3:
        return '4:3';
    }
  }

  static AspectMode fromString(String? value) {
    return AspectMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AspectMode.fit,
    );
  }
}

class AppController extends ChangeNotifier {
  final ChannelRepository _repo = ChannelRepository();
  final PrefsService _prefs = PrefsService();

  ChannelRepository get repo => _repo;

  List<Channel> _channels = [];
  List<Channel> _customChannels = [];
  Set<String> _favorites = {};
  List<String> _recentIds = [];

  List<Channel>? _cachedAllChannels;
  List<String>? _cachedCountries;
  List<Channel>? _cachedFeatured;
  List<Channel>? _cachedRecent;

  void _invalidateCatalog() {
    _cachedAllChannels = null;
    _cachedCountries = null;
    _cachedFeatured = null;
    _cachedRecent = null;
  }

  void _invalidateRecent() {
    _cachedRecent = null;
  }

  bool _isBangla = false;
  bool _autoFailover = true;
  bool _useListView = false;
  AspectMode _defaultAspect = AspectMode.fit;

  bool _loading = true;
  bool _syncing = false;
  String? _lastError;
  DateTime? _lastSyncedAt;
  final Completer<void> _bootstrapCompleter = Completer<void>();

  Future<void> get bootstrapReady => _bootstrapCompleter.future;

  List<Channel> get channels => _channels;
  List<Channel> get customChannels => _customChannels;
  List<Channel> get allChannels {
    final cached = _cachedAllChannels;
    if (cached != null) return cached;
    final merged = [..._customChannels, ..._channels];
    const priorityIds = ['zeebangla', 'starjalsha'];
    final pinned = <Channel>[];
    for (final id in priorityIds) {
      final matches = merged.where((c) => c.id == id);
      if (matches.isNotEmpty) pinned.add(matches.first);
    }
    final pinnedIds = pinned.map((c) => c.id).toSet();
    final result = List<Channel>.unmodifiable([
      ...pinned,
      ...merged.where((c) => !pinnedIds.contains(c.id)),
    ]);
    _cachedAllChannels = result;
    return result;
  }

  Set<String> get favorites => _favorites;
  List<String> get recentIds => _recentIds;

  bool get isBangla => _isBangla;
  bool get autoFailover => _autoFailover;
  bool get useListView => _useListView;
  AspectMode get defaultAspect => _defaultAspect;

  bool get loading => _loading;
  bool get syncing => _syncing;
  String? get lastError => _lastError;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  List<Channel> get favoriteChannels =>
      allChannels.where((ch) => _favorites.contains(ch.id)).toList();

  List<Channel> get recentChannels {
    final cached = _cachedRecent;
    if (cached != null) return cached;
    final map = {for (final ch in allChannels) ch.id: ch};
    final result = List<Channel>.unmodifiable(
      _recentIds.map((id) => map[id]).whereType<Channel>(),
    );
    _cachedRecent = result;
    return result;
  }

  Channel? get defaultStartupChannel {
    // First check if zeebangla is available in all channels (it's a priority channel)
    final zb = _channels.where((c) => c.id == 'zeebangla').toList();
    if (zb.isNotEmpty) {
      // Return zeebangla if it has playable sources, otherwise check if any curated channel does
      final zbPlayable = zb.where((c) => c.playableSources.isNotEmpty).toList();
      if (zbPlayable.isNotEmpty) return zbPlayable.first;
      // zeebangla exists but has no playable sources; check if any other channel has playable sources
      final curated = _channels.where((ch) => ch.playableSources.isNotEmpty).toList();
      if (curated.isNotEmpty) return curated.first;
      return allChannels.isNotEmpty ? allChannels.first : null;
    }
    // zeebangla not found in channels; use original logic
    final curated =
        _channels.where((ch) => ch.playableSources.isNotEmpty).toList();
    if (curated.isEmpty) {
      return allChannels.isNotEmpty ? allChannels.first : null;
    }
    return curated.first;
  }

  List<Channel> get featuredChannels {
    final cached = _cachedFeatured;
    if (cached != null) return cached;
    final curated =
        _channels.where((ch) => ch.playableSources.isNotEmpty).toList();
    final preferredIds = [
      'zeebangla',
      'starjalsha',
      'tsports',
      'gazitv',
      'jamuna',
      'somoy'
    ];
    final picks = <Channel>[];
    for (final id in preferredIds) {
      final found = curated.where((c) => c.id == id);
      if (found.isNotEmpty) picks.add(found.first);
    }
    if (picks.length < 5) {
      for (final ch in curated) {
        if (!picks.any((p) => p.id == ch.id)) {
          picks.add(ch);
          if (picks.length >= 6) break;
        }
      }
    }
    final result = List<Channel>.unmodifiable(picks);
    _cachedFeatured = result;
    return result;
  }

  List<String> get availableCountries {
    final cached = _cachedCountries;
    if (cached != null) return cached;
    final counts = <String, int>{};
    for (final ch in allChannels) {
      final code = ch.country.trim().toUpperCase();
      if (code.isNotEmpty) counts[code] = (counts[code] ?? 0) + 1;
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final result = List<String>.unmodifiable(
      ['ALL', ...sorted.take(8).map((e) => e.key)],
    );
    _cachedCountries = result;
    return result;
  }

  Future<void> bootstrap() async {
    _loading = true;
    notifyListeners();

    final curated = await _repo.loadCuratedChannels();
    _customChannels = await _prefs.loadCustomChannels();
    _favorites = await _prefs.loadFavorites();
    _recentIds = await _prefs.loadRecent();
    _isBangla = await _prefs.loadIsBangla();
    _autoFailover = await _prefs.loadAutoFailover();
    _useListView = await _prefs.loadUseListView();
    _defaultAspect = AspectMode.fromString(await _prefs.loadDefaultAspect());
    _channels = curated;
    _invalidateCatalog();
    _loading = false;
    _syncing = true;
    if (!_bootstrapCompleter.isCompleted) {
      _bootstrapCompleter.complete();
    }
    notifyListeners();

    await _syncInternal(curated, forceRefresh: false);
  }

  Future<int> refreshPlaylist() async {
    _syncing = true;
    _lastError = null;
    notifyListeners();
    final curated = await _repo.loadCuratedChannels();
    return _syncInternal(curated, forceRefresh: true);
  }

  Future<int> _syncInternal(List<Channel> curated,
      {required bool forceRefresh}) async {
    try {
      final merged = await _repo.syncWithGitHubPlaylist(
        curated,
        forceRefresh: forceRefresh,
      );
      _channels = merged;
      _invalidateCatalog();
      _lastSyncedAt = DateTime.now();
      _syncing = false;
      notifyListeners();
      return merged.length;
    } catch (_) {
      _lastError = _isBangla
          ? 'প্লেলিস্ট সিঙ্ক করা যায়নি। অফলাইন চ্যানেল দেখানো হচ্ছে।'
          : 'Could not sync playlist. Showing offline channels.';
      _syncing = false;
      notifyListeners();
      return _channels.length;
    }
  }

  bool isFavorite(String id) => _favorites.contains(id);

  void toggleFavorite(String id) {
    final next = Set<String>.from(_favorites);
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    _favorites = next;
    _prefs.saveFavorites(next);
    notifyListeners();
  }

  void markWatched(String id) {
    _recentIds =
        [id, ..._recentIds.where((item) => item != id)].take(25).toList();
    _invalidateRecent();
    _prefs.saveRecent(_recentIds);
    notifyListeners();
  }

  void toggleLanguage() {
    _isBangla = !_isBangla;
    _prefs.saveIsBangla(_isBangla);
    notifyListeners();
  }

  void setBangla(bool value) {
    if (_isBangla == value) return;
    _isBangla = value;
    _prefs.saveIsBangla(value);
    notifyListeners();
  }

  void setAutoFailover(bool value) {
    _autoFailover = value;
    _prefs.saveAutoFailover(value);
    notifyListeners();
  }

  void toggleListView() {
    _useListView = !_useListView;
    _prefs.saveUseListView(_useListView);
    notifyListeners();
  }

  void setDefaultAspect(AspectMode mode) {
    _defaultAspect = mode;
    _prefs.saveDefaultAspect(mode.name);
    notifyListeners();
  }

  void addCustomChannel(Channel channel) {
    _customChannels = [channel, ..._customChannels];
    _invalidateCatalog();
    _prefs.saveCustomChannels(_customChannels);
    notifyListeners();
  }

  void removeCustomChannel(String id) {
    _customChannels = _customChannels.where((ch) => ch.id != id).toList();
    _invalidateCatalog();
    _favorites.remove(id);
    _recentIds.remove(id);
    _prefs.saveCustomChannels(_customChannels);
    _prefs.saveFavorites(_favorites);
    _prefs.saveRecent(_recentIds);
    notifyListeners();
  }

  void clearCustomChannels() {
    final customIds = _customChannels.map((c) => c.id).toSet();
    _customChannels = [];
    _invalidateCatalog();
    _favorites.removeAll(customIds);
    _recentIds.removeWhere(customIds.contains);
    _prefs.saveCustomChannels([]);
    _prefs.saveFavorites(_favorites);
    _prefs.saveRecent(_recentIds);
    notifyListeners();
  }

  void clearRecent() {
    _recentIds = [];
    _invalidateRecent();
    _prefs.saveRecent([]);
    notifyListeners();
  }

  void clearFavorites() {
    _favorites = {};
    _prefs.saveFavorites({});
    notifyListeners();
  }

  Future<void> clearPlaylistCache() async {
    await _prefs.clearPlaylistCache();
    await refreshPlaylist();
  }

  VoidCallback? _homePauseHandler;
  VoidCallback? _homeResumeHandler;

  /// Lets the home screen expose its inline player so pushed routes (such as
  /// the full player opened from Guide) can pause/resume home playback.
  void registerHomePlayback({
    required VoidCallback onPause,
    required VoidCallback onResume,
  }) {
    _homePauseHandler = onPause;
    _homeResumeHandler = onResume;
  }

  void unregisterHomePlayback() {
    _homePauseHandler = null;
    _homeResumeHandler = null;
  }

  void pauseHomeVideo() {
    _homePauseHandler?.call();
  }

  void resumeHomeVideo() {
    _homeResumeHandler?.call();
    notifyListeners();
  }

  /// Downloads and parses a remote M3U/M3U8 IPTV playlist URL, merging valid entries locally.
  Future<int> importM3uFromUrl(String url, {String? groupPrefix}) async {
    final uri = Uri.parse(url.trim());
    final res = await http.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200 || res.body.isEmpty) {
      throw Exception('Server returned ${res.statusCode}');
    }
    return importM3uContent(res.body, groupPrefix: groupPrefix);
  }

  int importM3uContent(String rawM3u, {String? groupPrefix}) {
    final parsed = M3uParser.parse(rawM3u, groupPrefix: groupPrefix);
    if (parsed.isEmpty) return 0;

    final existingUrls = {
      for (final ch in _customChannels)
        for (final s in ch.sources)
          if (s.url != null) s.url!.trim(),
    };

    final fresh = parsed.where((ch) {
      final url = ch.sources.firstOrNull?.url?.trim();
      return url != null && !existingUrls.contains(url);
    }).toList();

    if (fresh.isNotEmpty) {
      _customChannels = [...fresh, ..._customChannels];
      _invalidateCatalog();
      _prefs.saveCustomChannels(_customChannels);
      notifyListeners();
    }
    return fresh.length;
  }
}
