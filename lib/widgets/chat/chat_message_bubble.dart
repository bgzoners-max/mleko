import 'dart:math' show min;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/design_system.dart';
import '../../models/message_model.dart';
import '../../models/message_reaction_model.dart';
import '../../services/communication/chat_service.dart';
import '../app_network_image.dart';
import '../product/full_screen_image_viewer.dart';
import 'chat_reaction_chip.dart';

class ChatMessageBubble extends StatelessWidget {
  final MessageModel message;
  final bool isMe;
  final List<MessageReactionModel> reactions;
  final void Function(Offset? tapPosition) onShowMenu;
  final void Function(String emoji) onToggleReaction;

  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.isMe,
    required this.reactions,
    required this.onShowMenu,
    required this.onToggleReaction,
  });

  String _formatTime(DateTime dt) {
    final now = DateTime.now();
    if (dt.day == now.day && dt.month == now.month && dt.year == now.year) {
      return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    }
    return '${dt.day}.${dt.month}.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final incomingBg = isDark ? AmazonColors.darkCard : Colors.grey.shade200;
    final metaColor = isMe
        ? colorScheme.onPrimaryContainer.withValues(alpha: 0.78)
        : (isDark ? AmazonColors.darkTextSecondary : Colors.black45);
    const readIconColor = AmazonColors.amberLight;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        Align(
          alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
          child: GestureDetector(
            onSecondaryTapUp: (details) => onShowMenu(details.globalPosition),
            onLongPress: () => onShowMenu(null),
            child: Container(
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              constraints: BoxConstraints(
                maxWidth: min(MediaQuery.sizeOf(context).width * 0.75, 500),
              ),
              decoration: BoxDecoration(
                color: isMe ? colorScheme.primaryContainer : incomingBg,
                borderRadius: BorderRadius.circular(16),
                border: !isMe && isDark
                    ? Border.all(color: AmazonColors.darkBorder, width: 1)
                    : null,
              ),
              child: Column(
                crossAxisAlignment:
                    isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (message.imageUrl != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: ChatImageAttachment(
                          imageUrl: message.imageUrl!,
                        ),
                      ),
                    ),
                  if (message.body.isNotEmpty)
                    Text(
                      message.body,
                      style: TextStyle(
                        height: 1.38,
                        color: isMe
                            ? colorScheme.onPrimaryContainer
                            : (isDark
                                ? AmazonColors.darkTextPrimary
                                : Colors.black87),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          _formatTime(message.createdAt),
                          style: TextStyle(
                            fontSize: 11,
                            color: metaColor,
                          ),
                        ),
                        if (isMe) ...[
                          const SizedBox(width: 4),
                          Icon(
                            message.readAt != null
                                ? Icons.done_all
                                : Icons.done,
                            size: 15,
                            color: message.readAt != null
                                ? readIconColor
                                : metaColor,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (reactions.isNotEmpty)
          Padding(
            padding: EdgeInsets.only(
              left: isMe ? 0 : 8,
              right: isMe ? 8 : 0,
              bottom: 8,
            ),
            child: Wrap(
              spacing: 4,
              children: reactions
                  .map((r) => ChatReactionChip(
                        reaction: r,
                        onTap: () => onToggleReaction(r.reaction),
                      ))
                  .toList(),
            ),
          ),
      ],
    );
  }
}

class ChatImageAttachment extends StatefulWidget {
  final String imageUrl;

  const ChatImageAttachment({super.key, required this.imageUrl});

  @override
  State<ChatImageAttachment> createState() => _ChatImageAttachmentState();
}

class _ChatImageAttachmentState extends State<ChatImageAttachment> {
  String? _resolvedUrl;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _resolveUrl();
  }

  @override
  void didUpdateWidget(ChatImageAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageUrl != widget.imageUrl) {
      _resolveUrl();
    }
  }

  Future<void> _resolveUrl({bool forceRefresh = false}) async {
    // Ako URL već sadrži potpisani token i nije tražen forceRefresh, prikaži odmah
    if (!forceRefresh && widget.imageUrl.contains('token=')) {
      if (mounted) {
        setState(() {
          _resolvedUrl = widget.imageUrl;
          _loading = false;
        });
      }
      return;
    }

    try {
      final chatService = context.read<ChatService>();
      final signed = await chatService.getSignedChatImageUrl(widget.imageUrl);
      if (mounted) {
        setState(() {
          _resolvedUrl = signed;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _resolvedUrl = widget.imageUrl;
          _loading = false;
        });
      }
    }
  }

  void _openFullScreen(String url) {
    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        barrierDismissible: true,
        pageBuilder: (BuildContext context, _, __) {
          return FullScreenImageViewer(
            productId: 'chat',
            imageUrls: [url],
            initialIndex: 0,
          );
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _resolvedUrl == null) {
      return Container(
        width: 200,
        height: 150,
        decoration: BoxDecoration(
          color: Colors.black12,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Center(
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    final url = _resolvedUrl ?? widget.imageUrl;
    return GestureDetector(
      onTap: () => _openFullScreen(url),
      child: AppNetworkImage.thumbnail(
        imageUrl: url,
        width: 200,
        fit: BoxFit.cover,
        placeholder: Container(
          width: 200,
          height: 150,
          decoration: BoxDecoration(
            color: Colors.black12,
            borderRadius: BorderRadius.circular(8),
          ),
          child: const Center(
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
        errorWidget: InkWell(
          onTap: () {
            setState(() {
              _loading = true;
              _resolvedUrl = null;
            });
            _resolveUrl(forceRefresh: true);
          },
          child: Container(
            width: 200,
            height: 120,
            decoration: BoxDecoration(
              color: Colors.black12,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.refresh_rounded, color: Colors.grey, size: 28),
                SizedBox(height: 4),
                Text(
                  'Učitaj ponovo',
                  style: TextStyle(fontSize: 11, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
