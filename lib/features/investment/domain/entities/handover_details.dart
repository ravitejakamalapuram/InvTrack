import 'dart:convert' show utf8;

import 'package:characters/characters.dart';

/// What a family needs to claim one investment: who the nominee is, how the
/// institution finds the account, where the papers are and whom to call.
///
/// Stored as four optional string fields on the investment document, so
/// account deletion and archive copies cover them with the investment. Only
/// the last four characters of an account or folio number are kept: a full
/// number is never stored.
class HandoverDetails {
  const HandoverDetails({
    this.nominee,
    this.accountLast4,
    this.papersLocation,
    this.contact,
  });

  static const maxTextLength = 200;

  /// The most UTF-8 bytes a text field keeps. `firestore.rules` allows 800
  /// for each field, and no way of counting a string (code points, UTF-16
  /// units or bytes) gives more than its UTF-8 bytes, so text cut here always
  /// passes the rule.
  static const maxTextBytes = 800;

  /// Every Firestore field name, for writes that must leave them alone.
  static const firestoreKeys = [
    nomineeKey,
    accountLast4Key,
    papersKey,
    contactKey,
  ];

  /// Firestore field names. Flat fields, so `update()` writes and clears
  /// them without touching the rest of the investment.
  static const nomineeKey = 'handoverNominee';
  static const accountLast4Key = 'handoverAccountLast4';
  static const papersKey = 'handoverPapers';
  static const contactKey = 'handoverContact';

  final String? nominee;
  final String? accountLast4;
  final String? papersLocation;
  final String? contact;

  /// Builds details from what the user typed: blanks become null, text is
  /// cut to [maxTextLength] and only the last 4 letters or digits of the
  /// account number are kept.
  factory HandoverDetails.fromInput({
    String? nominee,
    String? accountNumber,
    String? papersLocation,
    String? contact,
  }) => HandoverDetails(
    nominee: _clean(nominee),
    accountLast4: last4(accountNumber),
    papersLocation: _clean(papersLocation),
    contact: _clean(contact),
  );

  /// The last 4 letters or digits of [raw], ignoring spaces and dashes, or
  /// null when it has none.
  static String? last4(String? raw) {
    if (raw == null) return null;
    final chars = raw.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    if (chars.isEmpty) return null;
    return chars.length <= 4 ? chars : chars.substring(chars.length - 4);
  }

  static String? _clean(String? raw) {
    final t = raw?.trim();
    if (t == null || t.isEmpty) return null;
    // Count characters as the text field does, so an emoji is never cut in
    // half, and stop before the bytes pass what the rules accept.
    final kept = StringBuffer();
    var count = 0;
    var bytes = 0;
    for (final c in t.characters) {
      final size = utf8.encode(c).length;
      if (count == maxTextLength || bytes + size > maxTextBytes) break;
      kept.write(c);
      count++;
      bytes += size;
    }
    return kept.toString();
  }

  bool get isEmpty =>
      nominee == null &&
      accountLast4 == null &&
      papersLocation == null &&
      contact == null;

  /// The four Firestore fields; null clears a field.
  Map<String, Object?> toFirestore() => {
    nomineeKey: nominee,
    accountLast4Key: accountLast4,
    papersKey: papersLocation,
    contactKey: contact,
  };

  /// Details read from an investment document or a backup row, or null when
  /// it has none. Values of the wrong type are ignored; stored text is
  /// cleaned again, so a hand-edited backup cannot bring in a full number.
  static HandoverDetails? fromMap(Map<dynamic, dynamic> data) {
    String? str(String key) => data[key] is String ? data[key] as String : null;
    final details = HandoverDetails.fromInput(
      nominee: str(nomineeKey),
      accountNumber: str(accountLast4Key),
      papersLocation: str(papersKey),
      contact: str(contactKey),
    );
    return details.isEmpty ? null : details;
  }

  @override
  bool operator ==(Object other) =>
      other is HandoverDetails &&
      other.nominee == nominee &&
      other.accountLast4 == accountLast4 &&
      other.papersLocation == papersLocation &&
      other.contact == contact;

  @override
  int get hashCode =>
      Object.hash(nominee, accountLast4, papersLocation, contact);
}
