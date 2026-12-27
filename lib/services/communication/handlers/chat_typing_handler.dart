import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../models/app_error.dart';
import '../../core/logger_service.dart';
import '../chat_room_manager.dart';

/// Handler za typing indikatore izdvojen iz mixina radi čiste kompozicije.
class ChatTypingHandler {
  final SupabaseClient? _customClient;
  final ChatRoomManager _roomManager;
  final Duration _staleThreshold;
  final Duration _cleanupInterval;

  ChatTypingHandler({
    SupabaseClient? client,
    ChatRoomManager? roomManager,
    Duration staleThreshold = typingStaleThreshold,
    Duration cleanupInterval = const Duration(seconds: 2),
  })  : _customClient = client,
        _roomManager = roomManager ?? ChatRoomManager(),
        _staleThreshold = staleThreshold,
        _cleanupInterval = cleanupInterval;

  static const typingStaleThreshold = Duration(seconds: 6);

  SupabaseClient get _client => _customClient ?? Supabase.instance.client;
  ChatRoomManager get roomManager => _roomManager;

  Stream<Set<String>> watchTypingUsers(String conversationId) {
    final controller = StreamController<Set<String>>.broadcast();
    final Map<String, DateTime> typingUpdatedAt = {};
    Timer? cleanupTimer;
    ConversationRoomSubscription? attachedRoom;

    void emitCurrent() {
      if (!controller.isClosed) {
        controller.add(Set<String>.unmodifiable(typingUpdatedAt.keys));
      }
    }

    Future<void> fullFetch() async {
      try {
        final now = DateTime.now();
        final threshold = now.subtract(_staleThreshold).toIso8601String();
        final rows = await _client
            .from('conversation_typing')
            .select('user_id, is_typing, updated_at')
            .eq('conversation_id', conversationId)
            .eq('is_typing', true)
            .gte('updated_at', threshold);

        typingUpdatedAt.clear();
        for (final row in rows as List) {
          final map = row as Map<String, dynamic>;
          final userId = map['user_id'] as String?;
          if (userId == null) continue;
          final rawUpdated = map['updated_at'] as String?;
          final parsed = rawUpdated != null ? DateTime.tryParse(rawUpdated) : null;
          typingUpdatedAt[userId] = (parsed ?? now).toLocal();
        }
        emitCurrent();
      } catch (e, st) {
        LoggerService.error('Failed to watch typing users', e,
            stackTrace: st, extra: {'conversationId': conversationId});
      }
    }

    void onTypingEvent(PostgresChangePayload payload) {
      try {
        final record = payload.newRecord;
        final userId = record['user_id'] as String?;
        final isTyping = record['is_typing'] as bool? ?? false;
        if (userId != null) {
          if (isTyping) {
            typingUpdatedAt[userId] = DateTime.now();
          } else {
            typingUpdatedAt.remove(userId);
          }
          emitCurrent();
        }
      } catch (e, st) {
        LoggerService.error('Error handling typing payload', e, stackTrace: st);
      }
    }

    // Lokalno isticanje zastarelih typing statusa u memoriji — 0 DB upita u pozadini.
    void pruneStaleInMemory() {
      if (typingUpdatedAt.isEmpty) return;
      final now = DateTime.now();
      final beforeCount = typingUpdatedAt.length;
      typingUpdatedAt.removeWhere(
        (_, updatedAt) => now.difference(updatedAt) > _staleThreshold,
      );
      if (typingUpdatedAt.length != beforeCount) {
        emitCurrent();
      }
    }

    controller.onListen = () {
      if (attachedRoom != null) return;
      fullFetch();

      final room = roomManager.getOrCreateRoom(_client, conversationId);
      attachedRoom = room;
      room.refCount++;
      room.onTypingCallbacks.add(onTypingEvent);

      cleanupTimer = Timer.periodic(
        _cleanupInterval,
        (_) => pruneStaleInMemory(),
      );
    };

    controller.onCancel = () {
      cleanupTimer?.cancel();
      cleanupTimer = null;
      final room = attachedRoom;
      attachedRoom = null;
      if (room != null) {
        room.onTypingCallbacks.remove(onTypingEvent);
        roomManager.releaseRoom(_client, conversationId);
      }
      if (!controller.isClosed) {
        controller.close();
      }
    };

    return controller.stream;
  }

  Future<void> setTyping({
    required String conversationId,
    required String userId,
    required bool isTyping,
  }) async {
    try {
      await _client.from('conversation_typing').upsert({
        'conversation_id': conversationId,
        'user_id': userId,
        'is_typing': isTyping,
        'updated_at': DateTime.now().toIso8601String(),
      }, onConflict: 'conversation_id,user_id');
    } catch (e, st) {
      throw AppError.from(e, stackTrace: st);
    }
  }
}
