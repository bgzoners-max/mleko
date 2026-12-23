import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/design_system.dart';
import '../app_back_button.dart';

class ChatScreenAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String? otherPartyName;
  final String? otherPartyId;
  final bool isBuyer;
  final String? itemTitle;

  const ChatScreenAppBar({
    super.key,
    required this.otherPartyName,
    required this.otherPartyId,
    required this.isBuyer,
    this.itemTitle,
  });

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      leading: const AppBackButton(fallbackRoute: '/conversations'),
      title: itemTitle != null && itemTitle!.isNotEmpty
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  otherPartyName ?? 'Razgovor',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  itemTitle!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AmazonColors.darkTextSecondary
                        : Theme.of(context).colorScheme.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            )
          : Text(otherPartyName ?? 'Razgovor'),
      actions: [
        if (otherPartyId != null)
          IconButton(
            tooltip: isBuyer ? 'Profil prodavca' : 'Profil kupca',
            icon: const Icon(Icons.account_circle_outlined),
            onPressed: () => context.push(
              isBuyer ? '/seller/$otherPartyId' : '/buyer/$otherPartyId',
            ),
          ),
        const AppHomeButton(),
      ],
    );
  }
}
