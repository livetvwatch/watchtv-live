import 'package:material_ui/material_ui.dart';
import '../controllers/app_controller.dart';
import '../models/channel.dart';
import '../utils/app_helpers.dart';
import '../widgets/glass.dart';

class M3uImportSheet extends StatefulWidget {
  final AppController controller;

  const M3uImportSheet({super.key, required this.controller});

  @override
  State<M3uImportSheet> createState() => _M3uImportSheetState();
}

class _M3uImportSheetState extends State<M3uImportSheet>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  // Single stream fields
  final _nameCtrl = TextEditingController();
  final _urlCtrl = TextEditingController();
  CategoryId _category = CategoryId.entertainment;

  // Playlist import fields
  final _playlistUrlCtrl = TextEditingController();
  final _groupCtrl = TextEditingController();
  bool _importing = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameCtrl.dispose();
    _urlCtrl.dispose();
    _playlistUrlCtrl.dispose();
    _groupCtrl.dispose();
    super.dispose();
  }

  bool get _isBn => widget.controller.isBangla;

  void _saveSingleStream() {
    final name = _nameCtrl.text.trim();
    final url = _urlCtrl.text.trim();
    if (name.isEmpty ||
        (!url.startsWith('http://') && !url.startsWith('https://'))) {
      setState(() {
        _statusError = _isBn
            ? 'সঠিক নাম এবং http/https স্ট্রিম লিঙ্ক দিন।'
            : 'Enter a channel name and valid http/https stream URL.';
      });
      return;
    }

    final id = 'custom-${DateTime.now().millisecondsSinceEpoch}';
    widget.controller.addCustomChannel(
      Channel(
        id: id,
        name: name,
        nameBn: name,
        category: _category,
        country: 'LIVE',
        logo: '',
        description: 'Custom stream added on device.',
        descriptionBn: 'ডিভাইসে যোগ করা কাস্টম স্ট্রিম।',
        themeColor: '#10B981',
        defaultSourceId: '$id-src',
        isCustom: true,
        sources: [
          StreamSource(
            id: '$id-src',
            name: 'Custom HLS Stream',
            type: 'hls',
            url: url,
            isPrimary: true,
          ),
        ],
      ),
    );
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text(_isBn ? '"$name" যোগ করা হয়েছে।' : 'Added "$name".')),
    );
  }

  Future<void> _importPlaylist() async {
    final input = _playlistUrlCtrl.text.trim();
    if (input.isEmpty) {
      setState(() {
        _statusError = _isBn
            ? 'M3U লিঙ্ক বা প্লেলিস্ট টেক্সট দিন।'
            : 'Paste an M3U URL or raw playlist text.';
      });
      return;
    }

    setState(() {
      _importing = true;
      _statusError = null;
    });

    try {
      final count = input.startsWith('http://') || input.startsWith('https://')
          ? await widget.controller.importM3uFromUrl(
              input,
              groupPrefix: _groupCtrl.text.trim(),
            )
          : widget.controller.importM3uContent(
              input,
              groupPrefix: _groupCtrl.text.trim(),
            );

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isBn
                ? '$count টি নতুন চ্যানেল ইমপোর্ট হয়েছে।'
                : 'Imported $count new channels.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _statusError = _isBn
            ? 'প্লেলিস্ট লোড করা যায়নি: $e'
            : 'Failed to import playlist: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final inputFill = Colors.white.withValues(alpha: 0.08);
    final categories = CategoryId.values
        .where((c) => c != CategoryId.all && c != CategoryId.favorites)
        .toList();

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: GlassSheet(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                const SizedBox(height: 14),
                Text(
                  _isBn
                      ? 'স্ট্রিম / M3U প্লেলিস্ট যোগ করুন'
                      : 'Add Stream or M3U Playlist',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: inputFill,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.10),
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: AppColors.accent.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    dividerColor: Colors.transparent,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.white54,
                    onTap: (_) => setState(() => _statusError = null),
                    tabs: [
                      Tab(text: _isBn ? 'একক স্ট্রিম' : 'Single Stream'),
                      Tab(text: _isBn ? 'M3U প্লেলিস্ট' : 'M3U Playlist'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  height: 215,
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      Column(
                        children: [
                          TextField(
                            controller: _nameCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText:
                                  _isBn ? 'চ্যানেলের নাম' : 'Channel Name',
                              filled: true,
                              fillColor: inputFill,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                    color:
                                        Colors.white.withValues(alpha: 0.12)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _urlCtrl,
                            style: const TextStyle(color: Colors.white),
                            keyboardType: TextInputType.url,
                            decoration: InputDecoration(
                              labelText: 'HLS / MP4 URL',
                              hintText: 'https://example.com/live/index.m3u8',
                              filled: true,
                              fillColor: inputFill,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                    color:
                                        Colors.white.withValues(alpha: 0.12)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          DropdownButtonFormField<CategoryId>(
                            initialValue: _category,
                            dropdownColor: AppColors.menu,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText: _isBn ? 'ক্যাটাগরি' : 'Category',
                              filled: true,
                              fillColor: inputFill,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                    color:
                                        Colors.white.withValues(alpha: 0.12)),
                              ),
                            ),
                            items: categories
                                .map((c) => DropdownMenuItem(
                                    value: c, child: Text(c.label(_isBn))))
                                .toList(),
                            onChanged: (val) {
                              if (val != null) setState(() => _category = val);
                            },
                          ),
                        ],
                      ),
                      Column(
                        children: [
                          TextField(
                            controller: _groupCtrl,
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              labelText: _isBn
                                  ? 'প্লেলিস্ট নাম (ঐচ্ছিক)'
                                  : 'Group Name (Optional)',
                              hintText: 'e.g. Sports IPTV',
                              filled: true,
                              fillColor: inputFill,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(
                                    color:
                                        Colors.white.withValues(alpha: 0.12)),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: TextField(
                              controller: _playlistUrlCtrl,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: 13),
                              maxLines: null,
                              expands: true,
                              textAlignVertical: TextAlignVertical.top,
                              decoration: InputDecoration(
                                labelText: _isBn
                                    ? 'M3U URL বা #EXTINF টেক্সট'
                                    : 'M3U URL or #EXTINF Text',
                                hintText:
                                    'https://raw.githubusercontent.com/.../playlist.m3u',
                                alignLabelWithHint: true,
                                filled: true,
                                fillColor: inputFill,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: BorderSide(
                                      color:
                                          Colors.white.withValues(alpha: 0.12)),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (_statusError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      _statusError!,
                      style: const TextStyle(
                          color: Color(0xFFFDA4AF), fontSize: 12.5),
                    ),
                  ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _importing
                        ? null
                        : () {
                            if (_tabController.index == 0) {
                              _saveSingleStream();
                            } else {
                              _importPlaylist();
                            }
                          },
                    child: _importing
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(
                            _tabController.index == 0
                                ? (_isBn
                                    ? 'চ্যানেল সংরক্ষণ করুন'
                                    : 'Save Channel')
                                : (_isBn
                                    ? 'প্লেলিস্ট ইমপোর্ট করুন'
                                    : 'Import Playlist'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
