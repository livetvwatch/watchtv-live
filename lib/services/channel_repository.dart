import 'dart:convert';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/channel.dart';
import 'm3u_parser.dart';

List<Channel> _decodeChannelsJson(String raw) {
  final decoded = jsonDecode(raw) as List<dynamic>;
  return decoded
      .whereType<Map<String, dynamic>>()
      .map(Channel.fromJson)
      .toList();
}

List<Channel> _parseM3uIsolate(String raw) => M3uParser.parse(raw);

class ChannelRepository {
  static const String bdixPlaylistUrl =
      'https://raw.githubusercontent.com/saeidrahmanbd/BDIX-IPTV/main/IPTV-Playlist.m3u';
  static const String cacheKey = 'watchtv_bdix_cache_v3';
  static const String cacheTimeKey = 'watchtv_bdix_cache_time_v3';
  static const String cacheEtagKey = 'watchtv_bdix_etag_v3';

// Reference from PrefsService.clearPlaylistCache() instead of stale *_v1 keys.

  static const List<String> _excludedKeywords = [
    'madani',
    'peacetv',
    'azantv',
    'islamictv',
    'medinalive',
    'alsunnahalnabawiyah',
  ];

  /// Loads curated offline channels shipped in assets/channels.json off the UI thread.
  Future<List<Channel>> loadCuratedChannels() async {
    final raw = await rootBundle.loadString('assets/channels.json');
    return compute(_decodeChannelsJson, raw);
  }

  /// Syncs the extended BDIX IPTV M3U playlist using stale-while-revalidate
  /// caching + ETag conditional requests, filters broken links, and merges cleanly.
  Future<List<Channel>> syncWithGitHubPlaylist(
    List<Channel> curated, {
    bool forceRefresh = false,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    String? rawM3u = prefs.getString(cacheKey);

    final lastSyncMs = prefs.getInt(cacheTimeKey) ?? 0;
    final age = DateTime.now().millisecondsSinceEpoch - lastSyncMs;
    const sixHoursMs = 6 * 60 * 60 * 1000;

    final shouldFetch =
        forceRefresh || rawM3u == null || rawM3u.isEmpty || age >= sixHoursMs;

    if (shouldFetch) {
      try {
        final cachedEtag = forceRefresh ? null : prefs.getString(cacheEtagKey);
        final response = await http
            .get(
              Uri.parse(bdixPlaylistUrl),
              headers: cachedEtag != null && cachedEtag.isNotEmpty
                  ? {'If-None-Match': cachedEtag}
                  : const {},
            )
            .timeout(const Duration(seconds: 12));
        if (response.statusCode == 304) {
          await prefs.setInt(
            cacheTimeKey,
            DateTime.now().millisecondsSinceEpoch,
          );
        } else if (response.statusCode == 200 && response.body.isNotEmpty) {
          rawM3u = response.body;
          await prefs.setString(cacheKey, rawM3u);
          final newEtag = response.headers['etag'];
          if (newEtag != null && newEtag.isNotEmpty) {
            await prefs.setString(cacheEtagKey, newEtag);
          }
          await prefs.setInt(
            cacheTimeKey,
            DateTime.now().millisecondsSinceEpoch,
          );
        }
      } catch (_) {
        // Fall back to cached copy if offline.
      }
    }

    if (rawM3u == null || rawM3u.isEmpty) {
      return curated;
    }

    try {
      final parsedChannels = await compute(_parseM3uIsolate, rawM3u);
      return _mergeM3uChannels(curated, parsedChannels);
    } catch (_) {
      return curated;
    }
  }

  List<Channel> _mergeM3uChannels(
    List<Channel> curated,
    List<Channel> m3uChannels,
  ) {
    final existingIds = curated.map((c) => c.id).toSet();
    final existingNames = curated.map((c) => _identity(c.name)).toSet();
    final merged = List<Channel>.from(curated);

    for (final ch in m3uChannels) {
      final identity = _identity(ch.name);
      if (_excludedKeywords.any(identity.contains)) continue;
      if (existingNames.contains(identity)) continue;

      // Filter out broken/expired JagoBD proxy links or invalid URLs
      final validSources = ch.sources.where((s) {
        final u = s.url?.trim() ?? '';
        if (u.isEmpty || !u.startsWith('http')) return false;
        // JagoBD links with token paths are usually broken/expired
        if (u.contains('app24.jagobd.com.bd')) return false;
        return true;
      }).toList();

      if (validSources.isEmpty) continue; // Skip channels with no working sources

      existingNames.add(identity);

      final rawIdentity = _norm(ch.name);
      var id = 'bdix-${rawIdentity.isEmpty ? 'ch' : rawIdentity}';
      var suffix = 2;
      while (existingIds.contains(id)) {
        id = 'bdix-$rawIdentity-$suffix';
        suffix++;
      }
      existingIds.add(id);

      merged.add(
        Channel(
          id: id,
          name: ch.name,
          nameBn: ch.nameBn,
          category: ch.category,
          country: ch.country,
          logo: ch.logo,
          description: ch.description,
          descriptionBn: ch.descriptionBn,
          themeColor: ch.themeColor,
          defaultSourceId: validSources.first.id,
          sources: validSources,
          tags: ch.tags,
        ),
      );
    }

    return merged;
  }

  static String _norm(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Normalized identity that ignores quality suffixes so entries like
  /// "Sony Sports Ten 1 HD" and "Sony Sports Ten 1" are treated as the same
  /// channel when merging remote playlist entries.
  static String _identity(String value) => _norm(value).replaceAll(
        RegExp(r'(?:4k|8k|uhd|fhd|hd|sd|hq|hevc|h265)+$'),
        '',
      );
}
