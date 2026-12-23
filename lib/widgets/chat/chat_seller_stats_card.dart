import 'package:flutter/material.dart';
import '../../core/design_system.dart';
import '../../models/message_reaction_model.dart';

class ChatSellerStatsCard extends StatelessWidget {
  final SellerResponseStats stats;
  const ChatSellerStatsCard({super.key, required this.stats});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isDark ? AmazonColors.darkCard : Colors.blue.shade50,
        borderRadius: BorderRadius.circular(8),
        border: isDark ? Border.all(color: AmazonColors.darkBorder) : null,
      ),
      child: Row(
        children: [
          Icon(
            Icons.timer_outlined,
            size: 16,
            color: isDark ? AmazonColors.lightGreen : Colors.blue,
          ),
          const SizedBox(width: 8),
          Text(
            'Obično odgovara za ${stats.medianLabel}',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AmazonColors.darkTextPrimary : Colors.blue.shade800,
            ),
          ),
        ],
      ),
    );
  }
}
