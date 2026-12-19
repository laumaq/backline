// ---------------------------------------------------------------------------
// Dépouillement des sondages de dispo (doodle) — logique pure, testée.
// ---------------------------------------------------------------------------

class PollVote {
  final String memberId;
  final String memberName;
  final String choice;
  const PollVote({
    required this.memberId,
    required this.memberName,
    required this.choice,
  });
  factory PollVote.fromJson(Map<String, dynamic> j) => PollVote(
    memberId: j['member_id'] as String,
    memberName: (j['member'] as Map?)?['name'] as String? ?? '?',
    choice: j['choice'] as String,
  );
}

class PollTally {
  final int yes;
  final int no;
  final int maybe;
  final int total;
  const PollTally({required this.yes, required this.no, required this.maybe, required this.total});
}

PollTally tallyVotes(List<PollVote> votes) {
  var yes = 0, no = 0, maybe = 0;
  for (final v in votes) {
    switch (v.choice) {
      case 'yes':
        yes++;
      case 'no':
        no++;
      case 'maybe':
        maybe++;
    }
  }
  return PollTally(yes: yes, no: no, maybe: maybe, total: votes.length);
}

/// Dernier choix effectif du membre (défensif : unicité garantie en base).
String? myChoice(List<PollVote> votes, String? memberId) {
  if (memberId == null) return null;
  String? result;
  for (final v in votes) {
    if (v.memberId == memberId && (v.choice == 'yes' || v.choice == 'no' || v.choice == 'maybe')) {
      result = v.choice;
    }
  }
  return result;
}
