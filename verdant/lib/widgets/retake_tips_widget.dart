import 'package:flutter/material.dart';

class RetakeTipsWidget extends StatelessWidget {
  const RetakeTipsWidget({super.key, this.title = 'Retake Tips'});

  final String title;

  @override
  Widget build(BuildContext context) {
    final tips = <_TipItem>[
      const _TipItem(icon: Icons.phonelink_lock_rounded, label: 'Hold steady'),
      const _TipItem(icon: Icons.wb_sunny_outlined, label: 'Good lighting'),
      const _TipItem(icon: Icons.filter_1_rounded, label: 'One leaf only'),
      const _TipItem(icon: Icons.center_focus_strong, label: 'Close-up shot'),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              title,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              itemCount: tips.length,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                childAspectRatio: 2.6,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
              ),
              itemBuilder: (context, index) {
                final tip = tips[index];
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: <Widget>[
                      Icon(tip.icon, color: Colors.green.shade700, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          tip.label,
                          style: Theme.of(context)
                              .textTheme
                              .bodySmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TipItem {
  const _TipItem({required this.icon, required this.label});

  final IconData icon;
  final String label;
}
