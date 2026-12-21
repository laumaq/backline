// Calcul des soldes du groupe (pur, testable).
// Convention : un solde POSITIF pour un membre = le groupe lui doit de
// l'argent (il a avancé une dépense) ou il détient de la trésorerie du
// groupe (recette encaissée, remboursement reçu non encore reversé).

export type FinanceRow = {
  kind: "expense" | "income" | "reimbursement";
  amount: number;
  paid_by: string | null;
  paid_to: string | null;
};

export type MemberLike = { id: string; name: string };

export type Balance = {
  member_id: string;
  name: string;
  balance: number; // > 0 : le groupe doit / il détient ; < 0 : il doit au groupe
};

/**
 * Solde par membre à partir des mouvements.
 * - expense payée par m        : +amount (le groupe doit rembourser m)
 * - income encaissé par m       : +amount (trésorerie du groupe chez m)
 * - reimbursement payé par m    : -amount (m a remis de l'argent du groupe)
 * - reimbursement reçu par m    : -amount (m a été remboursé)
 */
export function computeBalances(
  rows: FinanceRow[],
  members: MemberLike[],
): Balance[] {
  const map = new Map<string, number>();
  for (const m of members) map.set(m.id, 0);
  for (const r of rows) {
    const a = Number(r.amount);
    if (r.kind === "expense" || r.kind === "income") {
      // payé/encaissé par m : le groupe lui doit (dépense) ou il détient (recette)
      if (r.paid_by) map.set(r.paid_by, (map.get(r.paid_by) ?? 0) + a);
    } else {
      // reimbursement : paid_by remet de l'argent, paid_to est remboursé
      if (r.paid_by) map.set(r.paid_by, (map.get(r.paid_by) ?? 0) - a);
      if (r.paid_to) map.set(r.paid_to, (map.get(r.paid_to) ?? 0) - a);
    }
  }
  return members
    .map((m) => ({
      member_id: m.id,
      name: m.name,
      balance: Math.round((map.get(m.id) ?? 0) * 100) / 100,
    }))
    .sort((a, b) => b.balance - a.balance);
}

/** Trésorerie totale du groupe (somme des soldes, doit tendre vers le cash réel). */
export function groupCash(rows: FinanceRow[]): number {
  let total = 0;
  for (const r of rows) {
    const a = Number(r.amount);
    if (r.kind === "income") total += a;
    else if (r.kind === "expense") total -= a;
    // reimbursement : neutre pour la trésorerie totale (transfert entre membres)
  }
  return Math.round(total * 100) / 100;
}
