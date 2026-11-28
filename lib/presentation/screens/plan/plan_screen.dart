import 'package:flutter/material.dart';

/// Plan screen — host for the Loans / Savings / Budget tabs.
/// Phase 1: tab scaffold with placeholder content. Phase 3 fills each tab.
class PlanScreen extends StatelessWidget {
  const PlanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Plan'),
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.credit_card_outlined), text: 'Loans'),
              Tab(icon: Icon(Icons.savings_outlined), text: 'Savings'),
              Tab(icon: Icon(Icons.donut_small_outlined), text: 'Budget'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _Placeholder('Loans & EMI', 'Phase 3'),
            _Placeholder('Savings Goals', 'Phase 3'),
            _Placeholder('Budget', 'Phase 3'),
          ],
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(subtitle, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
