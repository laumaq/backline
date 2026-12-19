import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/polls.dart';

void main() {
  test('tally compte yes/no/maybe', () {
    final t = tallyVotes([
      const PollVote(memberId: 'a', memberName: 'A', choice: 'yes'),
      const PollVote(memberId: 'b', memberName: 'B', choice: 'yes'),
      const PollVote(memberId: 'c', memberName: 'C', choice: 'maybe'),
      const PollVote(memberId: 'd', memberName: 'D', choice: 'no'),
    ]);
    expect(t.yes, 2);
    expect(t.no, 1);
    expect(t.maybe, 1);
    expect(t.total, 4);
  });

  test('tally vide', () {
    final t = tallyVotes([]);
    expect(t.total, 0);
  });

  test('myChoice retourne le dernier vote du membre', () {
    final votes = [
      const PollVote(memberId: 'a', memberName: 'A', choice: 'yes'),
      const PollVote(memberId: 'a', memberName: 'A', choice: 'no'),
      const PollVote(memberId: 'b', memberName: 'B', choice: 'maybe'),
    ];
    expect(myChoice(votes, 'a'), 'no');
    expect(myChoice(votes, 'b'), 'maybe');
    expect(myChoice(votes, 'c'), isNull);
    expect(myChoice(votes, null), isNull);
  });
}
