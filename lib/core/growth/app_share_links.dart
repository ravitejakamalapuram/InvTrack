/// Links InvTrack sends people outside the app. Every one carries a Play
/// install `referrer` of UTM parameters, so Firebase attributes `first_open`
/// to the channel that brought the install (no app code needed for that).
library;

const invTrackPlayPackage = 'com.invtracker.inv_tracker';

/// Where a shared link was sent from. The value is the `utm_medium`.
enum ShareChannel {
  whatsapp('whatsapp'),
  shareSheet('share_sheet'),
  monthlyRecap('monthly_recap'),
  goalShare('goal_share');

  const ShareChannel(this.medium);
  final String medium;
}

class AppShareLinks {
  const AppShareLinks._();

  static const utmSource = 'invtrack_app';
  static const utmCampaign = 'share';

  /// The Play listing, tagged for [channel]. The UTM set is one URL-encoded
  /// `referrer` value, which is how Play passes it to the installed app.
  static Uri playListing(ShareChannel channel) =>
      Uri.https('play.google.com', '/store/apps/details', {
        'id': invTrackPlayPackage,
        'referrer':
            'utm_source=$utmSource&utm_medium=${channel.medium}'
            '&utm_campaign=$utmCampaign',
      });

  /// Opens the listing's rating screen in the Play app (no UTM: nothing is
  /// being installed).
  static Uri marketListing() =>
      Uri.parse('market://details?id=$invTrackPlayPackage');

  /// WhatsApp's own share intent for [text]. Built with percent-encoding
  /// (`%20`), not form-encoding (`+`), so a reader that does not turn `+`
  /// into a space still shows the message correctly.
  static Uri whatsAppShare(String text) =>
      Uri.parse('whatsapp://send?text=${Uri.encodeComponent(text)}');
}
