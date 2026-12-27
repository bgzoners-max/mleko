/// Offline baza približnih koordinata srpskih gradova i opština.
///
/// Koristi se kao automatski fallback kada prodavac unese grad ili mesto,
/// a nije ručno postavio pin na mapi — čime gazdinstvo odmah postaje
/// vidljivo na mapi seoskih gazdinstava (`/sellers-map`).
class SerbianCityCoordinates {
  const SerbianCityCoordinates._();

  static const Map<int, String> _cyrillicCodePointMap = {
    0x0430: 'a', 0x0431: 'b', 0x0432: 'v', 0x0433: 'g', 0x0434: 'd',
    0x0452: 'dj', 0x0435: 'e', 0x0436: 'z', 0x0437: 'z', 0x0438: 'i',
    0x0458: 'j', 0x043A: 'k', 0x043B: 'l', 0x0459: 'lj', 0x043C: 'm',
    0x043D: 'n', 0x045A: 'nj', 0x043E: 'o', 0x043F: 'p', 0x0440: 'r',
    0x0441: 's', 0x0442: 't', 0x045B: 'c', 0x0443: 'u', 0x0444: 'f',
    0x0445: 'h', 0x0446: 'c', 0x0447: 'c', 0x045F: 'dz', 0x0448: 's',
  };

  static const Map<String, ({double lat, double lng})> _cities = {
    // Beograd i prigradske opštine
    'beograd': (lat: 44.8176, lng: 20.4633),
    'novi beograd': (lat: 44.8125, lng: 20.4140),
    'zemun': (lat: 44.8431, lng: 20.4011),
    'obrenovac': (lat: 44.6544, lng: 20.2006),
    'mladenovac': (lat: 44.4367, lng: 20.6939),
    'lazarevac': (lat: 44.3836, lng: 20.2581),
    'sopot': (lat: 44.5194, lng: 20.5744),
    'grocka': (lat: 44.6714, lng: 20.7172),
    'barajevo': (lat: 44.5789, lng: 20.4183),
    'surcin': (lat: 44.7931, lng: 20.2803),

    // Vojvodina
    'novi sad': (lat: 45.2671, lng: 19.8335),
    'subotica': (lat: 46.1005, lng: 19.6651),
    'zrenjanin': (lat: 45.3816, lng: 20.3829),
    'pancevo': (lat: 44.8708, lng: 20.6403),
    'glogonj': (lat: 44.9892, lng: 20.5300),
    'sombor': (lat: 45.7742, lng: 19.1122),
    'kikinda': (lat: 45.8297, lng: 20.4653),
    'sremska mitrovica': (lat: 44.9764, lng: 19.6122),
    'vrsac': (lat: 45.1167, lng: 21.3036),
    'ruma': (lat: 45.0081, lng: 19.8222),
    'indjija': (lat: 45.0481, lng: 20.0814),
    'stara pazova': (lat: 44.9850, lng: 20.1608),
    'nova pazova': (lat: 44.9436, lng: 20.2206),
    'backa palanka': (lat: 45.2508, lng: 19.3886),
    'vrbas': (lat: 45.5714, lng: 19.6408),
    'becej': (lat: 45.6163, lng: 20.0333),
    'senta': (lat: 45.9275, lng: 20.0772),
    'kula': (lat: 45.6064, lng: 19.5275),
    'apatin': (lat: 45.6711, lng: 18.9847),
    'temerin': (lat: 45.4086, lng: 19.8892),
    'sremski karlovci': (lat: 45.2033, lng: 19.9344),
    'sid': (lat: 45.1283, lng: 19.2264),
    'kovin': (lat: 44.7475, lng: 20.9761),
    'bela crkva': (lat: 44.8975, lng: 21.4172),
    'backa topola': (lat: 45.8153, lng: 19.6317),
    'kanjiza': (lat: 46.0667, lng: 20.0500),
    'ada': (lat: 45.7986, lng: 20.1258),
    'futog': (lat: 45.2392, lng: 19.7131),

    // Zapadna Srbija i Šumadija
    'kragujevac': (lat: 44.0128, lng: 20.9114),
    'cacak': (lat: 43.8914, lng: 20.3497),
    'kraljevo': (lat: 43.7258, lng: 20.6894),
    'uzice': (lat: 43.8586, lng: 19.8488),
    'valjevo': (lat: 44.2751, lng: 19.8982),
    'sabac': (lat: 44.7467, lng: 19.6900),
    'loznica': (lat: 44.5333, lng: 19.2258),
    'novi pazar': (lat: 43.1367, lng: 20.5122),
    'sjenica': (lat: 43.2731, lng: 20.0017),
    'prijepolje': (lat: 43.3886, lng: 19.6458),
    'priboj': (lat: 43.5825, lng: 19.5256),
    'nova varos': (lat: 43.4606, lng: 19.8114),
    'zlatibor': (lat: 43.7286, lng: 19.7003),
    'cajetina': (lat: 43.7497, lng: 19.7136),
    'arilje': (lat: 43.7531, lng: 20.0956),
    'ivanjica': (lat: 43.5811, lng: 20.2297),
    'pozega': (lat: 43.8461, lng: 20.0369),
    'bajina basta': (lat: 43.9708, lng: 19.5675),
    'gornji milanovac': (lat: 44.0244, lng: 20.4614),
    'arandjelovac': (lat: 44.3069, lng: 20.5600),
    'topola': (lat: 44.2536, lng: 20.6789),
    'jagodina': (lat: 43.9771, lng: 21.2612),
    'cuprija': (lat: 43.9275, lng: 21.3700),
    'paracin': (lat: 43.8608, lng: 21.4078),
    'svilajnac': (lat: 44.2314, lng: 21.1967),
    'despotovac': (lat: 44.0933, lng: 21.4414),
    'krusevac': (lat: 43.5800, lng: 21.3339),
    'trstenik': (lat: 43.6169, lng: 21.0025),
    'aleksandrovac': (lat: 43.4578, lng: 21.0469),
    'vrnjacka banja': (lat: 43.6214, lng: 20.8964),
    'brus': (lat: 43.3814, lng: 21.0339),
    'raka': (lat: 43.2856, lng: 20.6156),
    'raska': (lat: 43.2856, lng: 20.6156),
    'tutin': (lat: 42.9903, lng: 20.3314),
    'ub': (lat: 44.4547, lng: 20.0744),
    'mionica': (lat: 44.2508, lng: 20.0886),
    'kosjeric': (lat: 43.9936, lng: 19.9086),
    'lucani': (lat: 43.8603, lng: 20.1369),
    'bogatic': (lat: 44.8364, lng: 19.4806),
    'krupanj': (lat: 44.3656, lng: 19.3619),
    'ljubovija': (lat: 44.1894, lng: 19.3767),

    // Istočna i Južna Srbija
    'smederevo': (lat: 44.6628, lng: 20.9275),
    'smederevska palanka': (lat: 44.3656, lng: 20.9589),
    'velika plana': (lat: 44.3347, lng: 21.0772),
    'pozarevac': (lat: 44.6213, lng: 21.1878),
    'petrovac na mlavi': (lat: 44.3775, lng: 21.4194),
    'veliko gradiste': (lat: 44.7658, lng: 21.5197),
    'golubac': (lat: 44.6525, lng: 21.6308),
    'bor': (lat: 44.0749, lng: 22.0959),
    'zajecar': (lat: 43.9036, lng: 22.2641),
    'negotin': (lat: 44.2264, lng: 22.5308),
    'kladovo': (lat: 44.6067, lng: 22.6131),
    'majdanpek': (lat: 44.4275, lng: 21.9461),
    'knjazevac': (lat: 43.5664, lng: 22.2569),
    'sokobanja': (lat: 43.6439, lng: 21.8736),
    'nis': (lat: 43.3209, lng: 21.8958),
    'aleksinac': (lat: 43.5383, lng: 21.7047),
    'pirot': (lat: 43.1531, lng: 22.5861),
    'dimitrovgrad': (lat: 43.0167, lng: 22.7833),
    'bela palanka': (lat: 43.2167, lng: 22.3106),
    'leskovac': (lat: 42.9981, lng: 21.9461),
    'vlasotince': (lat: 42.9656, lng: 22.1292),
    'lebane': (lat: 42.9261, lng: 21.7389),
    'prokuplje': (lat: 43.2342, lng: 21.5881),
    'kursumlija': (lat: 43.1394, lng: 21.2731),
    'blace': (lat: 43.2939, lng: 21.2875),
    'vranje': (lat: 42.5514, lng: 21.9003),
    'bujanovac': (lat: 42.4603, lng: 21.7664),
    'surdulica': (lat: 42.6922, lng: 22.1706),
    'vladicin han': (lat: 42.7072, lng: 22.0642),
    'bosilegrad': (lat: 42.5011, lng: 22.4728),
  };

