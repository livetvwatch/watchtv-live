import 'package:material_ui/material_ui.dart';
import '../controllers/app_controller.dart';
import '../services/update_service.dart';
import '../utils/app_helpers.dart';
import '../widgets/glass.dart';
import 'm3u_import_sheet.dart';

class SettingsScreen extends StatelessWidget {
  final AppController controller;

  const SettingsScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final isBn = controller.isBangla;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1080),
        child: ListView(
          scrollCacheExtent: const ScrollCacheExtent.pixels(400),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            _SectionTitle(isBn ? 'সাধারণ ও প্লেয়ার' : 'General & Player'),
            _SettingsCard(
              children: [
                SwitchListTile(
                  value: isBn,
                  activeThumbColor: AppColors.accent,
                  title: Text(
                      isBn ? 'বাংলা ইন্টারফেস' : 'Bengali Language (বাংলা)',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text(
                    isBn
                        ? 'চ্যানেলের নাম ও মেনু বাংলায় দেখুন'
                        : 'Show channel names and menus in Bengali',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  onChanged: controller.setBangla,
                ),
                const Divider(color: AppColors.border, height: 1),
                SwitchListTile(
                  value: controller.autoFailover,
                  activeThumbColor: AppColors.accent,
                  title: Text(
                      isBn ? 'অটো ব্যাকআপ সোর্স' : 'Automatic Stream Failover',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text(
                    isBn
                        ? 'একটি স্ট্রিম বন্ধ হলে নিজে থেকেই পরেরটি চালু করবে'
                        : 'Automatically switch to backup streams on error',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  onChanged: controller.setAutoFailover,
                ),
                const Divider(color: AppColors.border, height: 1),
                ListTile(
                  title: Text(
                      isBn ? 'ডিফল্ট ভিডিও সাইজ' : 'Default Aspect Ratio',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text(
                    controller.defaultAspect.label(isBn),
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  trailing: DropdownButton<AspectMode>(
                    value: controller.defaultAspect,
                    dropdownColor: AppColors.menu,
                    underline: const SizedBox.shrink(),
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    items: AspectMode.values
                        .map((mode) => DropdownMenuItem(
                              value: mode,
                              child: Text(mode.label(isBn)),
                            ))
                        .toList(),
                    onChanged: (mode) {
                      if (mode != null) controller.setDefaultAspect(mode);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle(
                isBn ? 'প্লেলিস্ট ও কাস্টম চ্যানেল' : 'Playlists & Sources'),
            _SettingsCard(
              children: [
                ListTile(
                  leading: const Icon(Icons.playlist_add_rounded,
                      color: AppColors.accent),
                  title: Text(
                      isBn
                          ? 'M3U প্লেলিস্ট / স্ট্রিম যোগ করুন'
                          : 'Import M3U Playlist or Stream',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text(
                    '${controller.customChannels.length} ${isBn ? 'টি কাস্টম চ্যানেল সংরক্ষিত' : 'custom channels saved'}',
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded,
                      color: Colors.white38),
                  onTap: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => M3uImportSheet(controller: controller),
                  ),
                ),
                const Divider(color: AppColors.border, height: 1),
                ListTile(
                  leading:
                      const Icon(Icons.sync_rounded, color: Colors.white70),
                  title: Text(
                      isBn
                          ? 'চ্যানেল তালিকা রিফ্রেশ করুন'
                          : 'Force Sync GitHub Playlist',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text(
                    '${controller.channels.length} channels · ${EpgProgressHelper.formatSyncTime(controller.lastSyncedAt, isBn)}',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 12,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  onTap: () async {
                    final count = await controller
                        .clearPlaylistCache()
                        .then((_) => controller.channels.length);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          isBn
                              ? '$count টি চ্যানেল আপডেট হয়েছে।'
                              : 'Synced $count channels.',
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle(isBn ? 'অ্যাপ আপডেট' : 'App Updates'),
            _SettingsCard(
              children: [
                _UpdateCheckTile(controller: controller),
              ],
            ),
            const SizedBox(height: 20),
            _SectionTitle(isBn ? 'ডেটা ম্যানেজমেন্ট' : 'Data'),
            _SettingsCard(
              children: [
                ListTile(
                  leading:
                      const Icon(Icons.history_rounded, color: Colors.white60),
                  title: Text(
                      isBn ? 'দেখার ইতিহাস মুছুন' : 'Clear Watch History',
                      style:
                          const TextStyle(color: Colors.white, fontSize: 14.5)),
                  subtitle: Text('${controller.recentIds.length} items',
                      style:
                          const TextStyle(color: Colors.white54, fontSize: 12)),
                  onTap: () {
                    controller.clearRecent();
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(isBn
                              ? 'ইতিহাস মুছে ফেলা হয়েছে।'
                              : 'Watch history cleared.')),
                    );
                  },
                ),
                if (controller.customChannels.isNotEmpty) ...[
                  const Divider(color: AppColors.border, height: 1),
                  ListTile(
                    leading: const Icon(Icons.delete_outline_rounded,
                        color: Color(0xFFFDA4AF)),
                    title: Text(
                        isBn
                            ? 'সব কাস্টম চ্যানেল মুছুন'
                            : 'Delete All Custom Channels',
                        style: const TextStyle(
                            color: Color(0xFFFDA4AF), fontSize: 14.5)),
                    onTap: () {
                      controller.clearCustomChannels();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                            content: Text(isBn
                                ? 'কাস্টম চ্যানেল মুছে ফেলা হয়েছে।'
                                : 'Custom channels deleted.')),
                      );
                    },
                  ),
                ],
              ],
            ),
            const SizedBox(height: 24),
            Center(
              child: Text(
                'WatchTV · livetvwatch/watchtv',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35), fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateCheckTile extends StatefulWidget {
  final AppController controller;

  const _UpdateCheckTile({required this.controller});

  @override
  State<_UpdateCheckTile> createState() => _UpdateCheckTileState();
}

class _UpdateCheckTileState extends State<_UpdateCheckTile> {
  bool _checking = false;

  Future<void> _checkForUpdates() async {
    if (_checking) return;
    final isBn = widget.controller.isBangla;
    if (!UpdateService.isSupported) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'আপডেট চেক শুধু Android অ্যাপে পাওয়া যায়।'
                : 'Update check is available in the Android app.',
          ),
        ),
      );
      return;
    }

    setState(() => _checking = true);
    try {
      final result = await UpdateService.checkManually();
      if (!mounted) return;
      final update = result.update;
      if (update != null) {
        await showUpdateDialog(
          context,
          update: update,
          currentBuild: result.currentBuild,
          currentVersion: result.currentVersion,
          isBangla: isBn,
        );
      } else {
        final curLabel = result.currentVersion.trim().isNotEmpty
            ? 'v${result.currentVersion.trim()}'
            : 'build ${result.currentBuild}';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isBn
                  ? 'আপনি সর্বশেষ ভার্সনে আছেন ($curLabel)।'
                  : 'You are on the latest version ($curLabel).',
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isBn
                ? 'আপডেট চেক করা যায়নি। ইন্টারনেট সংযোগ দেখুন।'
                : 'Could not check for updates. Check your internet connection.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBn = widget.controller.isBangla;
    return ListTile(
      leading: const Icon(Icons.system_update_rounded, color: AppColors.accent),
      title: Text(
        isBn ? 'আপডেট চেক করুন' : 'Check for Updates',
        style: const TextStyle(color: Colors.white, fontSize: 14.5),
      ),
      subtitle: Text(
        isBn
            ? 'GitHub Releases থেকে নতুন APK খুঁজুন'
            : 'Look for a newer APK on GitHub Releases',
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
      trailing: _checking
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.accent,
              ),
            )
          : const Icon(Icons.chevron_right_rounded, color: Colors.white38),
      onTap: _checking ? null : _checkForUpdates,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.6),
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SettingsCard extends StatelessWidget {
  final List<Widget> children;
  const _SettingsCard({required this.children});

  @override
  Widget build(BuildContext context) {
    return GlassSurface(
      radius: 22,
      fillAlpha: 0.04,
      child: Column(children: children),
    );
  }
}
