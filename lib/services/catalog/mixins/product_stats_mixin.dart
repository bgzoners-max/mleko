import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../models/user_model.dart';
import '../../../models/product_autoflag.dart';
import '../../../utils/search_utils.dart';
import '../../core/logger_service.dart';
import '../../core/retry_utils.dart';

mixin ProductStatsMixin {
  SupabaseClient get client;

  Future<Map<String, int>> getCategoryCounts({
    required List<String> categoryNames,
    double? minPrice,
    double? maxPrice,
    String? region,
    bool? availableNow,
    String? searchQuery,
    String? excludeSellerId,
  }) async {
    if (categoryNames.isEmpty) return const {};

    final safeSearch = sanitizeProductSearchInput(searchQuery);

    // Jedan GROUP BY RPC poziv umesto N+1 COUNT(*) HTTP zahteva po kategoriji.
    try {
      final params = <String, dynamic>{
        'p_category_names': categoryNames,
        if (region != null && region.isNotEmpty) 'p_region': region,
        if (availableNow == true) 'p_available_now': true,
        if (safeSearch != null) 'p_query': safeSearch,
        if (excludeSellerId != null && excludeSellerId.isNotEmpty)
          'p_exclude_seller_id': excludeSellerId,
        if (minPrice != null) 'p_min_price': minPrice,
        if (maxPrice != null) 'p_max_price': maxPrice,
      };
      final response = await withRetry(
        () => client.rpc('get_product_category_counts', params: params),
      );
      final counts = <String, int>{
        for (final name in categoryNames) name: 0,
      };
      if (response is List) {
        for (final row in response) {
          if (row is Map) {
            final cat = row['category']?.toString();
            final count = (row['product_count'] as num?)?.toInt();
            if (cat != null && count != null && counts.containsKey(cat)) {
              counts[cat] = count;
            }
          }
        }
      }
      return counts;
    } on PostgrestException catch (e) {
      // Fallback na pojedinačne COUNT(*) upite samo ako RPC još ne postoji u okruženju
      if (e.code != 'PGRST202' && e.code != '42883') rethrow;
      LoggerService.warning(
        'get_product_category_counts RPC nedostupan, fallback na COUNT(*) upite',
      );
    }

    final tokens =
        safeSearch != null ? nameSearchTokens(safeSearch) : const <String>[];

    final futures = categoryNames.map((categoryName) async {
      var query = client
          .from('products')
          .select('id')
          .eq('category', categoryName);

      if (excludeSellerId != null && excludeSellerId.isNotEmpty) {
        query = query.neq('seller_id', excludeSellerId);
      }
      if (region != null && region.isNotEmpty) {
        query = query.eq('location', region);
      }
      if (availableNow == true) {
        query = query.eq('available_now', true);
      }
      if (minPrice != null) {
        query = query.gte('price_per_kg', minPrice);
      }
      if (maxPrice != null) {
        query = query.lte('price_per_kg', maxPrice);
      }
      for (final token in tokens) {
        query = query.ilike('name', '%$token%');
      }

      final response = await withRetry(() => query.count(CountOption.exact));
      return MapEntry(categoryName, response.count);
    });

    return Map<String, int>.fromEntries(await Future.wait(futures));
  }

  Future<List<UserModel>> getSellersInRegion(String region) async {
    if (region.isEmpty) return [];
    try {
      final productRows = await client
          .from('products')
          .select('seller_id')
          .eq('location', region);
      final sellerIds = (productRows as List)
          .map((e) => (e as Map)['seller_id']?.toString())
          .whereType<String>()
          .toSet()
          .toList();
      if (sellerIds.isEmpty) return [];
      final profiles = await client
          .from('public_profiles')
          .select()
          .inFilter('id', sellerIds)
          .eq('role', 'seller');
      return (profiles as List)
          .map((e) => UserModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e, st) {
      LoggerService.error('getSellersInRegion failed', e, stackTrace: st);
      return [];
    }
  }

  Future<Map<String, ({double avg, int count})>> getProductRatings() async {
    try {
      final res = await client.rpc('get_product_ratings');
      final map = <String, ({double avg, int count})>{};
      for (final row in res as List) {
        final id = row['product_id']?.toString();
        if (id != null) {
          map[id] = (
            avg: (row['avg_rating'] as num?)?.toDouble() ?? 0,
            count: (row['review_count'] as num?)?.toInt() ?? 0,
          );
        }
      }
      return map;
    } catch (e, st) {
      LoggerService.error('Failed to get product ratings', e, stackTrace: st);
      return {};
    }
  }

  Future<ProductListingAutoflagSummary>
      getMyProductListingAutoflagSummary() async {
    final res = await client.rpc('get_my_product_listing_autoflag_summary');
    final row = (res as List).cast<Map<String, dynamic>>();
    if (row.isEmpty) {
      return const ProductListingAutoflagSummary(
        totalProducts: 0,
        cleanProducts: 0,
        problemProducts: 0,
        problemRatePercent: 0,
      );
    }
    return ProductListingAutoflagSummary.fromJson(row.first);
  }

  Future<List<ProductListingAutoflag>> getMyProductListingAutoflags() async {
    final res = await client.rpc('get_my_product_listing_autoflags');
    return (res as List)
        .map((e) => ProductListingAutoflag.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
