import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'models/channel.dart';
import 'widgets/channel_card.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final raw = await rootBundle.loadString('assets/channels.json');
  final all = (jsonDecode(raw) as List<dynamic>)
      .whereType<Map<String, dynamic>>()
      .map(Channel.fromJson)
      .toList();
  final wanted = <String>[
    'jamuna',
    'gazitv',
    'sonysportsten1',
    'sonymax',
    'sonytv',
    'ekhontv',
    'asports',
    'starplus',
    'zeetv',
    'sonysab',
    'sonypix',
    'colorscineplex',
    'enterr10bangla',
    'aakaashaath',
    'channeli',
    'deeptotv',
    'nagoriktv',
    'ekusheytv',
    'dbcnews',
    'atnnews',
    'aljazeera',
    'bbcworld',
    'cnn',
    'ptvsports',
    'eurosport',
    'discovery',
    'bbcearth',
  ];
  final channels = [
    for (final id in wanted) all.firstWhere((c) => c.id == id),
  ];
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFF070B14),
        body: SafeArea(
          child: GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.92,
            ),
            itemCount: channels.length,
            itemBuilder: (context, index) {
              final ch = channels[index];
              return ChannelCard(
                channel: ch,
                isBangla: false,
                isFavorite: false,
                onTap: () {},
                onToggleFavorite: () {},
              );
            },
          ),
        ),
      ),
    ),
  );
}
