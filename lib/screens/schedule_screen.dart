import 'package:material_ui/material_ui.dart';
import '../controllers/app_controller.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import '../widgets/channel_card.dart';
import '../widgets/epg_sheet.dart';
import '../widgets/glass.dart';

/// Compact list of every channel with its currently airing program.
/// Tapping a channel opens that channel's full schedule.
class ScheduleScreen extends StatelessWidget {
  final AppController controller;

  const ScheduleScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final isBn = controller.isBangla;
    final withSchedule = controller.allChannels
        .where((ch) => ch.epg.isNotEmpty)
        .toList(growable: false);

    if (withSchedule.isEmpty) {
      return Center(
        child: Text(
          isBn ? 'কোনো সময়সূচি পাওয়া যায়নি।' : 'No schedules available yet.',
          style: const TextStyle(color: Colors.white54),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = width >= 1180
            ? 3
            : width >= 640
                ? 2
                : 1;
        final gutter = width >= 1180 ? 24.0 : 16.0;
        final maxWidth = width >= 1180 ? 1280.0 : 980.0;

        return Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: GridView.builder(
              scrollCacheExtent: const ScrollCacheExtent.pixels(500),
              addAutomaticKeepAlives: false,
              padding: EdgeInsets.fromLTRB(gutter, 10, gutter, 96),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: crossAxisCount,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                mainAxisExtent: 104,
              ),
              itemCount: withSchedule.length,
              itemBuilder: (context, index) => _ScheduleTile(
                ch: withSchedule[index],
                isBn: isBn,
                onTap: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  barrierColor: Colors.black.withValues(alpha: 0.62),
                  constraints: const BoxConstraints(maxWidth: 680),
                  builder: (_) =>
                      EpgSheet(channel: withSchedule[index], isBangla: isBn),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ScheduleTile extends StatelessWidget {
  final Channel ch;
  final bool isBn;
  final VoidCallback onTap;

  const _ScheduleTile({
    required this.ch,
    required this.isBn,
    required this.onTap,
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
    final tz = ch.country == 'IN' ? 'IST' : 'BST';

    return GlassCard(
      radius: 18,
      fillAlpha: 0.05,
      glowColor: ch.parsedColor,
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      onTap: onTap,
      child: Row(
        children: [
          ChannelLogo(
            logoUrl: ch.logo,
            name: ch.name,
            accentColor: ch.parsedColor,
            size: 44,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        ch.displayName(isBn),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: Colors.white.withValues(alpha: 0.45),
                      size: 20,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppColors.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isBn ? 'চলছে' : 'LIVE',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        current != null
                            ? current.displayTitle(isBn)
                            : (isBn ? 'তথ্য নেই' : 'No info'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        current != null
                            ? '${current.startTime}–${current.endTime} · $tz'
                            : tz,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.48),
                          fontSize: 10.5,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 48,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          backgroundColor: Colors.white10,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
