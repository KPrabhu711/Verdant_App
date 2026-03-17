import 'dart:convert';

import 'package:flutter/services.dart';

import '../config/app_constants.dart';
import '../models/catalog_item.dart';

class CatalogService {
  static List<CatalogItem>? _catalog;
  static Map<String, CatalogItem>? _catalogById;

  Future<void> preload() async {
    if (_catalog != null && _catalogById != null) {
      return;
    }

    final jsonString = await rootBundle.loadString(AppConstants.catalogPath);
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('catalog.json must be an object');
    }

    final resources = decoded['resources'];
    if (resources is! List) {
      throw const FormatException('catalog.json missing resources list');
    }

    final parsed = resources
        .whereType<Map<String, dynamic>>()
        .map(CatalogItem.fromJson)
        .where((item) => item.resourceId.isNotEmpty)
        .toList();

    _catalog = parsed;
    _catalogById = <String, CatalogItem>{
      for (final item in parsed) item.resourceId: item,
    };
  }

  Future<List<CatalogItem>> getResourcesForLabel(String label) async {
    await preload();
    final catalog = _catalog ?? const <CatalogItem>[];
    final byId = _catalogById ?? const <String, CatalogItem>{};

    final normalized = _normalizeLabel(label);
    final canonical = _labelAliasMap[normalized] ?? normalized;
    final recommendedIds = _labelResourceMap[canonical];

    if (recommendedIds == null || recommendedIds.isEmpty) {
      final all = List<CatalogItem>.from(catalog);
      all.sort((a, b) {
        final typeCompare = a.resourceType.compareTo(b.resourceType);
        if (typeCompare != 0) {
          return typeCompare;
        }
        return a.nameGeneric.compareTo(b.nameGeneric);
      });
      return all;
    }

    final recommended = <CatalogItem>[];
    for (final id in recommendedIds) {
      final item = byId[id];
      if (item != null) {
        recommended.add(item);
      }
    }

    return recommended;
  }

  List<CatalogItem> sortByPreference(
    List<CatalogItem> items,
    bool preferLowCostOrganic,
  ) {
    final sorted = List<CatalogItem>.from(items);
    if (!preferLowCostOrganic) {
      return sorted;
    }

    sorted.sort((a, b) {
      final organicPriorityA = a.isOrganic ? 0 : 1;
      final organicPriorityB = b.isOrganic ? 0 : 1;
      final organicCompare = organicPriorityA.compareTo(organicPriorityB);
      if (organicCompare != 0) {
        return organicCompare;
      }

      final costCompare = _extractMinPrice(
        a.priceRangeInr,
      ).compareTo(_extractMinPrice(b.priceRangeInr));
      if (costCompare != 0) {
        return costCompare;
      }

      return a.nameGeneric.compareTo(b.nameGeneric);
    });

    return sorted;
  }

  int _extractMinPrice(String text) {
    final matches = RegExp(r'\d+(?:,\d{3})*(?:\.\d+)?').allMatches(text);
    if (matches.isEmpty) {
      return 999999;
    }

    final values = matches
        .map((match) => match.group(0)?.replaceAll(',', '') ?? '')
        .map(int.tryParse)
        .whereType<int>();

    if (values.isEmpty) {
      return 999999;
    }

    return values.reduce((value, element) => value < element ? value : element);
  }

  String _normalizeLabel(String raw) {
    final lower = raw.toLowerCase();
    final underscored = lower.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    final compact = underscored.replaceAll(RegExp(r'_+'), '_');
    return compact.replaceAll(RegExp(r'^_|_$'), '');
  }

  static const Map<String, List<String>> _labelResourceMap = {
    // Rice model labels
    'bacterial_leaf_blight': ['copper_fungicide', 'bordeaux_mixture'],
    'brown_spot': ['copper_fungicide', 'zinc_sulphate'],
    'healthy': ['neem_oil', 'trichoderma'],
    'leaf_blast': ['copper_fungicide', 'trichoderma', 'bordeaux_mixture'],
    'leaf_scald': ['copper_fungicide', 'bordeaux_mixture'],
    'narrow_brown_spot': ['copper_fungicide', 'zinc_sulphate'],
    'neck_blast': ['copper_fungicide', 'trichoderma', 'bordeaux_mixture'],
    'rice_hispa': ['yellow_sticky_trap', 'neem_oil'],
    'sheath_blight': ['trichoderma', 'copper_fungicide'],
    'tungro': ['yellow_sticky_trap', 'neem_oil'],
  };

  static const Map<String, String> _labelAliasMap = {
    // Rice-only model aliases.
    'normal': 'healthy',
    'rice_healthy': 'healthy',
    'rice_blast': 'leaf_blast',
    'blast': 'leaf_blast',
    'neckblast': 'neck_blast',
    'leafblast': 'leaf_blast',
    'leafscald': 'leaf_scald',
    'narrowbrownspot': 'narrow_brown_spot',
    'rice_brown_spot': 'brown_spot',
    'rice_brownspot': 'brown_spot',
    'rice_tungro': 'tungro',
    'rice_bacterial_blight': 'bacterial_leaf_blight',
    'bacterial_leaf_streak': 'bacterial_leaf_blight',
    'bacterial_panicle_blight': 'bacterial_leaf_blight',
    'hispa': 'rice_hispa',
  };
}
