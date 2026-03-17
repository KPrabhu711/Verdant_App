import 'package:flutter/material.dart';

import '../models/disease_info.dart';

class DiseaseCardWidget extends StatefulWidget {
  const DiseaseCardWidget({
    super.key,
    required this.info,
  });

  final DiseaseInfo info;

  @override
  State<DiseaseCardWidget> createState() => _DiseaseCardWidgetState();
}

class _DiseaseCardWidgetState extends State<DiseaseCardWidget> {
  late final PageController _pageController;
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pages = _buildPages(widget.info);

    return Card(
      child: SizedBox(
        height: 420,
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Expert Guidance',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                    ),
                  ),
                  Text(
                    '${_currentPage + 1}/${pages.length}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                physics: const BouncingScrollPhysics(),
                onPageChanged: (value) {
                  setState(() {
                    _currentPage = value;
                  });
                },
                itemCount: pages.length,
                itemBuilder: (context, index) {
                  return _InsightCard(page: pages[index]);
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List<Widget>.generate(pages.length, (index) {
                  final active = index == _currentPage;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 8,
                    width: active ? 24 : 8,
                    decoration: BoxDecoration(
                      color: active
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.primary.withValues(
                                alpha: 0.25,
                              ),
                      borderRadius: BorderRadius.circular(999),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<_InsightPage> _buildPages(DiseaseInfo info) {
    final prettyType = info.type
        .split('_')
        .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
        .join(' ');

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chemicalBg = isDark ? const Color(0xFF2F2716) : Colors.amber.shade50;
    final chemicalText =
        isDark ? const Color(0xFFFFE7B3) : const Color(0xFF4E3600);
    final safetyBg = isDark ? const Color(0xFF3A1F1F) : Colors.red.shade50;
    final safetyText =
        isDark ? const Color(0xFFFFD0D0) : const Color(0xFF5F1313);

    return <_InsightPage>[
      _InsightPage(
        title: 'What Is This?',
        icon: Icons.info_outline_rounded,
        headerStart: const Color(0xFF1E5B3F),
        headerEnd: const Color(0xFF2D7A54),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              info.displayName,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 10),
            Text(info.causes),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                _Tag(label: 'Crop: ${info.crop.toUpperCase()}'),
                _Tag(label: 'Type: $prettyType'),
              ],
            ),
          ],
        ),
      ),
      _InsightPage(
        title: 'Symptoms To Look For',
        icon: Icons.visibility_rounded,
        headerStart: const Color(0xFF26624E),
        headerEnd: const Color(0xFF2F7B62),
        child: _TextList(items: info.symptoms),
      ),
      _InsightPage(
        title: 'How To Confirm',
        icon: Icons.fact_check_rounded,
        headerStart: const Color(0xFF1F5A66),
        headerEnd: const Color(0xFF2B7180),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(info.howToConfirm),
            const SizedBox(height: 14),
            Text(
              'Season risk',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(info.seasonRisk),
          ],
        ),
      ),
      _InsightPage(
        title: 'Do This Now',
        icon: Icons.flash_on_rounded,
        headerStart: const Color(0xFF3A5F2E),
        headerEnd: const Color(0xFF4C7A3C),
        child: _TextList(items: info.immediateActions),
      ),
      _InsightPage(
        title: 'Treatment Options',
        icon: Icons.medication_liquid_rounded,
        headerStart: const Color(0xFF5D4F1F),
        headerEnd: const Color(0xFF7A6A2A),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'Organic / Biological first',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            _TextList(items: info.treatment.organic),
            if (info.treatment.chemical != null) ...<Widget>[
              const SizedBox(height: 12),
              Text(
                'Chemical option (if needed)',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: chemicalBg,
                  borderRadius: BorderRadius.circular(12),
                  border:
                      Border.all(color: chemicalText.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Active ingredient: ${info.treatment.chemical!.activeIngredient}',
                      style: TextStyle(color: chemicalText),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Formulation: ${info.treatment.chemical!.formulationType}',
                      style: TextStyle(color: chemicalText),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Dosage: ${info.treatment.chemical!.dosage}',
                      style: TextStyle(color: chemicalText),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: safetyBg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: safetyText.withValues(alpha: 0.35)),
              ),
              child: Text(
                'Safety: ${info.safetyNote}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: safetyText,
                    ),
              ),
            ),
          ],
        ),
      ),
      _InsightPage(
        title: 'Prevent + Escalate',
        icon: Icons.shield_moon_rounded,
        headerStart: const Color(0xFF274C5F),
        headerEnd: const Color(0xFF345E73),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'How to prevent next time',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            _TextList(items: info.prevention),
            const SizedBox(height: 12),
            Text(
              'When to call an expert',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 6),
            Text(info.whenToEscalate),
          ],
        ),
      ),
    ];
  }
}

class _InsightPage {
  const _InsightPage({
    required this.title,
    required this.icon,
    required this.headerStart,
    required this.headerEnd,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Color headerStart;
  final Color headerEnd;
  final Widget child;
}

class _InsightCard extends StatelessWidget {
  const _InsightCard({required this.page});

  final _InsightPage page;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Container(
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Theme.of(context).dividerColor.withValues(alpha: 0.35),
          ),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Colors.black26,
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[page.headerStart, page.headerEnd],
                ),
              ),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(page.icon, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      page.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                            letterSpacing: 0.1,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  child: page.child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TextList extends StatelessWidget {
  const _TextList({required this.items});

  final List<String> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Text(
        'No additional details available.',
        style: Theme.of(context).textTheme.bodySmall,
      );
    }

    final bulletColor = Theme.of(context).colorScheme.secondary;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: items
          .map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    margin: const EdgeInsets.only(top: 7),
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: bulletColor,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item)),
                ],
              ),
            ),
          )
          .toList(),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
