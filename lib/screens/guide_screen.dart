import 'package:material_ui/material_ui.dart';
import '../controllers/app_controller.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import '../widgets/channel_card.dart';
import '../widgets/epg_sheet.dart';
import '../widgets/glass.dart';
import 'player_screen.dart';

class GuideScreen extends StatelessWidget {
  final AppController controller;

  const GuideScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final isBn = controller.isBangla;
    final withEpg =
        controller.allChannels.where((ch) => ch.epg.isNotEmpty).toList();

    if (withEpg.isEmpty) {
      return Center(
        child: Text(
          isBn
              ? 'কোনো অনুষ্ঠান সূচি পাওয়া যায়নি।'
              : 'No program guides available yet.',
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoColumn = constraints.maxWidth >= 860;
        if (!twoColumn) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: ListView.separated(
                scrollCacheExtent: const ScrollCacheExtent.pixels(500),
                addAutomaticKeepAlives: false,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                itemCount: withEpg.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => _GuideCard(
                  controller: controller,
                  ch: withEpg[index],
                  isBn: isBn,
                ),
              ),
            ),
          );
        }

        final rowCount = (withEpg.length + 1) ~/ 2;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1280),
            child: ListView.separated(
              scrollCacheExtent: const ScrollCacheExtent.pixels(500),
              addAutomaticKeepAlives: false,
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 48),
              itemCount: rowCount,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, rowIdx) {
                final leftIdx = rowIdx * 2;
                final rightIdx = leftIdx + 1;
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _GuideCard(
                        controller: controller,
                        ch: withEpg[leftIdx],
                        isBn: isBn,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: rightIdx < withEpg.length
                          ? _GuideCard(
                              controller: controller,
                              ch: withEpg[rightIdx],
                              isBn: isBn,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _GuideCard extends StatelessWidget {
  final AppController controller;
  final Channel ch;
  final bool isBn;

  const _GuideCard({
    required this.controller,
    required this.ch,
    required this.isBn,
  });

  @override
  Widget build(BuildContext context) {
    final current = ch.currentProgram;
    final progress = current != null
        ? EpgProgressHelper.progress(
            startTime: current.startTime,
            endTime: current.endTime,
            country: ch.country,
          )
        : 0.0;

    EpgProgram? nextShow;
    if (current != null && ch.epg.length > 1) {
      final currentIdx = ch.epg.indexOf(current);
      if (currentIdx >= 0) {
        nextShow = ch.epg[(currentIdx + 1) % ch.epg.length];
      }
    }

    return GlassCard(
      radius: 20,
      fillAlpha: 0.05,
      glowColor: ch.parsedColor,
      padding: const EdgeInsets.all(14),
      onTap: () {
          // Pause home video when opening PlayerScreen to avoid two simultaneous players
          controller.pauseHomeVideo();
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => PlayerScreen(
                controller: controller,
                initialChannel: ch,
                playlist:
                    controller.allChannels.where((c) => c.epg.isNotEmpty).toList(),
              ),
            ),
          ).then((_) {
            // Resume home video when PlayerScreen is popped
            controller.resumeHomeVideo();
          });
        },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ChannelLogo(
                logoUrl: ch.logo,
                name: ch.name,
                accentColor: ch.parsedColor,
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ch.displayName(isBn),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${ch.country} · ${ch.country == 'IN' ? 'IST' : 'BST'} · ${ch.category.label(isBn)}',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.5),
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: isBn ? 'পূর্ণ সূচি' : 'Full Guide',
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  constraints: const BoxConstraints(maxWidth: 640),
                  builder: (_) => EpgSheet(channel: ch, isBangla: isBn),
                ),
                icon: const Icon(Icons.calendar_view_day_rounded,
                    color: Colors.white60, size: 20),
              ),
            ],
          ),
          if (current != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '${current.startTime}–${current.endTime}',
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    current.displayTitle(isBn),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3,
                backgroundColor: Colors.white10,
                color: AppColors.accent,
              ),
            ),
          ],
          if (nextShow != null) ...[
            const SizedBox(height: 8),
            Text(
              '${isBn ? 'পরবর্তী' : 'Next'}: ${nextShow.startTime} · ${nextShow.displayTitle(isBn)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.5),
                fontSize: 11.5,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
