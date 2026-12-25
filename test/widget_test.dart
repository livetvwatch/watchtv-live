import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:watchtv_live/models/channel.dart';
import 'package:watchtv_live/widgets/channel_card.dart';

void main() {
  testWidgets('Channel card shows the channel logo fallback', (tester) async {
    const channel = Channel(
      id: 'zeebangla',
      name: 'Zee Bangla HD',
      nameBn: 'জি বাংলা',
      category: CategoryId.entertainment,
      country: 'IN',
      logo: '',
      description: '',
      descriptionBn: '',
      defaultSourceId: 'zb-live1',
      sources: [],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 180,
            height: 180,
            child: ChannelCard(
              channel: channel,
              isBangla: false,
              isFavorite: false,
              onTap: () {},
              onToggleFavorite: () {},
            ),
          ),
        ),
      ),
    );

    expect(find.text('ZB'), findsOneWidget);
    expect(find.byIcon(Icons.favorite_border_rounded), findsOneWidget);
  });
}
