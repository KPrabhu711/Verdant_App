import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/catalog_item.dart';
import '../services/catalog_service.dart';
import '../widgets/resource_card_widget.dart';

class BuyOptionsScreenArgs {
  const BuyOptionsScreenArgs({
    required this.label,
    required this.conditionName,
  });

  final String label;
  final String conditionName;
}

class BuyOptionsScreen extends StatefulWidget {
  const BuyOptionsScreen({super.key, required this.args});

  final BuyOptionsScreenArgs args;

  @override
  State<BuyOptionsScreen> createState() => _BuyOptionsScreenState();
}

class _BuyOptionsScreenState extends State<BuyOptionsScreen> {
  static const String _prefKey = 'prefer_low_cost_organic';

  final CatalogService _catalogService = CatalogService();
  bool _loading = true;
  bool _preferOrganic = false;
  _FilterType _filter = _FilterType.all;
  List<CatalogItem> _resources = const <CatalogItem>[];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final preferOrganic = prefs.getBool(_prefKey) ?? false;
      final resources = await _catalogService.getResourcesForLabel(
        widget.args.label,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _preferOrganic = preferOrganic;
        _resources = resources;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      setState(() {
        _loading = false;
        _resources = const <CatalogItem>[];
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not load catalog. Please try again.'),
        ),
      );
    }
  }

  Future<void> _onPreferenceChanged(bool value) async {
    setState(() {
      _preferOrganic = value;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKey, value);
  }

  @override
  Widget build(BuildContext context) {
    final visibleItems = _applyFilterAndSort(_resources);

    return Scaffold(
      appBar: AppBar(title: Text('Solutions for ${widget.args.conditionName}')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                  child: Column(
                    children: <Widget>[
                      Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.amber.shade200),
                        ),
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'Always follow label instructions. Use PPE. Consult your local agricultural officer before applying pesticides.',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF3B2500),
                                  ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildFilterBar(),
                      const SizedBox(height: 8),
                      Card(
                        child: SwitchListTile.adaptive(
                          value: _preferOrganic,
                          onChanged: _onPreferenceChanged,
                          title: const Text(
                            'Prefer low-cost / organic options first',
                          ),
                          subtitle: const Text(
                            'Saved for future recommendations',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: visibleItems.isEmpty
                      ? const Center(
                          child: Text('No matching resources available.'),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                          itemCount: visibleItems.length,
                          itemBuilder: (context, index) {
                            return ResourceCardWidget(
                              item: visibleItems[index],
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildFilterBar() {
    final entries = <(_FilterType, String)>[
      (_FilterType.all, 'All'),
      (_FilterType.organic, 'Organic'),
      (_FilterType.fertilizer, 'Fertilizer'),
      (_FilterType.trap, 'Trap'),
      (_FilterType.pesticide, 'Pesticide'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: entries
            .map(
              (entry) => Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(entry.$2),
                  selected: _filter == entry.$1,
                  onSelected: (_) {
                    setState(() {
                      _filter = entry.$1;
                    });
                  },
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  List<CatalogItem> _applyFilterAndSort(List<CatalogItem> source) {
    final filtered = source.where((item) {
      switch (_filter) {
        case _FilterType.all:
          return true;
        case _FilterType.organic:
          return item.resourceType == 'biocontrol';
        case _FilterType.fertilizer:
          return item.resourceType == 'fertilizer' ||
              item.resourceType == 'micronutrient';
        case _FilterType.trap:
          return item.resourceType == 'trap';
        case _FilterType.pesticide:
          return item.resourceType == 'pesticide';
      }
    }).toList();

    return _catalogService.sortByPreference(filtered, _preferOrganic);
  }
}

enum _FilterType { all, organic, fertilizer, trap, pesticide }
