import 'package:flutter/foundation.dart' hide Category;
import 'package:flutter/scheduler.dart';
import '../models/app_error.dart';
import '../models/category.dart';
import 'package:mleko/services/services.dart';

/// Keš kategorija – učitavanje jednom pri startu, deljenje između ekrana.
class CategoriesProvider extends ChangeNotifier {
  final SupabaseService _service;

  CategoriesProvider({required SupabaseService service}) : _service = service;

  List<Category>? _categories;
  List<CategoryGroup>? _groups;
  List<Category> _topCategories = const [];
  List<String> _categoryNames = const [];
  bool _loading = false;
  bool _loaded = false;
  bool _isDisposed = false;
  int _loadGeneration = 0;
  Future<void>? _inFlightLoad;
  AppError? _error;

  SupabaseService get service => _service;
  List<Category>? get categories => _categories;
  List<CategoryGroup>? get groups => _groups;
  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  AppError? get error => _error;

  /// Lista imena kategorija (za chips, filtere) – keširana bez alokacije po pozivu.
  List<String> get categoryNames => _categoryNames;

  /// Top-level kategorije (parent_id == null) – keširane pri učitavanju.
  /// Note: Already sorted from SQL, no need to sort again
  List<Category> get topCategories => _topCategories;

  void _rebuildDerivedCaches() {
    final list = _categories;
    if (list == null || list.isEmpty) {
      _topCategories = const [];
      _categoryNames = const [];
      return;
    }
    _topCategories = List<Category>.unmodifiable(
      list.where((c) => c.parentId == null),
    );
    _categoryNames = List<String>.unmodifiable(
      list.map((c) => c.name),
    );
  }

  /// Sekcije za All Categories screen – uredjen prikaz po grupama
  static const _sectionOrder = [
    'hrana', 'osnove', 'domace', 'sveze', 'pica', 'specijaliteti', 'ostalo',
  ];

  static const _sectionConfig = {
    'hrana':         (icon: 'hrana', emoji: '🥛', label: 'Hrana'),
    'osnove':        (icon: 'osnove', emoji: '🌾', label: 'Osnove za kuhinju'),
    'domace':        (icon: 'domace', emoji: '🍯', label: 'Domaći proizvodi'),
    'sveze':         (icon: 'sveze', emoji: '🍎', label: 'Sveže i prirodno'),
    'pica':          (icon: 'pica', emoji: '🧃', label: 'Pića'),
    'specijaliteti': (icon: 'specijaliteti', emoji: '🍲', label: 'Specijaliteti'),
    'ostalo':        (icon: 'ostalo', emoji: '🎨', label: 'Ostalo'),
  };

  /// Vraća listu (emoji, icon, label, kategorije) za svaku sekciju, u ispravnom redoslijedu.
  List<({String emoji, String icon, String label, List<Category> categories})> get categoriesBySection {
    if (_categories == null) return [];
    final topLevel = _categories!.where((c) => c.parentId == null).toList();
    final bySection = <String, List<Category>>{};
    for (final cat in topLevel) {
      final key = cat.section ?? 'ostalo';
      bySection.putIfAbsent(key, () => []).add(cat);
    }
    return [
      for (final key in _sectionOrder)
        if (bySection.containsKey(key))
          (
            emoji: _sectionConfig[key]?.emoji ?? '📦',
            icon: _sectionConfig[key]?.icon ?? 'ostalo',
            label: _sectionConfig[key]?.label ?? key,
            categories: bySection[key]!,
          ),
    ];
  }

