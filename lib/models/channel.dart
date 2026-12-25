import 'package:material_ui/material_ui.dart';

enum CategoryId {
  all,
  favorites,
  news,
  entertainment,
  sports,
  movies,
  music,
  kids,
  religious,
  business,
  culture;

  String get id => name;

  String label(bool isBangla) {
    switch (this) {
      case CategoryId.all:
        return isBangla ? 'সব চ্যানেল' : 'All Channels';
      case CategoryId.favorites:
        return isBangla ? 'প্রিয়' : 'Favorites';
      case CategoryId.news:
        return isBangla ? 'সংবাদ' : 'News';
      case CategoryId.entertainment:
        return isBangla ? 'বিনোদন' : 'Entertainment';
      case CategoryId.sports:
        return isBangla ? 'খেলাধুলা' : 'Sports';
      case CategoryId.movies:
        return isBangla ? 'চলচ্চিত্র' : 'Movies';
      case CategoryId.music:
        return isBangla ? 'গান ও সঙ্গীত' : 'Music';
      case CategoryId.kids:
        return isBangla ? 'শিশু-কিশোর' : 'Kids';
      case CategoryId.religious:
        return isBangla ? 'ধর্মীয়' : 'Spiritual';
      case CategoryId.business:
        return isBangla ? 'ব্যবসা' : 'Business';
      case CategoryId.culture:
        return isBangla ? 'সংস্কৃতি' : 'Culture';
    }
  }

  IconData get icon {
    switch (this) {
      case CategoryId.all:
        return Icons.grid_view_rounded;
      case CategoryId.favorites:
        return Icons.favorite_rounded;
      case CategoryId.news:
        return Icons.newspaper_rounded;
      case CategoryId.entertainment:
        return Icons.tv_rounded;
      case CategoryId.sports:
        return Icons.sports_cricket_rounded;
      case CategoryId.movies:
        return Icons.movie_rounded;
      case CategoryId.music:
        return Icons.music_note_rounded;
      case CategoryId.kids:
        return Icons.child_care_rounded;
      case CategoryId.religious:
        return Icons.volunteer_activism_rounded;
      case CategoryId.business:
        return Icons.trending_up_rounded;
      case CategoryId.culture:
        return Icons.public_rounded;
    }
  }

  static CategoryId fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'news':
        return CategoryId.news;
      case 'entertainment':
        return CategoryId.entertainment;
      case 'sports':
        return CategoryId.sports;
      case 'movies':
        return CategoryId.movies;
      case 'music':
        return CategoryId.music;
      case 'kids':
        return CategoryId.kids;
      case 'religious':
        return CategoryId.religious;
      case 'business':
        return CategoryId.business;
      case 'culture':
        return CategoryId.culture;
      case 'favorites':
        return CategoryId.favorites;
      default:
        return CategoryId.all;
    }
  }
}

class StreamSource {
  final String id;
  final String name;
  final String type; // "hls" | "proxy" | "youtube"
  final String? url;
  final String? youtubeId;
  final String? channelId;
  final String? quality;
  final bool isPrimary;

  const StreamSource({
    required this.id,
    required this.name,
    required this.type,
    this.url,
    this.youtubeId,
    this.channelId,
    this.quality,
    this.isPrimary = false,
  });

