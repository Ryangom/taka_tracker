import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../budget/budget_form_sheet.dart';
import '../budget/budget_screen.dart';
import '../loans/loan_form_sheet.dart';
import '../loans/loans_screen.dart';
import '../savings/savings_form_sheet.dart';
import '../savings/savings_screen.dart';

/// Plan screen — host for the Loans / Savings / Budget tabs.
class PlanScreen extends StatefulWidget {
  const PlanScreen({super.key});

  @override
  State<PlanScreen> createState() => _PlanScreenState();
}

class _PlanScreenState extends State<PlanScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  String get _addTooltip {
    return switch (_tabController.index) {
      0 => 'Add Loan',
      1 => 'Add Goal',
      _ => 'Add Budget Line',
    };
  }

  void _openAddSheet() {
    final Widget sheet = switch (_tabController.index) {
      0 => const LoanFormSheet(),
      1 => const SavingsFormSheet(),
      _ => const BudgetFormSheet(),
    };
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
          child: sheet,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Plan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.autorenew_rounded),
            tooltip: 'Recurring',
            onPressed: () => unawaited(context.push('/recurring')),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: _addTooltip,
            onPressed: _openAddSheet,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.credit_card_outlined), text: 'Loans'),
            Tab(icon: Icon(Icons.savings_outlined), text: 'Savings'),
            Tab(icon: Icon(Icons.donut_small_outlined), text: 'Budget'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          LoansTabBody(),
          SavingsTabBody(),
          BudgetTabBody(),
        ],
      ),
    );
  }
}
