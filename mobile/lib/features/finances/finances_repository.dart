// ---------------------------------------------------------------------------
// Finances du groupe (miroir web /finances) : mouvements expense/income/
// reimbursement + soldes par membre. Le solde positif = le groupe doit au
// membre / il détient de la trésorerie du groupe.
// ---------------------------------------------------------------------------

import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/group_scope.dart';
import '../../core/supabase.dart';


class Finance {
  final String id;
  final String kind; // expense | income | reimbursement
  final String label;
  final double amount;
  final String currency;
  final String? paidBy;
  final String? paidByName;
  final String? paidTo;
  final String? paidToName;
  final String? eventId;
  final String? category;
  final String happenedAt;

  const Finance({
    required this.id,
    required this.kind,
    required this.label,
    required this.amount,
    required this.currency,
    this.paidBy,
    this.paidByName,
    this.paidTo,
    this.paidToName,
    this.eventId,
    this.category,
    required this.happenedAt,
  });

  factory Finance.fromJson(Map<String, dynamic> j) => Finance(
    id: j['id'] as String,
    kind: j['kind'] as String,
    label: j['label'] as String,
    amount: (j['amount'] as num).toDouble(),
    currency: (j['currency'] as String?) ?? 'EUR',
    paidBy: j['paid_by'] as String?,
    paidByName: (j['payer'] as Map?)?['name'] as String?,
    paidTo: j['paid_to'] as String?,
    paidToName: (j['payee'] as Map?)?['name'] as String?,
    eventId: j['event_id'] as String?,
    category: j['category'] as String?,
    happenedAt: j['happened_at'] as String,
  );
}

class MemberBalance {
  final String memberId;
  final String name;
  final double balance;
  const MemberBalance(this.memberId, this.name, this.balance);
}

/// Même règle que src/lib/finances.ts (web).
List<MemberBalance> computeBalances(
  List<Finance> rows,
  List<({String id, String name})> members,
) {
  final map = <String, double>{for (final m in members) m.id: 0.0};
  for (final r in rows) {
    if (r.kind == 'expense' || r.kind == 'income') {
      if (r.paidBy != null) map[r.paidBy!] = (map[r.paidBy!] ?? 0) + r.amount;
    } else {
      if (r.paidBy != null) map[r.paidBy!] = (map[r.paidBy!] ?? 0) - r.amount;
      if (r.paidTo != null) map[r.paidTo!] = (map[r.paidTo!] ?? 0) - r.amount;
    }
  }
  final out = members
      .map((m) => MemberBalance(m.id, m.name, ((map[m.id] ?? 0) * 100).round() / 100))
      .toList();
  out.sort((a, b) => b.balance.compareTo(a.balance));
  return out;
}

double groupCash(List<Finance> rows) {
  var total = 0.0;
  for (final r in rows) {
    if (r.kind == 'income') total += r.amount;
    if (r.kind == 'expense') total -= r.amount;
  }
  return (total * 100).roundToDouble() / 100;
}

class FinancesRepository {
  static const _select = '''id, kind, label, amount, currency, paid_by, paid_to,
      event_id, category, happened_at,
      payer:members!finances_paid_by_fkey(name),
      payee:members!finances_paid_to_fkey(name)''';

  Future<List<Finance>> fetch() async {
    final rows = await supabase
        .from('finances')
        .select(_select)
        .eq('group_id', await currentGroupId())
        .order('happened_at', ascending: false);
    return (rows as List)
        .map((r) => Finance.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<({String id, String name})>> members() async {
    final rows = await supabase
        .from('members')
        .select('id, name')
        .eq('group_id', await currentGroupId())
        .order('name');
    return (rows as List)
        .map((r) => (id: r['id'] as String, name: r['name'] as String))
        .toList();
  }

  Stream<List<Finance>> watch() {
    final controller = StreamController<List<Finance>>();
    RealtimeChannel? channel;
    controller.onListen = () async {
      controller.add(await fetch());
      channel = supabase.channel('finances').onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: 'finances',
        callback: (_) async {
          if (!controller.isClosed) controller.add(await fetch());
        },
      ).subscribe();
    };
    controller.onCancel = () {
      final c = channel;
      if (c != null) supabase.removeChannel(c);
    };
    return controller.stream;
  }

  Future<void> add({
    required String kind,
    required String label,
    required double amount,
    String? paidBy,
    String? paidTo,
    String? eventId,
    String? category,
    required String happenedAt,
  }) async {
    await supabase.from('finances').insert(await withGroupId({
      'kind': kind,
      'label': label,
      'amount': amount,
      'currency': 'EUR',
      'paid_by': paidBy,
      'paid_to': kind == 'reimbursement' ? paidTo : null,
      'event_id': eventId,
      'category': category,
      'happened_at': happenedAt,
    }));
  }

  Future<void> remove(String id) async {
    await supabase.from('finances').delete().eq('id', id);
  }
}
