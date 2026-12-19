// Dépouillement des sondages de dispo (doodle) — logique pure, testée.

export type PollChoice = "yes" | "no" | "maybe";

export type PollVoteLike = {
  member_id: string;
  choice: string;
  member?: { name: string } | null;
};

export type PollTally = {
  yes: number;
  no: number;
  maybe: number;
  total: number;
};

export const tallyVotes = (votes: PollVoteLike[]): PollTally => {
  const t: PollTally = { yes: 0, no: 0, maybe: 0, total: votes.length };
  for (const v of votes) {
    if (v.choice === "yes") t.yes++;
    else if (v.choice === "no") t.no++;
    else if (v.choice === "maybe") t.maybe++;
  }
  return t;
};

// Mon vote effectif : le dernier vote du membre (les upserts garantissent
// l'unicité côté base, mais on reste défensif).
export const myChoice = (
  votes: PollVoteLike[],
  memberId: string | null | undefined
): PollChoice | null => {
  if (!memberId) return null;
  const mine = votes.filter((v) => v.member_id === memberId);
  const last = mine[mine.length - 1];
  return last && (last.choice === "yes" || last.choice === "no" || last.choice === "maybe")
    ? last.choice
    : null;
};
