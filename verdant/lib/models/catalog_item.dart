class CatalogItem {
  const CatalogItem({
    required this.resourceId,
    required this.resourceType,
    required this.nameGeneric,
    required this.whatItDoes,
    required this.commonPackSizes,
    required this.usageUnits,
    required this.priceRangeInr,
    required this.availabilityTags,
    required this.notes,
    required this.purchaseLinks,
  });

  final String resourceId;
  final String resourceType;
  final String nameGeneric;
  final String whatItDoes;
  final List<String> commonPackSizes;
  final String usageUnits;
  final String priceRangeInr;
  final List<String> availabilityTags;
  final String notes;
  final List<PurchaseLink> purchaseLinks;

  bool get isOrganic => resourceType == 'biocontrol';

  factory CatalogItem.fromJson(Map<String, dynamic> json) {
    List<String> toStringList(dynamic value) {
      if (value is List) {
        return value.map((item) => item.toString()).toList();
      }
      return const <String>[];
    }

    return CatalogItem(
      resourceId: (json['resource_id'] as String?)?.trim() ?? '',
      resourceType: (json['resource_type'] as String?)?.trim() ?? 'general',
      nameGeneric: (json['name_generic'] as String?)?.trim() ?? 'Unknown',
      whatItDoes: (json['what_it_does'] as String?)?.trim() ?? '',
      commonPackSizes: toStringList(json['common_pack_sizes']),
      usageUnits: (json['usage_units'] as String?)?.trim() ?? '',
      priceRangeInr: (json['price_range_inr'] as String?)?.trim() ?? '-',
      availabilityTags: toStringList(json['availability_tags']),
      notes: (json['notes'] as String?)?.trim() ?? '',
      purchaseLinks: _parsePurchaseLinks(json['purchase_links']),
    );
  }

  static List<PurchaseLink> _parsePurchaseLinks(dynamic value) {
    if (value is! List) {
      return const <PurchaseLink>[];
    }

    final links = value
        .whereType<Map<String, dynamic>>()
        .map(PurchaseLink.fromJson)
        .where((item) => item.label.isNotEmpty && item.url.isNotEmpty)
        .toList();

    return links;
  }
}

class PurchaseLink {
  const PurchaseLink({
    required this.label,
    required this.url,
  });

  final String label;
  final String url;

  factory PurchaseLink.fromJson(Map<String, dynamic> json) {
    return PurchaseLink(
      label: (json['label'] as String?)?.trim() ?? '',
      url: (json['url'] as String?)?.trim() ?? '',
    );
  }
}
