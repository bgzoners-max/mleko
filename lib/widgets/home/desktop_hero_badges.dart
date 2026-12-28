import 'package:flutter/material.dart';

import '../../core/design_system.dart';

/// Sezonski pečat u gornjem uglu desktop hero banera.
class DesktopHeroSeasonalTag extends StatelessWidget {
  const DesktopHeroSeasonalTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: -12 * 0.0174533, // -12° u radijanima
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AmazonColors.amber,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.3),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: AmazonColors.amber.withValues(alpha: 0.4),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              size: 14,
              color: Colors.white,
            ),
            SizedBox(width: 6),
            Text(
              'SEZONSKA PONUDA',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3 stuba poverenja prikazana u donjem delu desktop hero banera.
class DesktopHeroTrustBadges extends StatelessWidget {
  final bool isCompactDesktop;

  const DesktopHeroTrustBadges({
    super.key,
    required this.isCompactDesktop,
  });

  static const _pillars = [
    _TrustPillarData(
      icon: Icons.eco_outlined,
      title: '100% Prirodno & Domaće',
      subtitle: 'Bez industrijskih dodataka, tradicija i pravi domaći ukus',
    ),
    _TrustPillarData(
      icon: Icons.handshake_outlined,
      title: 'Direktno od Proizvođača',
      subtitle: 'Bez posrednika – podrška vrednim porodičnim gazdinstvima',
    ),
    _TrustPillarData(
      icon: Icons.local_shipping_outlined,
      title: 'Dostava ili Lično Preuzimanje',
      subtitle: 'Sveže na kućnu adresu ili direktan dogovor sa domaćinom',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (isCompactDesktop) {
      return Column(
        children: _pillars
            .map(
              (p) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildTrustItem(p),
              ),
            )
            .toList(),
      );
    }

    return Row(
      children: _pillars.map((p) => Expanded(child: _buildTrustItem(p))).toList(),
    );
  }

  Widget _buildTrustItem(_TrustPillarData data) {
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AmazonColors.amber.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AmazonColors.amberLight.withValues(alpha: 0.45),
                width: 1.0,
              ),
            ),
            child: Icon(
              data.icon,
              size: 20,
              color: AmazonColors.amberLight,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  data.title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.1,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  data.subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: Colors.white.withValues(alpha: 0.8),
                    height: 1.25,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _TrustPillarData {
  final IconData icon;
  final String title;
  final String subtitle;

  const _TrustPillarData({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
}
