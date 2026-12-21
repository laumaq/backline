// Écran /finances : mouvements d'argent du groupe + soldes par membre
// (miroir web /finances). Trésorerie en haut, formulaire d'ajout en sheet.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/widgets/app_drawer.dart';
import '../../l10n/app_localizations.dart';
import 'finances_repository.dart';

class FinancesScreen extends ConsumerStatefulWidget {
  const FinancesScreen({super.key});

  @override
  ConsumerState<FinancesScreen> createState() => _FinancesScreenState();
}

class _FinancesScreenState extends ConsumerState<FinancesScreen> {
  final _repo = FinancesRepository();
  List<Finance> _rows = [];
  List<({String id, String name})> _members = [];

  @override
  void initState() {
    super.initState();
    _repo.watch().listen((rows) => setState(() => _rows = rows));
    _repo.members().then((m) => setState(() => _members = m));
  }

  Future<void> _addSheet() async {
    String kind = 'expense';
    final label = TextEditingController();
    final amount = TextEditingController();
    String? paidBy;
    String? paidTo;
    String? category;
    DateTime date = DateTime.now();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 16, right: 16, top: 16,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Ajouter un mouvement', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'expense', label: Text('Dépense')),
                  ButtonSegment(value: 'income', label: Text('Recette')),
                  ButtonSegment(value: 'reimbursement', label: Text('Remb.')),
                ],
                selected: {kind},
                onSelectionChanged: (s) => setSheet(() => kind = s.first),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: label,
                decoration: const InputDecoration(labelText: 'Libellé', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amount,
                decoration: const InputDecoration(labelText: 'Montant (€)', border: OutlineInputBorder()),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: paidBy,
                decoration: InputDecoration(
                  labelText: kind == 'income' ? 'Encaissé par' : 'Payé par',
                  border: const OutlineInputBorder(),
                ),
                items: _members
                    .map((m) => DropdownMenuItem(value: m.id, child: Text(m.name)))
                    .toList(),
                onChanged: (v) => setSheet(() => paidBy = v),
              ),
              if (kind == 'reimbursement') ...[
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: paidTo,
                  decoration: const InputDecoration(labelText: 'Remboursé à', border: OutlineInputBorder()),
                  items: _members
                      .map((m) => DropdownMenuItem(value: m.id, child: Text(m.name)))
                      .toList(),
                  onChanged: (v) => setSheet(() => paidTo = v),
                ),
              ],
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(labelText: 'Catégorie', border: OutlineInputBorder()),
                onChanged: (v) => category = v,
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today),
                label: Text('${date.toIso8601String().substring(0, 10)}'),
                onPressed: () async {
                  final d = await showDatePicker(
                    context: ctx, initialDate: date,
                    firstDate: DateTime(2020), lastDate: DateTime(2100),
                  );
                  if (d != null) setSheet(() => date = d);
                },
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: () async {
                  final a = double.tryParse(amount.text.replaceAll(',', '.'));
                  if (label.text.trim().isEmpty || a == null || a <= 0) return;
                  await _repo.add(
                    kind: kind,
                    label: label.text.trim(),
                    amount: a,
                    paidBy: paidBy,
                    paidTo: paidTo,
                    category: category,
                    happenedAt: date.toIso8601String().substring(0, 10),
                  );
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: const Text('Ajouter'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final balances = computeBalances(_rows, _members);
    final cash = groupCash(_rows);
    return Scaffold(
      appBar: AppBar(title: Text(l.financesTitle)),
      drawer: const AppDrawer(),
      floatingActionButton: FloatingActionButton(
        onPressed: _addSheet,
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Trésorerie constatée : ${cash.toStringAsFixed(2)} €',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('Soldes par membre', style: Theme.of(context).textTheme.titleSmall),
          ...balances.map((b) => ListTile(
                dense: true,
                title: Text(b.name),
                trailing: Text(
                  '${b.balance >= 0 ? '+' : ''}${b.balance.toStringAsFixed(2)} €',
                  style: TextStyle(
                    color: b.balance >= 0 ? Colors.green : Colors.red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )),
          const SizedBox(height: 12),
          Text('Mouvements', style: Theme.of(context).textTheme.titleSmall),
          ..._rows.map((r) => Dismissible(
                key: Key(r.id),
                direction: DismissDirection.endToStart,
                background: Container(color: Colors.red, alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 16), child: const Icon(Icons.delete, color: Colors.white)),
                onDismissed: (_) => _repo.remove(r.id),
                child: ListTile(
                  dense: true,
                  title: Text(r.label),
                  subtitle: Text('${r.happenedAt} · ${r.category ?? ''}'),
                  trailing: Text(
                    '${r.kind == 'income' ? '+' : '−'}${r.amount.toStringAsFixed(2)} €',
                    style: TextStyle(color: r.kind == 'income' ? Colors.green : Colors.red),
                  ),
                ),
              )),
        ],
      ),
    );
  }
}
