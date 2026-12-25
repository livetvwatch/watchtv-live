import 'package:material_ui/material_ui.dart';
import '../models/channel.dart';
import 'glass.dart';

class EpgSheet extends StatelessWidget {
  final Channel channel;
  final bool isBangla;

  const EpgSheet({
    super.key,
    required this.channel,
    required this.isBangla,
  });

  @override
  Widget build(BuildContext context) {
    final current = channel.currentProgram;
    return SafeArea(
      child: GlassSheet(
        maxHeight: MediaQuery.of(context).size.height * 0.68,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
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
              isBangla ? 'অনুষ্ঠান সূচি' : 'Program Guide',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${channel.displayName(isBangla)} · ${channel.country == 'IN' ? 'IST' : 'BST'}',
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.6),
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: channel.epg.isEmpty
                  ? Center(
                      child: Text(
                        isBangla
                            ? 'কোনো সময়সূচি পাওয়া যায়নি'
                            : 'No schedule available for this channel.',
                        style: const TextStyle(color: Colors.white54),
                      ),
                    )
                  : ListView.separated(
                      itemCount: channel.epg.length,
                      separatorBuilder: (_, __) => Divider(
                        color: Colors.white.withValues(alpha: 0.07),
                        height: 1,
                      ),
                      itemBuilder: (context, index) {
                        final show = channel.epg[index];
                        final isNow = current != null &&
                            show.startTime == current.startTime &&
                            show.title == current.title;
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 88,
                                child: Text(
                                  '${show.startTime} - ${show.endTime}',
                                  style: TextStyle(
                                    color: isNow
                                        ? const Color(0xFFF43F5E)
                                        : Colors.white60,
                                    fontSize: 12,
                                    fontWeight: isNow
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      show.displayTitle(isBangla),
                                      style: TextStyle(
                                        color: isNow
                                            ? Colors.white
                                            : Colors.white
                                                .withValues(alpha: 0.88),
                                        fontSize: 14,
                                        fontWeight: isNow
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                    if (show
                                        .displayDescription(isBangla)
                                        .isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          show.displayDescription(isBangla),
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.55),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (isNow)
                                const Padding(
                                  padding: EdgeInsets.only(left: 8),
                                  child: Text(
                                    'NOW',
                                    style: TextStyle(
                                      color: Color(0xFFF43F5E),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
