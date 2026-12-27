import 'dart:async';
import 'package:flutter/foundation.dart';
import 'order_queue_service.dart';
import 'orders_service.dart';
import '../core/connectivity_service.dart';
import '../core/logger_service.dart';
import 'order_sync_service.dart';

/// Sinhronizuje pending orders kada se internet vrati
class SyncManager extends ChangeNotifier {
  final ConnectivityService _connectivity;
  final OrderSyncService _orderSyncService;
  final OrderQueueService _queueService;

  bool _isSyncing = false;
  bool _isDisposed = false;
  bool _hasUserScope = false;
  String? _activeUserId;
  String? _syncError;
  int _syncedCount = 0;
  List<PendingOrder> _pendingOrders = [];

  void _safeNotifyListeners() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  /// Izoluje prikaz pending porudžbina po aktivnom korisniku (sprečava curenje PII posle odjave).
  Future<void> setActiveUser(String? userId) async {
    if (_isDisposed) return;
    _hasUserScope = true;
    _activeUserId = (userId != null && userId.isNotEmpty) ? userId : null;
    if (_activeUserId == null) {
      _pendingOrders = [];
      _syncError = null;
      _safeNotifyListeners();
      return;
    }
    await refreshPendingOrders();
  }

  /// Future lanac (mutex) koji garantuje da se sinhronizacije izvršavaju striktno serijski
  Future<void> _syncChain = Future.value();

  bool get isSyncing => _isSyncing;
  String? get syncError => _syncError;
  int get syncedCount => _syncedCount;
  List<PendingOrder> get pendingOrders => List.unmodifiable(_pendingOrders);
  int get pendingCount => _pendingOrders.length;
  bool get hasPendingOrders => _pendingOrders.isNotEmpty;

  SyncManager({
    required OrderQueueService queueService,
    required OrdersService ordersService,
    required ConnectivityService connectivity,
  })  : _queueService = queueService,
        _orderSyncService = OrderSyncService(
          queueService: queueService,
          ordersService: ordersService,
        ),
        _connectivity = connectivity {
    // Sinhronizuj kada se internet vrati
    _connectivity.addListener(_onConnectivityChanged);
    OrderQueueService.addListener(_onQueueChanged);
    refreshPendingOrders();
  }

  void _onConnectivityChanged() {
    if (_connectivity.isOnline) {
      syncPendingOrders();
    }
  }

  void _onQueueChanged() {
    refreshPendingOrders();
  }

  /// Osvežava lokalnu listu pending porudžbina
  Future<void> refreshPendingOrders() async {
    if (_isDisposed) return;
    if (_hasUserScope && _activeUserId == null) {
      _pendingOrders = [];
      _safeNotifyListeners();
      return;
    }
    try {
      final orders = await _queueService.getPendingOrders(
        onlyUnsynced: true,
        buyerId: _hasUserScope ? _activeUserId : null,
      );
      if (_isDisposed) return;
      _pendingOrders = orders;
      _safeNotifyListeners();
    } catch (e) {
      LoggerService.warning('Failed to refresh pending orders list: $e');
    }
  }

  /// Sinhronizuj sve pending porudžbine sa serverom koristeći Future mutex lanac.
  ///
  /// Kada je [forceReachabilityCheck] true (npr. ručni klik na „Pošalji sada“),
  /// pre preskakanja pokreće aktivnu proveru konekcije da razbije offline deadlock.
  Future<void> syncPendingOrders({bool forceReachabilityCheck = false}) async {
    if (_isDisposed) return;

    if (_connectivity.isOffline) {
      if (!forceReachabilityCheck) {
        LoggerService.debug('Sync skipped: connectivity is offline');
        return;
      }
      final reachable = await _connectivity.checkReachability();
      if (_isDisposed || !reachable) {
        LoggerService.debug(
            'Sync skipped: forced reachability check still offline');
        return;
      }
    }

    final task = _syncChain.then((_) => _executeSync());
    _syncChain = task.catchError((_) {});
    return task;
  }

  Future<void> _executeSync() async {
    if (_isDisposed || _connectivity.isOffline) {
      LoggerService.debug('Sync skipped in queue: connectivity is offline');
      return;
    }

    _isSyncing = true;
    _syncError = null;
    _syncedCount = 0;
    _safeNotifyListeners();

    try {
      _syncedCount = await _orderSyncService.syncPendingOrders(
        connectivity: _connectivity,
      );
      if (_isDisposed) return;
      if (_syncedCount > 0) {
        _connectivity.reportNetworkSuccess();
      }
      LoggerService.info('Foreground sync completed',
          extra: {'syncedCount': _syncedCount});
    } catch (e, st) {
      if (_isDisposed) return;
      _syncError = e.toString();
      _connectivity.reportNetworkFailure(e);
      LoggerService.error('Sync failed', e, stackTrace: st);
    } finally {
      if (!_isDisposed) {
        await refreshPendingOrders();
      }
      _isSyncing = false;
      _safeNotifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _connectivity.removeListener(_onConnectivityChanged);
    OrderQueueService.removeListener(_onQueueChanged);
    super.dispose();
  }
}
