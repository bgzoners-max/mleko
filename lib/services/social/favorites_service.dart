import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/product_model.dart';
import '../../repositories/social/favorites_repository.dart';
import '../communication/realtime_channel_manager.dart';
import '../core/logger_service.dart';

class FavoritesService {
  static final FavoritesService _instance = FavoritesService._internal();

  factory FavoritesService({
    FavoritesRepository? repository,
    SupabaseClient? client,
  }) {
    if (repository != null || client != null) {
      return FavoritesService._(repository: repository, client: client);
    }
    return _instance;
  }

  FavoritesService._({FavoritesRepository? repository, SupabaseClient? client})
      : _customClient = client,
        _repository = repository ?? SupabaseFavoritesRepository(client: client);

  FavoritesService._internal()
      : _customClient = null,
        _repository = SupabaseFavoritesRepository();

  final SupabaseClient? _customClient;
  final FavoritesRepository _repository;

  SupabaseClient? _tryResolveClient() {
    if (_customClient != null) return _customClient;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<List<String>> getFavoriteProductIds(String userId) async {
    try {
      return await _repository.getFavoriteProductIds(userId);
    } catch (e, st) {
      LoggerService.error('Failed to load favorite product IDs', e,
          stackTrace: st);
      rethrow;
    }
  }

  Future<bool> isFavorite(String userId, String productId) async {
    try {
      return await _repository.isFavorite(userId, productId);
    } catch (e, st) {
      LoggerService.error('Failed to check favorite status', e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> addFavorite(String userId, String productId) async {
    try {
      await _repository.addFavorite(userId, productId);
    } catch (e, st) {
      LoggerService.error('Failed to add favorite', e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> removeFavorite(String userId, String productId) async {
    try {
      await _repository.removeFavorite(userId, productId);
    } catch (e, st) {
      LoggerService.error('Failed to remove favorite', e, stackTrace: st);
      rethrow;
    }
  }

  Future<List<ProductModel>> getFavoriteProducts(String userId) async {
    return _repository.getFavoriteProducts(userId);
  }

  Stream<List<ProductModel>> streamFavoriteProducts(
    String userId, {
    Stream<void>? refreshTrigger,
  }) async* {
    final controller = StreamController<void>();
    void Function()? releaseChannel;

    void scheduleRefresh() {
      if (!controller.isClosed) {
        controller.add(null);
      }
    }

    final client = _tryResolveClient();
    if (client != null && userId.isNotEmpty) {
      final channelName = 'favorites:user_id=eq.$userId';
      releaseChannel = RealtimeChannelManager().acquire(
        client: client,
        channelName: channelName,
        onEvent: scheduleRefresh,
        createChannel: (c, notifyAll) => c.channel(channelName)
          ..onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'favorites',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (_) => notifyAll(),
          ),
      );
    }

    StreamSubscription? triggerSub;
    if (refreshTrigger != null) {
      triggerSub = refreshTrigger.listen((_) => scheduleRefresh());
    }

    try {
      yield await getFavoriteProducts(userId);

      await for (final _ in controller.stream) {
        yield await getFavoriteProducts(userId);
      }
    } finally {
      releaseChannel?.call();
      await triggerSub?.cancel();
      await controller.close();
    }
  }
}
