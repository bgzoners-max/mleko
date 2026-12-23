import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mleko/core/design_system.dart';
import 'package:mleko/core/theme.dart';
import 'package:mleko/models/message_model.dart';
import 'package:mleko/widgets/chat/chat_item_context_card.dart';
import 'package:mleko/widgets/chat/chat_message_bubble.dart';

double _contrastRatio(Color fg, Color bg) {
  final l1 = fg.computeLuminance();
  final l2 = bg.computeLuminance();
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  group('Dark theme container contrast & input readability', () {
    test('primaryContainer and secondaryContainer meet WCAG AAA (>= 7:1) in dark mode', () {
      final dark = buildAppDarkTheme();
      final cs = dark.colorScheme;

      final primaryContainerRatio =
          _contrastRatio(cs.onPrimaryContainer, cs.primaryContainer);
      final secondaryContainerRatio =
          _contrastRatio(cs.onSecondaryContainer, cs.secondaryContainer);

      expect(primaryContainerRatio, greaterThanOrEqualTo(7.0));
      expect(secondaryContainerRatio, greaterThanOrEqualTo(7.0));
      expect(dark.inputDecorationTheme.fillColor, equals(AmazonColors.darkCard));
    });
  });

  group('Chat widgets readability & price formatting', () {
    testWidgets('ChatMessageBubble distinguishes sent vs read checkmarks in dark mode', (tester) async {
      final dark = buildAppDarkTheme();
      final sentMessage = MessageModel(
        id: 'm1',
        conversationId: 'c1',
        senderId: 'u1',
        body: 'Pozdrav, koja je cena?',
        createdAt: DateTime(2026, 12, 23, 13, 57),
      );
      final readMessage = MessageModel(
        id: 'm2',
        conversationId: 'c1',
        senderId: 'u1',
        body: 'Hvala!',
        createdAt: DateTime(2026, 12, 23, 13, 58),
        readAt: DateTime(2026, 12, 23, 13, 59),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: dark,
          home: Scaffold(
            body: Column(
              children: [
                ChatMessageBubble(
                  message: sentMessage,
                  isMe: true,
                  reactions: const [],
                  onShowMenu: (_) {},
                  onToggleReaction: (_) {},
                ),
                ChatMessageBubble(
                  message: readMessage,
                  isMe: true,
                  reactions: const [],
                  onShowMenu: (_) {},
                  onToggleReaction: (_) {},
                ),
              ],
            ),
          ),
        ),
      );

      final sentIcon = tester.widget<Icon>(find.byIcon(Icons.done));
      final readIcon = tester.widget<Icon>(find.byIcon(Icons.done_all));

      expect(readIcon.color, equals(AmazonColors.amberLight));
      expect(sentIcon.color, isNot(equals(readIcon.color)));
    });

    testWidgets('ChatItemContextCard formats thousands separator for RSD prices', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppDarkTheme(),
          home: const Scaffold(
            body: ChatItemContextCard(
              title: 'Suvi svinjski vrat',
              price: 17000,
              unit: 'kg',
              productId: 'p1',
            ),
          ),
        ),
      );

      expect(find.text('17.000 RSD/kg'), findsOneWidget);
      expect(find.text('Proizvod'), findsOneWidget);
    });
  });
}
