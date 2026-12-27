import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/amazon_theme.dart';
import '../core/map_tiles.dart';
import '../core/responsive.dart';
import '../widgets/app_back_button.dart';
import '../widgets/map/seller_map_marker.dart';
import '../widgets/map/seller_map_preview_sheet.dart';
import '../widgets/navigation/desktop_header.dart';

/// Mapa seoskih gazdinstava – prikazuje domaćinstva na mapi sa avatar-pinovima,
/// živim pregledom ponude i geolokacijom.
class SellersMapScreen extends StatefulWidget {
  const SellersMapScreen({super.key});

  @override
  State<SellersMapScreen> createState() => _SellersMapScreenState();
}

class _SellersMapScreenState extends State<SellersMapScreen> {
  static const LatLng _srbijaCentar = LatLng(44.0, 21.0);
  final MapController _mapController = MapController();

  late final Future<List<Map<String, dynamic>>> _sellersFuture;
  bool _locatingUser = false;

  @override
  void initState() {
    super.initState();
    _sellersFuture = Supabase.instance.client
        .from('public_profiles')
        .select(
          'id, farm_name, location, city, lat, lng, profile_image_url, is_verified, seller_story',
        )
        .eq('role', 'seller')
        .not('lat', 'is', null)
        .not('lng', 'is', null);
  }

  static double? _parseDouble(dynamic val) {
    if (val == null) return null;
    if (val is num) return val.toDouble();
    return double.tryParse(val.toString());
  }

  void _fitBounds(List<Map<String, dynamic>> sellers) {
    if (sellers.isEmpty) return;
    final points = sellers
        .map((e) {
          final lat = _parseDouble(e['lat']);
          final lng = _parseDouble(e['lng']);
          if (lat == null || lng == null) return null;
          return LatLng(lat, lng);
        })
        .whereType<LatLng>()
        .toList();

    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 12);
      return;
    }

    final bounds = LatLngBounds.fromPoints(points);
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: bounds,
        padding: const EdgeInsets.all(48),
      ),
    );
  }

  Future<void> _goToMyLocation() async {
    setState(() => _locatingUser = true);
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.medium,
            timeLimit: Duration(seconds: 10),
          ),
        );
        _mapController.move(LatLng(pos.latitude, pos.longitude), 12);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Prikazana vaša trenutna lokacija.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Dozvola za geolokaciju nije odobrena.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Greška pri određivanju lokacije.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _locatingUser = false);
    }
  }

  void _showSellerPreview(BuildContext context, Map<String, dynamic> seller) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AmazonColors.getCardSurface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (_) => SellerMapPreviewSheet(seller: seller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = Breakpoints.isDesktop(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: isDesktop
          ? null
          : AppBar(
              leading: const AppBackButton(fallbackRoute: '/'),
              title: const Text('Seoska gazdinstva na mapi'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.center_focus_strong),
                  tooltip: 'Prikaži sva gazdinstva',
                  onPressed: () async {
                    final list = await _sellersFuture;
                    _fitBounds(list);
                  },
                ),
                const AppHomeButton(),
              ],
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _locatingUser ? null : _goToMyLocation,
        tooltip: 'Moja lokacija',
        backgroundColor: isDark ? AmazonColors.darkCard : AmazonColors.darkNavy,
        foregroundColor: AmazonColors.amberLight,
        child: _locatingUser
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AmazonColors.amberLight,
                ),
              )
            : const Icon(Icons.my_location_rounded),
      ),
      body: Column(
        children: [
          if (isDesktop) const DesktopHeader(isStandalone: true),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _sellersFuture,
              builder: (context, snap) {
                if (snap.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.error_outline,
                            size: 48,
                            color: Colors.red.shade400,
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Greška pri učitavanju: ${snap.error}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AmazonColors.getTextSecondary(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snap.data ?? [];

                if (list.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.map_outlined,
                          size: 64,
                          color: AmazonColors.getTextSecondary(context),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Još uvek nema ucrtanih gazdinstava na mapi',
                          style: TextStyle(
                            color: AmazonColors.getTextSecondary(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Gazdinstva mogu dodati koordinate u svom profilu',
                          style: TextStyle(
                            color: AmazonColors.getTextSecondary(context),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final validSellers = list.where((e) {
                  final lat = _parseDouble(e['lat']);
                  final lng = _parseDouble(e['lng']);
                  return lat != null && lng != null;
                }).toList();

                final markers = validSellers.map((e) {
                  final lat = _parseDouble(e['lat'])!;
                  final lng = _parseDouble(e['lng'])!;
                  final farmName =
                      (e['farm_name'] ?? e['location'] ?? '').toString();

                  return Marker(
                    point: LatLng(lat, lng),
                    width: 140,
                    height: 76,
                    // U flutter_map-u Alignment.topCenter postavlja ceo okvir markera
                    // IZNAD koordinate, tako da donji vrh strelice pina tačno leži na
                    // LatLng tački na svakom nivou zuma (bez pomeranja ka jugu pri odzumiranju).
                    alignment: Alignment.topCenter,
                    child: SellerMapMarker(
                      farmName: farmName,
                      imageUrl: e['profile_image_url'] as String?,
                      isVerified: e['is_verified'] == true,
                      onTap: () => _showSellerPreview(context, e),
                    ),
                  );
                }).toList();

                return Stack(
                  children: [
                    FlutterMap(
                      mapController: _mapController,
                      options: const MapOptions(
                        initialCenter: _srbijaCentar,
                        initialZoom: 6.7,
                      ),
                      children: [
                        AppMapTiles.buildTileLayer(),
                        AppMapTiles.buildSerbiaBorderLayer(),
                        MarkerLayer(markers: markers),
                        AppMapTiles.buildAttribution(),
                      ],
                    ),
                    Positioned(
                      top: isDesktop ? 16 : 12,
                      left: isDesktop ? 20 : 12,
                      child: _buildMapOverlayPill(
                        context,
                        validSellers,
                        compact: !isDesktop,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapOverlayPill(
    BuildContext context,
    List<Map<String, dynamic>> sellers, {
    required bool compact,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 16,
        vertical: compact ? 7 : 10,
      ),
      decoration: BoxDecoration(
        color: (isDark ? AmazonColors.darkCard : Colors.white)
            .withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AmazonColors.getBorder(context),
        ),
        boxShadow: AmazonColors.getCardShadow(context),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 24 : 28,
            height: compact ? 24 : 28,
            decoration: BoxDecoration(
              color: AmazonColors.darkNavy,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.storefront_rounded,
              color: AmazonColors.amberLight,
              size: compact ? 14 : 16,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            compact
                ? '${sellers.length} gazdinstava'
                : '${sellers.length} seoskih gazdinstava',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: compact ? 12 : 13,
              color: AmazonColors.getTextPrimary(context),
            ),
          ),
          SizedBox(width: compact ? 10 : 14),
          FilledButton.tonalIcon(
            style: FilledButton.styleFrom(
              padding: EdgeInsets.symmetric(
                horizontal: compact ? 9 : 12,
                vertical: 6,
              ),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: () => _fitBounds(sellers),
            icon: const Icon(Icons.center_focus_strong, size: 15),
            label: Text(
              compact ? 'Sva' : 'Centriraj sve',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
