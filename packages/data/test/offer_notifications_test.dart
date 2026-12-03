import 'package:data/data.dart';
import 'package:domain/domain.dart';
import 'package:flutter_test/flutter_test.dart';

// The pure parts of the offer push the app draws itself (step 9B). The
// plugin calls need a phone, and are tried in step 12.

void main() {
  group('offerNotificationFrom', () {
    test('an offer gets buttons, the closed notice does not', () {
      final offer =
          offerNotificationFrom({
            'kind': 'offer',
            'offerId': 's1_sub-kari',
            'shiftId': 's1',
            'title': 'Vikar i dag 08:30',
            'body': 'Bjørkelia skole, 5A norsk. Svar innen 07:00.',
          })!;
      expect(offer.withButtons, isTrue);
      expect(offer.title, 'Vikar i dag 08:30');

      final closed =
          offerNotificationFrom({
            'kind': 'offer_closed',
            'offerId': 's1_sub-kari',
            'title': 'Oppdraget er tatt',
            'body': 'Takk likevel.',
          })!;
      expect(closed.withButtons, isFalse);
      // Same ID, so the notice replaces the offer.
      expect(closed.id, offer.id);
    });

    test('leaves other pushes and broken data to the system', () {
      expect(
        offerNotificationFrom({
          'kind': 'assigned',
          'offerId': '',
          'title': 'T',
          'body': 'B',
        }),
        isNull,
      );
      expect(offerNotificationFrom({'kind': 'offer', 'offerId': 'o1'}), isNull);
      expect(
        offerNotificationFrom({
          'kind': 'offer',
          'offerId': '',
          'title': 'T',
          'body': 'B',
        }),
        isNull,
      );
    });
  });

  test('notificationIdFor is stable, positive and spreads', () {
    // FNV-1a of the empty string, masked to 31 bits.
    expect(notificationIdFor(''), 0x811c9dc5 & 0x7fffffff);
    expect(notificationIdFor('s1_sub-kari'), notificationIdFor('s1_sub-kari'));
    expect(
      notificationIdFor('s1_sub-kari'),
      isNot(notificationIdFor('s2_sub-kari')),
    );
    expect(notificationIdFor('s1_sub-kari'), greaterThanOrEqualTo(0));
  });

  group('taps', () {
    test('the buttons and the notification itself', () {
      expect(
        tapFromResponse(payload: 'o1', actionId: yesActionId),
        const PushTap('o1', PushAction.yes),
      );
      expect(
        tapFromResponse(payload: 'o1', actionId: noActionId),
        const PushTap('o1', PushAction.no),
      );
      expect(
        tapFromResponse(payload: 'o1', actionId: null),
        const PushTap('o1'),
      );
      expect(tapFromResponse(payload: null, actionId: yesActionId), isNull);
    });

    test('the covered push to staff opens her absences', () {
      expect(
        tapFromData({'kind': 'covered', 'offerId': ''}),
        const PushTap.myAbsences(),
      );
    });

    test('a push iOS showed opens the offer', () {
      expect(
        tapFromData({'kind': 'offer', 'offerId': 'o1'}),
        const PushTap('o1'),
      );
      expect(tapFromData({'kind': 'assigned', 'offerId': ''}), isNull);
    });
  });
}