  static String? extractYouTubeId(String? rawUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host.contains('youtu.be') && uri.pathSegments.isNotEmpty) {
      return uri.pathSegments.first;
    }
    if (host.contains('youtube.com')) {
      final v = uri.queryParameters['v'];
      if (v != null && v.isNotEmpty) return v;
      final segs = uri.pathSegments;
      final liveIdx = segs.indexOf('live');
      if (liveIdx >= 0 && liveIdx + 1 < segs.length) return segs[liveIdx + 1];
      final embedIdx = segs.indexOf('embed');
      if (embedIdx >= 0 && embedIdx + 1 < segs.length) {
        return segs[embedIdx + 1];
      }
    }
    return null;
  }

  String? get resolvedYouTubeId => (youtubeId != null && youtubeId!.isNotEmpty)
      ? youtubeId
      : extractYouTubeId(url);

  bool get isYouTube =>
      type == 'youtube' ||
      resolvedYouTubeId != null ||
      (channelId != null && channelId!.isNotEmpty);

  bool get isPlayableUrl =>
      !isYouTube &&
      url != null &&
      url!.trim().isNotEmpty &&
      (url!.startsWith('http://') || url!.startsWith('https://'));

  String? get youTubeEmbedUrl {
    final vid = resolvedYouTubeId;
    if (vid != null && vid.isNotEmpty) {
      return 'https://www.youtube.com/embed/$vid?autoplay=1&playsinline=1&rel=0&modestbranding=1';
    }
    if (channelId != null && channelId!.isNotEmpty) {
      return 'https://www.youtube.com/embed/live_stream?channel=$channelId&autoplay=1&playsinline=1&rel=0&modestbranding=1';
    }
    return null;
  }

  Uri? get youTubeUri {
    final vid = resolvedYouTubeId;
    if (vid != null && vid.isNotEmpty) {
      return Uri.parse('https://www.youtube.com/watch?v=$vid');
    }
    if (channelId != null && channelId!.isNotEmpty) {
      return Uri.parse('https://www.youtube.com/channel/$channelId/live');
    }
    if (url != null && url!.startsWith('http')) {
      return Uri.parse(url!.trim());
    }
    return null;
  }

  factory StreamSource.fromJson(Map<String, dynamic> json) {
    return StreamSource(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Live Stream').toString(),
      type: (json['type'] ?? 'hls').toString(),
      url: json['url']?.toString(),
      youtubeId: json['youtubeId']?.toString(),
      channelId: json['channelId']?.toString(),
      quality: json['quality']?.toString(),
      isPrimary: json['isPrimary'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type,
        'url': url,
        'youtubeId': youtubeId,
        'channelId': channelId,
        'quality': quality,
        'isPrimary': isPrimary,
      };
}

class EpgProgram {
  final String title;
  final String titleEn;
  final String startTime;
  final String endTime;
  final String? description;
  final String? descriptionEn;

  const EpgProgram({
    required this.title,
    required this.titleEn,
    required this.startTime,
    required this.endTime,
    this.description,
    this.descriptionEn,
  });

  String displayTitle(bool isBangla) => isBangla && title.isNotEmpty
      ? title
      : (titleEn.isNotEmpty ? titleEn : title);

  String displayDescription(bool isBangla) =>
      isBangla && (description?.isNotEmpty ?? false)
          ? description!
          : (descriptionEn ?? description ?? '');

  factory EpgProgram.fromJson(Map<String, dynamic> json) {
    return EpgProgram(
      title: (json['title'] ?? '').toString(),
      titleEn: (json['titleEn'] ?? json['title'] ?? '').toString(),
      startTime: (json['startTime'] ?? '00:00').toString(),
      endTime: (json['endTime'] ?? '23:59').toString(),
      description: json['description']?.toString(),
      descriptionEn: json['descriptionEn']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'title': title,
        'titleEn': titleEn,
        'startTime': startTime,
        'endTime': endTime,
        'description': description,
        'descriptionEn': descriptionEn,
      };
}

class Channel {
  final String id;
  final String name;
  final String nameBn;
  final CategoryId category;
  final String country;
  final String logo;
  final String description;
  final String descriptionBn;
  final String badge;
  final String themeColor;
  final String defaultSourceId;
  final List<StreamSource> sources;
  final List<EpgProgram> epg;
  final List<String> tags;
  final bool isCustom;

  const Channel({
    required this.id,
    required this.name,
    required this.nameBn,
    required this.category,
    required this.country,
    required this.logo,
    required this.description,
    required this.descriptionBn,
    this.badge = '',
    this.themeColor = '#F43F5E',
    required this.defaultSourceId,
    required this.sources,
    this.epg = const [],
    this.tags = const [],
    this.isCustom = false,
  });

  String displayName(bool isBangla) =>
      isBangla && nameBn.isNotEmpty ? nameBn : name;

  String displayDescription(bool isBangla) =>
      isBangla && descriptionBn.isNotEmpty ? descriptionBn : description;

  Color get parsedColor {
    final cleaned = themeColor.replaceFirst('#', '');
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return const Color(0xFFF43F5E);
  }

  /// Resolves the currently airing EPG program using BD (UTC+6) or IN (UTC+5:30) time.
  EpgProgram? get currentProgram {
    if (epg.isEmpty) return null;
    final utcNow = DateTime.now().toUtc();
    final offset = country.toUpperCase() == 'IN'
        ? const Duration(hours: 5, minutes: 30)
        : const Duration(hours: 6);
    final local = utcNow.add(offset);
    final currentMinutes = local.hour * 60 + local.minute;

    for (final show in epg) {
      final start = _parseMinutes(show.startTime);
      final rawEnd = _parseMinutes(show.endTime);
      if (start == null || rawEnd == null) continue;
      final end = rawEnd <= start ? rawEnd + 1440 : rawEnd;
      final check = currentMinutes < start && end > 1440
          ? currentMinutes + 1440
          : currentMinutes;
      if (check >= start && check < end) return show;
    }
    return epg.first;
  }

  static int? _parseMinutes(String time) {
    final parts = time.split(':');
    if (parts.length != 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null || h > 23 || m > 59) return null;
    return h * 60 + m;
  }

  List<StreamSource> get playableSources {
    final list = sources.where((s) => s.isPlayableUrl).toList();
    list.sort((a, b) {
      if (a.id == defaultSourceId) return -1;
      if (b.id == defaultSourceId) return 1;
      if (a.isPrimary != b.isPrimary) return a.isPrimary ? -1 : 1;
      return 0;
    });
    return list;
  }

  factory Channel.fromJson(Map<String, dynamic> json) {
    final rawSources = (json['sources'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(StreamSource.fromJson)
        .toList();
    final rawEpg = (json['epg'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(EpgProgram.fromJson)
        .toList();
    return Channel(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? 'Live Channel').toString(),
      nameBn: (json['nameBn'] ?? json['name'] ?? '').toString(),
      category: CategoryId.fromString(json['category']?.toString()),
      country: (json['country'] ?? 'BD').toString(),
      logo: (json['logo'] ?? '').toString(),
      description: (json['description'] ?? '').toString(),
      descriptionBn: (json['descriptionBn'] ?? '').toString(),
      badge: (json['badge'] ?? '').toString(),
      themeColor: (json['themeColor'] ?? '#F43F5E').toString(),
      defaultSourceId: (json['defaultSourceId'] ??
              (rawSources.isNotEmpty ? rawSources.first.id : ''))
          .toString(),
      sources: rawSources,
      epg: rawEpg,
      tags: (json['tags'] as List<dynamic>? ?? [])
          .map((e) => e.toString())
          .toList(),
      isCustom: json['isCustom'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'nameBn': nameBn,
        'category': category.id,
        'country': country,
        'logo': logo,
        'description': description,
        'descriptionBn': descriptionBn,
        'badge': badge,
        'themeColor': themeColor,
        'defaultSourceId': defaultSourceId,
        'sources': sources.map((s) => s.toJson()).toList(),
        'epg': epg.map((e) => e.toJson()).toList(),
        'tags': tags,
        'isCustom': isCustom,
      };
}
