import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/catalog_item.dart';

class ResourceCardWidget extends StatelessWidget {
  const ResourceCardWidget({super.key, required this.item});

  final CatalogItem item;

  @override
  Widget build(BuildContext context) {
    final purchaseLinks = item.purchaseLinks.isNotEmpty
        ? item.purchaseLinks
        : _fallbackPurchaseLinks(item.nameGeneric);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    item.nameGeneric,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                Chip(
                  label: Text(_prettyType(item.resourceType)),
                  backgroundColor: _typeColor(
                    item.resourceType,
                  ).withValues(alpha: 0.18),
                  labelStyle: TextStyle(
                    color: _typeColor(item.resourceType),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(item.whatItDoes, maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 10),
            Text(
              'Dosage: ${item.usageUnits}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text('Pack sizes: ${item.commonPackSizes.join(', ')}'),
            Text('Price: ${item.priceRangeInr}'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: item.availabilityTags
                  .map(
                    (tag) => Chip(
                      label: Text(_prettyTag(tag)),
                      visualDensity: VisualDensity.compact,
                    ),
                  )
                  .toList(),
            ),
            if (purchaseLinks.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Buy options',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: purchaseLinks
                    .map(
                      (link) => OutlinedButton.icon(
                        onPressed: () => _openPurchaseLink(context, link),
                        icon: Icon(_iconForLink(link.label), size: 18),
                        label: Text(link.label),
                      ),
                    )
                    .toList(),
              ),
            ],
            const SizedBox(height: 10),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Notes'),
              childrenPadding: const EdgeInsets.only(bottom: 6),
              children: <Widget>[Text(item.notes)],
            ),
          ],
        ),
      ),
    );
  }

  Color _typeColor(String type) {
    switch (type) {
      case 'biocontrol':
        return Colors.green.shade700;
      case 'fertilizer':
      case 'micronutrient':
        return Colors.blue.shade700;
      case 'trap':
        return Colors.orange.shade800;
      case 'pesticide':
        return Colors.red.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  String _prettyType(String type) {
    if (type == 'biocontrol') {
      return 'Organic';
    }
    if (type == 'micronutrient') {
      return 'Micronutrient';
    }
    return '${type[0].toUpperCase()}${type.substring(1)}';
  }

  String _prettyTag(String tag) {
    return tag
        .split('_')
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');
  }

  List<PurchaseLink> _fallbackPurchaseLinks(String productName) {
    final encodedSearch = Uri.encodeQueryComponent(
      '$productName buy online India agriculture',
    );

    return <PurchaseLink>[
      PurchaseLink(
        label: 'Buy Online',
        url: 'https://www.google.com/search?q=$encodedSearch',
      ),
    ];
  }

  Future<void> _openPurchaseLink(
    BuildContext context,
    PurchaseLink link,
  ) async {
    final uri = Uri.tryParse(link.url);
    if (uri == null) {
      if (!context.mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invalid link for ${link.label}')),
      );
      return;
    }

    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open ${link.label}.')),
      );
    }
  }

  IconData _iconForLink(String label) {
    final value = label.toLowerCase();
    if (value.contains('call') || value.contains('phone')) {
      return Icons.call_rounded;
    }
    if (value.contains('whatsapp')) {
      return Icons.chat_rounded;
    }
    return Icons.open_in_new_rounded;
  }
}
