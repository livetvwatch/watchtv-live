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
  static const String roserhariApiUrl = 'https://tv.roserhari.com/api/channels';
  static const String scnbdPlaylistUrl =
      'https://raw.githubusercontent.com/sonycity007-max/scnbd-tv-playlist/refs/heads/main/active_channels.m3u';

  static const String cacheKey = 'watchtv_bdix_cache_v3';
  static const String cacheTimeKey = 'watchtv_bdix_cache_time_v3';
  static const String cacheEtagKey = 'watchtv_bdix_etag_v3';

  static const List<String> _excludedKeywords = [
    'madani',
    'peacetv',
    'azantv',
    'islamictv',
    'medinalive',
    'alsunnahalnabawiyah',
  ];

  /// Maps Roserhari category names to application CategoryId
  static CategoryId _mapCategory(String cat) {
    switch (cat.toLowerCase()) {
      case 'sports':
        return CategoryId.sports;
      case 'news':
        return CategoryId.news;
      case 'movies':
        return CategoryId.movies;
      case 'kids':
        return CategoryId.kids;
      case 'music':
        return CategoryId.music;
      case 'documentary':
        return CategoryId.culture;
      case 'religious':
        return CategoryId.religious;
      case 'bangla':
      case 'entertainment':
      default:
        return CategoryId.entertainment;
    }
  }

  /// Loads curated offline channels shipped in assets/channels.json off the UI thread.
  Future<List<Channel>> loadCuratedChannels() async {
    final raw = await rootBundle.loadString('assets/channels.json');
    return compute(_decodeChannelsJson, raw);
  }

  /// Fetches live signed channel streams from Roserhari TV API.
  Future<List<Channel>> _fetchRoserhariChannels() async {
    try {
      final response = await http
          .get(
            Uri.parse(roserhariApiUrl),
            headers: {'User-Agent': 'Mozilla/5.0'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final List<dynamic> list = jsonDecode(response.body);
        final result = <Channel>[];
        for (final item in list) {
          if (item is! Map<String, dynamic>) continue;
          final rawId = (item['id'] ?? '').toString();
          final rawName = (item['name'] ?? '').toString();
          final url = (item['url'] ?? '').toString().trim();
          final rawCat = (item['category'] ?? '').toString();
          final rawLogo = (item['logo'] ?? '').toString();

          if (url.isEmpty || !url.startsWith('http')) continue;

          final cleanName = rawName
              .replaceAll('.', ' ')
              .replaceAll('_', ' ')
              .replaceAll(RegExp(r'\b(HD|SD|FHD|3D|4K|8K)\b', caseSensitive: false), '')
              .replaceAll(RegExp(r'\s+'), ' ')
              .trim();
          final displayName = cleanName.isEmpty ? rawName : cleanName;

          final srcId = 'rh-${rawId.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '-')}';
          final source = StreamSource(
            id: srcId,
            name: 'Roserhari HD Stream (HLS)',
            type: 'hls',
            url: url,
            quality: 'HD',
            isPrimary: true,
          );

          final logoUrl = rawLogo.startsWith('http')
              ? rawLogo
              : (rawLogo.isNotEmpty ? 'https://tv.roserhari.com$rawLogo' : '');

          result.add(
            Channel(
              id: srcId,
              name: displayName,
              nameBn: displayName,
              category: _mapCategory(rawCat),
              country: rawCat == 'Bangla' || rawCat == 'News' ? 'BD' : 'INT',
              logo: logoUrl,
              description: '$displayName Live HD broadcast from Roserhari TV.',
              descriptionBn: '$displayName লাইভ এইচডি সম্প্রচার (Roserhari TV)।',
              badge: 'LIVE',
              themeColor: '#7C6FFF',
              defaultSourceId: srcId,
              sources: [source],
              tags: ['roserhari', 'live', rawId.toLowerCase()],
            ),
          );
        }
        return result;
      }
    } catch (_) {
      // Fallback silently if Roserhari API is unreachable.
    }
    return [];
  }

  /// Fetches a fresh live signed session URL for a Roserhari stream source.
  Future<String?> fetchFreshRoserhariUrl(String sourceUrl) async {
    if (!sourceUrl.contains('tv.roserhari.com')) return null;
    try {
      final response = await http
          .get(
            Uri.parse(roserhariApiUrl),
            headers: {'User-Agent': 'Mozilla/5.0'},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode == 200 && response.body.isNotEmpty) {
        final List<dynamic> list = jsonDecode(response.body);
        final parts = sourceUrl.split('/');
        if (parts.length >= 4) {
          final rawId = parts[3];
          for (final item in list) {
            if (item is Map<String, dynamic> && item['id'] == rawId) {
              final freshUrl = (item['url'] ?? '').toString().trim();
              if (freshUrl.isNotEmpty && freshUrl.startsWith('http')) {
                return freshUrl;
              }
            }
          }
        }
      }
    } catch (_) {}
    return null;
  }

  /// Syncs online playlist sources from BDIX GitHub M3U, Roserhari TV API, and SCNBD M3U.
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

    var result = curated;

    // Fetch live Roserhari channels
    final roserhariChannels = await _fetchRoserhariChannels();
    if (roserhariChannels.isNotEmpty) {
      result = _mergeM3uChannels(result, roserhariChannels);
    }

    // Fetch live SCNBD channels
    try {
      final scnbdResponse = await http
          .get(Uri.parse(scnbdPlaylistUrl))
          .timeout(const Duration(seconds: 10));
      if (scnbdResponse.statusCode == 200 && scnbdResponse.body.isNotEmpty) {
        final parsedScnbd = await compute(_parseM3uIsolate, scnbdResponse.body);
        result = _mergeM3uChannels(result, parsedScnbd);
      }
    } catch (_) {}

    // Merge BDIX M3U playlist if available
    if (rawM3u != null && rawM3u.isNotEmpty) {
      try {
        final parsedChannels = await compute(_parseM3uIsolate, rawM3u);
        result = _mergeM3uChannels(result, parsedChannels);
      } catch (_) {}
    }

    return result;
  }

  List<Channel> _mergeM3uChannels(
    List<Channel> curated,
    List<Channel> remoteChannels,
  ) {
    final existingIds = curated.map((c) => c.id).toSet();
    final existingNames = curated.map((c) => _identity(c.name)).toSet();
    final merged = List<Channel>.from(curated);

    for (final ch in remoteChannels) {
      final identity = _identity(ch.name);
      if (_excludedKeywords.any(identity.contains)) continue;

      final validSources = ch.sources.where((s) {
        final u = s.url?.trim() ?? '';
        if (u.isEmpty || !u.startsWith('http')) return false;
        if (u.contains('app24.jagobd.com.bd')) return false;
        return true;
      }).toList();

      if (validSources.isEmpty) continue;

      if (existingNames.contains(identity)) {
        final idx = merged.indexWhere((c) => _identity(c.name) == identity);
        if (idx != -1) {
          final existingChannel = merged[idx];
          final existingUrls = existingChannel.sources.map((s) => s.url?.trim()).toSet();
          final updatedSources = List<StreamSource>.from(existingChannel.sources);
          bool hasChanges = false;

          for (final src in validSources) {
            final u = src.url?.trim();
            if (u != null) {
              final existingSrcIdx = updatedSources.indexWhere((s) => s.id == src.id || (s.url != null && s.url!.trim() == u));
              if (existingSrcIdx != -1) {
                // Update URL for existing source ID if it changed
                if (updatedSources[existingSrcIdx].url != u) {
                  final oldSrc = updatedSources[existingSrcIdx];
                  updatedSources[existingSrcIdx] = StreamSource(
                    id: oldSrc.id,
                    name: oldSrc.name,
                    type: oldSrc.type,
                    url: u,
                    quality: oldSrc.quality,
                    isPrimary: oldSrc.isPrimary,
                  );
                  hasChanges = true;
                }
              } else if (!existingUrls.contains(u)) {
                updatedSources.add(src);
                existingUrls.add(u);
                hasChanges = true;
              }
            }
          }

          if (hasChanges) {
            final defaultValid = updatedSources.any((s) => s.id == existingChannel.defaultSourceId && s.isPlayableUrl);
            final String defaultId = defaultValid
                ? existingChannel.defaultSourceId
                : updatedSources.firstWhere((s) => s.isPlayableUrl, orElse: () => updatedSources.first).id;

            merged[idx] = Channel(
              id: existingChannel.id,
              name: existingChannel.name,
              nameBn: existingChannel.nameBn,
              category: existingChannel.category,
              country: existingChannel.country,
              logo: existingChannel.logo.isNotEmpty ? existingChannel.logo : ch.logo,
              description: existingChannel.description,
              descriptionBn: existingChannel.descriptionBn,
              badge: existingChannel.badge,
              themeColor: existingChannel.themeColor,
              defaultSourceId: defaultId,
              sources: updatedSources,
              epg: existingChannel.epg,
              tags: existingChannel.tags,
            );
          }
        }
        continue;
      }

      existingNames.add(identity);

      final rawIdentity = _norm(ch.name);
      var id = ch.id.startsWith('rh-')
          ? ch.id
          : (ch.id.startsWith('scn-') ? ch.id : 'bdix-${rawIdentity.isEmpty ? 'ch' : rawIdentity}');
      var suffix = 2;
      while (existingIds.contains(id)) {
        id = 'm-$rawIdentity-$suffix';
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
          badge: ch.badge,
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

  static String _identity(String value) => _norm(value).replaceAll(
        RegExp(r'(?:4k|8k|uhd|fhd|hd|sd|hq|hevc|h265)+$'),
        '',
      );
}
