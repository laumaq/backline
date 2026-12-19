import 'package:flutter_test/flutter_test.dart';
import 'package:backline/core/notifications.dart';

NotifPrefs prefs({bool onEvent = true, bool onChat = true}) => NotifPrefs(
  memberId: 'x',
  onEvent: onEvent,
  onChat: onChat,
);

void main() {
  test('shouldNotify sans prefs = true', () {
    expect(shouldNotify(null, 'chat'), isTrue);
  });

  test('shouldNotify respecte le toggle par type', () {
    expect(shouldNotify(prefs(onChat: false), 'chat'), isFalse);
    expect(shouldNotify(prefs(onChat: false), 'event'), isTrue);
  });

  test('buildNotifications exclut auteur et types désactivés', () {
    final rows = buildNotifications(
      members: [
        (id: 'me', prefs: prefs()),
        (id: 'a', prefs: prefs()),
        (id: 'b', prefs: prefs(onEvent: false)),
        (id: 'c', prefs: null),
      ],
      type: 'event',
      actorId: 'me',
      make: () => {'title': 'Répète', 'body': null, 'link': '/planning'},
    );
    expect(rows.map((r) => r['member_id']).toList()..sort(), ['a', 'c']);
    expect(rows.every((r) => r['type'] == 'event' && r['actor_id'] == 'me'), isTrue);
  });

  test('3 modes exposés', () {
    expect(notifModeLabels.keys.toList()..sort(), ['daily', 'hourly', 'immediate']);
  });
}