  Future<void> load() async {
    if (_isDisposed || _loaded) return;
    if (_inFlightLoad != null) {
      return _inFlightLoad;
    }
    final generation = _loadGeneration;
    _loading = true;
    _error = null;
    // Defer to avoid calling notifyListeners during a build phase
    // (e.g. when load() is triggered from didChangeDependencies).
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (!_isDisposed && generation == _loadGeneration) {
        notifyListeners();
      }
    });
    final future = () async {
      try {
        final list = await _service.getAllCategories();
        if (_isDisposed || generation != _loadGeneration) return;
        _groups = _buildGroups(list);
        _categories = list;
        _rebuildDerivedCaches();
        _loaded = true;
      } catch (e, st) {
        if (_isDisposed || generation != _loadGeneration) return;
        _error = AppError.from(
          e,
          userMessage: 'Greška pri učitavanju kategorija.',
          stackTrace: st,
        );
        LoggerService.error('Failed to load categories', e, stackTrace: st);
      } finally {
        if (generation == _loadGeneration) {
          _loading = false;
          _inFlightLoad = null;
          if (!_isDisposed) {
            notifyListeners();
          }
        }
      }
    }();
    _inFlightLoad = future;
    return future;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }

  /// Gradi grupe za dropdown: svaka kategorija sa decom = grupa (3 nivoa).
  /// Top-level sa listovima + podkategorije sa svojim listovima (Šunke i pršute, Kobasice, itd.)
  /// Optimized: SQL już sortira, ne trebaju dodatna sortiranja
  List<CategoryGroup> _buildGroups(List<Category> list) {
    final groups = <CategoryGroup>[];
    final byParent = <String?, List<Category>>{};

    // Grupiraj po parent_id (već sortirano iz SQL-a po parent_id, pa po order)
    for (final c in list) {
      byParent.putIfAbsent(c.parentId, () => []).add(c);
    }

    void addGroups(Category? parent) {
      final children = byParent[parent?.id] ?? [];
      if (children.isEmpty && parent != null) return;

      final leaves = <Category>[];
      final withChildren = <Category>[];

      // Podeli decu: ona sa decom i ona bez dece (već su sortirani iz SQL-a)
      for (final c in children) {
        if (byParent.containsKey(c.id) && byParent[c.id]!.isNotEmpty) {
          withChildren.add(c);
        } else {
          leaves.add(c);
        }
      }

      // Dodaj grupu sa listovima (ako postoje)
      if (parent != null && leaves.isNotEmpty) {
        groups.add(CategoryGroup(parent: parent, children: leaves));
      }

      // Rekurzivno obradi kategorije sa decom
      for (final c in withChildren) {
        addGroups(c);
      }
    }

    // Počni sa top-level kategorijama (parent_id == null)
    final topLevel = byParent[null] ?? [];
    for (final top in topLevel) {
      addGroups(top);
    }

    return groups;
  }

  /// Force refresh – korisno posle dodavanja nove kategorije (admin)
  Future<void> refresh() async {
    if (_isDisposed) return;
    _loadGeneration++;
    _inFlightLoad = null;
    _loading = false;
    _loaded = false;
    _categories = null;
    _groups = null;
    _rebuildDerivedCaches();
    await load();
  }

  /// Pronalazi kategoriju po slug-u, ID-u ili normalizovanom nazivu (za deep-linkove).
  Category? findBySlugOrId(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return null;
    final list = _categories ?? const <Category>[];
    if (list.isEmpty) return null;

    final needle = _normalizeSlug(trimmed);
    Category? fallbackChild;

    for (final cat in list) {
      final catSlug = cat.slug?.trim().toLowerCase();
      if (cat.id == trimmed ||
          catSlug == trimmed.toLowerCase() ||
          (catSlug != null && catSlug == needle) ||
          _normalizeSlug(cat.name) == needle) {
        if (cat.parentId == null) return cat;
        fallbackChild ??= cat;
      }
    }
    return fallbackChild;
  }

  static String _normalizeSlug(String value) {
    final lower = value
        .toLowerCase()
        .replaceAll('č', 'c')
        .replaceAll('ć', 'c')
        .replaceAll('ž', 'z')
        .replaceAll('š', 's')
        .replaceAll('đ', 'dj');
    return lower
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
  }

  @visibleForTesting
  void setCategoriesForTesting(List<Category> list) {
    _categories = list;
    _groups = _buildGroups(list);
    _rebuildDerivedCaches();
    _loaded = true;
    _loading = false;
    notifyListeners();
  }
}

