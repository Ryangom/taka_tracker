import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../l10n/app_localizations.dart';
import '../../widgets/app_bottom_sheet.dart';
import '../budget/budget_form_sheet.dart';
import '../budget/budget_screen.dart';
import '../ious/iou_form_sheet.dart';
import '../ious/ious_screen.dart';
import '../loans/loan_form_sheet.dart';
import '../loans/loans_screen.dart';
import '../savings/savings_form_sheet.dart';
import '../savings/savings_screen.dart';
import '../todos/todo_form_sheet.dart';
import '../todos/todos_screen.dart';

/// Plan screen — host for the Loans / Savings / Budget / Pabo-Dibo / To-Do tabs.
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
    _tabController = TabController(length: 5, vsync: this)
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

  String _addTooltip(AppLocalizations? l10n) {
    return switch (_tabController.index) {
      0 => l10n?.planAddLoan ?? 'Add Loan',
      1 => l10n?.planAddGoal ?? 'Add Goal',
      2 => l10n?.planAddBudgetLine ?? 'Add Budget Line',
      3 => l10n?.iouAddEntry ?? 'Add Pabo / Dibo',
      _ => 'Add Task',
    };
  }

  void _openAddSheet() {
    final Widget sheet = switch (_tabController.index) {
      0 => const LoanFormSheet(),
      1 => const SavingsFormSheet(),
      2 => const BudgetFormSheet(),
      3 => const IouFormSheet(),
      _ => const TodoFormSheet(),
    };
    unawaited(
      showAppBottomSheet<void>(
        context: context,
        builder: (_) => sheet,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = Localizations.of<AppLocalizations>(context, AppLocalizations);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n?.planTitle ?? 'Plan'),
        actions: [
          IconButton(
            icon: const Icon(Icons.autorenew_rounded),
            tooltip: l10n?.moreRecurring ?? 'Recurring',
            onPressed: () => unawaited(context.push('/recurring')),
          ),
          IconButton(
            icon: const Icon(Icons.add_rounded),
            tooltip: _addTooltip(l10n),
            onPressed: _openAddSheet,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.center,
          tabs: [
            Tab(
              icon: const Icon(Icons.credit_card_outlined),
              text: l10n?.tabLoans ?? 'Loans',
            ),
            Tab(
              icon: const Icon(Icons.savings_outlined),
              text: l10n?.tabSavings ?? 'Savings',
            ),
            Tab(
              icon: const Icon(Icons.donut_small_outlined),
              text: l10n?.tabBudget ?? 'Budget',
            ),
            Tab(
              icon: const Icon(Icons.handshake_outlined),
              text: l10n?.tabPaboDibo ?? 'Pabo/Dibo',
            ),
            const Tab(
              icon: Icon(Icons.checklist_rounded),
              text: 'To-Do',
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          LoansTabBody(),
          SavingsTabBody(),
          BudgetTabBody(),
          IousTabBody(),
          TodosTabBody(),
        ],
      ),
    );
  }
}
