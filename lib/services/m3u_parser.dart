import '../models/channel.dart';

/// Lightweight M3U / M3U8 playlist parser supporting #EXTINF metadata,
/// tvg-logo, tvg-country, and group-title attributes.
class M3uParser {
  static final RegExp _extinfAttr = RegExp(r'([a-zA-Z0-9_-]+)="([^"]*)"');

  static List<Channel> parse(String content, {String? groupPrefix}) {
    final lines = content.split(RegExp(r'\r?\n'));
    final results = <Channel>[];
    final seenUrls = <String>{};

    String? pendingName;
    String pendingGroup =
        groupPrefix?.trim().isNotEmpty == true ? groupPrefix!.trim() : 'Custom';
    String pendingLogo = '';
    String pendingCountry = 'LIVE';

    var index = 0;
    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      if (line.startsWith('#EXTINF:')) {
        final attrs = <String, String>{};
        for (final match in _extinfAttr.allMatches(line)) {
          final key = match.group(1)?.toLowerCase();
          final value = match.group(2)?.trim() ?? '';
          if (key != null) attrs[key] = value;
        }

        final commaIdx = line.lastIndexOf(',');
        pendingName = commaIdx >= 0 ? line.substring(commaIdx + 1).trim() : '';
        if (pendingName.isEmpty) {
          pendingName = attrs['tvg-name'] ?? 'Live Channel';
        }
        pendingGroup = attrs['group-title']?.isNotEmpty == true
            ? attrs['group-title']!
            : (groupPrefix?.trim().isNotEmpty == true
                ? groupPrefix!.trim()
                : 'Custom');
        pendingLogo = attrs['tvg-logo'] ?? '';
        pendingCountry = attrs['tvg-country']?.isNotEmpty == true
            ? attrs['tvg-country']!.toUpperCase()
            : 'LIVE';
        continue;
      }

      if (line.startsWith('#')) continue;

      if ((line.startsWith('http://') || line.startsWith('https://')) &&
          !seenUrls.contains(line)) {
        seenUrls.add(line);
        final name = (pendingName != null && pendingName.isNotEmpty)
            ? pendingName
            : 'Stream ${index + 1}';
        final cat = _inferCategory(pendingGroup, name);
        final id = 'm3u-${DateTime.now().microsecondsSinceEpoch}-$index';

        results.add(
          Channel(
            id: id,
            name: name,
            nameBn: name,
            category: cat,
            country: pendingCountry,
            logo: pendingLogo,
            description: '$pendingGroup imported IPTV stream.',
            descriptionBn: '$pendingGroup ইমপোর্ট করা লাইভ স্ট্রিম।',
            themeColor: '#10B981',
            defaultSourceId: '$id-src',
            isCustom: true,
            sources: [
              StreamSource(
                id: '$id-src',
                name: '$pendingGroup Stream',
                type: 'hls',
                url: line,
                isPrimary: true,
              ),
            ],
            tags: [
              'm3u',
              'custom',
              pendingGroup.toLowerCase(),
              name.toLowerCase()
            ],
          ),
        );
        index++;
      }

      pendingName = null;
      pendingLogo = '';
      pendingCountry = 'LIVE';
    }

    return results;
  }

  static CategoryId _inferCategory(String group, String name) {
    final text = '$group $name'.toLowerCase();
    if (RegExp(r'\b(sport|cricket|football|soccer|ten |star sports|sony ten)\b')
        .hasMatch(text)) {
      return CategoryId.sports;
    }
    if (RegExp(r'\b(news|24|bbc|cnn|al.?jazeera|samay|somoy|jamuna)\b')
        .hasMatch(text)) {
      return CategoryId.news;
    }
    if (RegExp(r'\b(movie|cinema|film|flix)\b').hasMatch(text)) {
      return CategoryId.movies;
    }
    if (RegExp(r'\b(music|radio|fm|hits)\b').hasMatch(text)) {
      return CategoryId.music;
    }
    if (RegExp(r'\b(kids|cartoon|nick|disney|junior)\b').hasMatch(text)) {
      return CategoryId.kids;
    }
    if (RegExp(r'\b(doc|nature|discovery|nat geo|history)\b').hasMatch(text)) {
      return CategoryId.culture;
    }
    if (RegExp(r'\b(relig|islam|quran|gospel|church|devot)\b').hasMatch(text)) {
      return CategoryId.religious;
    }
    if (RegExp(r'\b(business|finance|cnbc|bloomberg)\b').hasMatch(text)) {
      return CategoryId.business;
    }
    return CategoryId.entertainment;
  }
}
