import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';

void main() {
  group('AppShareLinks', () {
    test(
      'the Play link carries the package and a UTM referrer per channel',
      () {
        for (final channel in ShareChannel.values) {
          final uri = AppShareLinks.playListing(channel);
          expect(uri.host, 'play.google.com');
          expect(uri.path, '/store/apps/details');
          expect(uri.queryParameters['id'], 'com.invtracker.inv_tracker');
          // Play takes the UTM set as ONE url-encoded referrer value.
          final referrer = Uri.splitQueryString(
            uri.queryParameters['referrer']!,
          );
          expect(referrer, {
            'utm_source': 'invtrack_app',
            'utm_medium': channel.medium,
            'utm_campaign': 'share',
          });
          expect(
            uri.toString(),
            contains('referrer=utm_source%3Dinvtrack_app'),
          );
        }
      },
    );

    test('WhatsApp and the share sheet are different mediums', () {
      expect(ShareChannel.whatsapp.medium, 'whatsapp');
      expect(ShareChannel.shareSheet.medium, 'share_sheet');
    });

    test('the WhatsApp intent keeps the whole text, links included', () {
      const text = 'Hi & bye +9.4%\nhttps://x.y/z?a=1&b=2';
      final uri = AppShareLinks.whatsAppShare(text);
      expect(uri.scheme, 'whatsapp');
      expect(uri.host, 'send');
      expect(uri.queryParameters['text'], text);
      // Spaces are %20, never form-encoded '+'.
      expect(uri.toString(), contains('%20'));
      expect(uri.toString().contains('+'), isFalse); // a real + is %2B
    });

    test('the rating link is the market listing without a referrer', () {
      expect(
        AppShareLinks.marketListing().toString(),
        'market://details?id=com.invtracker.inv_tracker',
      );
    });
  });
}
