import 'package:flutter_test/flutter_test.dart';
import 'package:backline/features/finances/finances_repository.dart';

Finance fin(String kind, double amount, {String? by, String? to}) => Finance(
      id: 'x', kind: kind, label: 'l', amount: amount, currency: 'EUR',
      paidBy: by, paidTo: to, happenedAt: '2026-12-20',
    );

void main() {
  const members = [
    (id: 'm1', name: 'Laurent'),
    (id: 'm2', name: 'Sam'),
  ];

  test('dépense payée par m1 -> solde +50 pour m1', () {
    final b = computeBalances([fin('expense', 50, by: 'm1')], members);
    expect(b.firstWhere((x) => x.memberId == 'm1').balance, 50);
    expect(b.firstWhere((x) => x.memberId == 'm2').balance, 0);
  });

  test('remboursement annule la dépense', () {
    final b = computeBalances([
      fin('expense', 50, by: 'm1'),
      fin('reimbursement', 50, by: 'm2', to: 'm1'),
    ], members);
    expect(b.firstWhere((x) => x.memberId == 'm1').balance, 0);
    expect(b.firstWhere((x) => x.memberId == 'm2').balance, -50);
  });

  test('recette = trésorerie détenue', () {
    final b = computeBalances([fin('income', 100, by: 'm2')], members);
    expect(b.firstWhere((x) => x.memberId == 'm2').balance, 100);
  });

  test('groupCash = incomes - expenses', () {
    expect(groupCash([
      fin('income', 200, by: 'm2'),
      fin('expense', 80, by: 'm1'),
      fin('reimbursement', 80, by: 'm2', to: 'm1'),
    ]), 120);
  });
}