  /// Normalizuje naziv mesta (lowercase, ćirilica → latinica, bez dijakritika).
  static String normalize(String raw) {
    final lower = raw.trim().toLowerCase();
    final sb = StringBuffer();
    for (final rune in lower.runes) {
      final cyr = _cyrillicCodePointMap[rune];
      if (cyr != null) {
        sb.write(cyr);
        continue;
      }
      switch (rune) {
        case 0x0161: // š
          sb.write('s');
        case 0x0111: // đ
          sb.write('dj');
        case 0x010D: // č
        case 0x0107: // ć
          sb.write('c');
        case 0x017E: // ž
          sb.write('z');
        default:
          sb.writeCharCode(rune);
      }
    }
    return sb
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  /// Vraća približne koordinate za uneti grad/lokaciju ili `null` ako nema poklapanja.
  ///
  /// Podržava i složene unose poput `"Gornji Milanovac Klatičevo"` ili `"Sopot/Sibnica"`.
  static ({double lat, double lng})? resolve(String? rawLocation) {
    if (rawLocation == null || rawLocation.trim().isEmpty) return null;
    final normalized = normalize(rawLocation);
    if (normalized.isEmpty) return null;

    final exact = _cities[normalized];
    if (exact != null) return exact;

    // Traži najduži naziv grada koji se pojavljuje na granici reči
    // (npr. "novi beograd" pre "beograd", "gornji milanovac" u "gornji milanovac klaticevo").
    final padded = ' $normalized ';
    String? bestKey;
    for (final key in _cities.keys) {
      if (padded.contains(' $key ')) {
        if (bestKey == null || key.length > bestKey.length) {
          bestKey = key;
        }
      }
    }
    return bestKey != null ? _cities[bestKey] : null;
  }
}
