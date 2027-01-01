import 'package:material_ui/material_ui.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import 'channel_card.dart';
import 'glass.dart';

class EpgSheet extends StatefulWidget {
  final Channel channel;
  final bool isBangla;

  const EpgSheet({
    super.key,
    required this.channel,
    required this.isBangla,
  });

  @override
  State<EpgSheet> createState() => _EpgSheetState();
}

class _EpgSheetState extends State<EpgSheet> {
  final ScrollController _scrollCtrl = ScrollController();
  final GlobalKey _nowKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToNow());
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToNow() {
    if (!mounted) return;
    final ctx = _nowKey.currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      alignment: 0.08,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final channel = widget.channel;
    final isBangla = widget.isBangla;
    final current = channel.currentProgram;
    final accent = channel.parsedColor;
    final tz = channel.country == 'IN' ? 'IST' : 'BST';

    return SafeArea(
      child: GlassSheet(
        maxHeight: MediaQuery.of(context).size.height * 0.84,
        radius: 30,
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Fixed header with channel identity and currently airing program.
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 16, 0),
              child: Column(
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      ChannelLogo(
                        logoUrl: channel.logo,
                        name: channel.name,
                        accentColor: accent,
                        size: 46,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              channel.displayName(isBangla),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${channel.country} · $tz · ${channel.epg.length} ${isBangla ? 'টি অনুষ্ঠান' : channel.epg.length == 1 ? 'program' : 'programs'}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.52),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: isBangla ? 'বন্ধ করুন' : 'Close',
                        onPressed: () => Navigator.of(context).pop(),
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                          foregroundColor: Colors.white70,
                          minimumSize: const Size(36, 36),
                          padding: EdgeInsets.zero,
                        ),
                        icon: const Icon(Icons.close_rounded, size: 19),
                      ),
                    ],
                  ),
                  if (current != null) ...[
                    const SizedBox(height: 14),
                    _NowPlayingCard(
                      channel: channel,
                      current: current,
                      isBangla: isBangla,
                      accent: accent,
                      next: _nextProgram(channel, current),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Container(
                    width: 3,
                    height: 16,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isBangla ? 'পূর্ণ সময়সূচি' : 'Full Schedule',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: channel.epg.isEmpty
                  ? _EmptySchedule(isBangla: isBangla)
                  : SingleChildScrollView(
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                      child: Column(
                        children: [
                          for (var index = 0;
                              index < channel.epg.length;
                              index++)
                            _ProgramTile(
                              key: _isNow(channel.epg[index], current)
                                  ? _nowKey
                                  : null,
                              show: channel.epg[index],
                              isNow: _isNow(channel.epg[index], current),
                              isBangla: isBangla,
                              accent: accent,
                              isLast: index == channel.epg.length - 1,
                            ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static bool _isNow(EpgProgram show, EpgProgram? current) =>
      current != null &&
      show.startTime == current.startTime &&
      show.title == current.title;

  static EpgProgram? _nextProgram(Channel channel, EpgProgram current) {
    if (channel.epg.length < 2) return null;
    final index = channel.epg.indexOf(current);
    if (index < 0) return null;
    return channel.epg[(index + 1) % channel.epg.length];
  }
}

class _NowPlayingCard extends StatelessWidget {
  final Channel channel;
  final EpgProgram current;
  final EpgProgram? next;
  final bool isBangla;
  final Color accent;

  const _NowPlayingCard({
    required this.channel,
    required this.current,
    required this.next,
    required this.isBangla,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final progress = EpgProgressHelper.progress(
      startTime: current.startTime,
      endTime: current.endTime,
      country: channel.country,
    );
    final nextDesc = next?.displayTitle(isBangla);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            accent.withValues(alpha: 0.32),
            accent.withValues(alpha: 0.10),
            Colors.white.withValues(alpha: 0.03),
          ],
        ),
        border: Border.all(
          color: accent.withValues(alpha: 0.42),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isBangla ? 'এখন চলছে' : 'LIVE NOW',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              Text(
                '${current.startTime} – ${current.endTime}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            current.displayTitle(isBangla),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 4,
              backgroundColor: Colors.white.withValues(alpha: 0.12),
              color: Colors.white,
            ),
          ),
          if (nextDesc != null && nextDesc.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  isBangla ? 'পরবর্তী:' : 'Next:',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.52),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '${next!.startTime} · $nextDesc',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.78),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ProgramTile extends StatelessWidget {
  final EpgProgram show;
  final bool isNow;
  final bool isLast;
  final bool isBangla;
  final Color accent;

  const _ProgramTile({
    super.key,
    required this.show,
    required this.isNow,
    required this.isLast,
    required this.isBangla,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final description = show.displayDescription(isBangla);
    final radius = BorderRadius.circular(14);

    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: radius,
          gradient: isNow
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    accent.withValues(alpha: 0.24),
                    Colors.white.withValues(alpha: 0.05),
                  ],
                )
              : null,
          color: isNow ? null : Colors.white.withValues(alpha: 0.035),
          border: Border.all(
            color: isNow
                ? accent.withValues(alpha: 0.55)
                : Colors.white.withValues(alpha: 0.07),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 52,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    show.startTime,
                    style: TextStyle(
                      color: isNow ? Colors.white : Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    show.endTime,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.40),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 1,
              margin: const EdgeInsets.only(right: 12, top: 2, bottom: 2),
              color: isNow
                  ? accent.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.08),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          show.displayTitle(isBangla),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isNow
                                ? Colors.white
                                : Colors.white.withValues(alpha: 0.88),
                            fontSize: 13.5,
                            fontWeight:
                                isNow ? FontWeight.w800 : FontWeight.w600,
                            height: 1.2,
                          ),
                        ),
                      ),
                      if (isNow) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.accent,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'NOW',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color:
                            Colors.white.withValues(alpha: isNow ? 0.7 : 0.5),
                        fontSize: 11.5,
                        height: 1.35,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptySchedule extends StatelessWidget {
  final bool isBangla;

  const _EmptySchedule({required this.isBangla});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: Colors.white38,
              size: 24,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            isBangla
                ? 'কোনো সময়সূচি পাওয়া যায়নি'
                : 'No schedule available for this channel.',
            style: const TextStyle(color: Colors.white54, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
