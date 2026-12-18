/// A platform whose statements users could import, offered in the import
/// screen's demand check (A48, #809).
///
/// [analyticsId] is a fixed, non-identifying value sent with
/// `import_platform_requested`; it never carries user text.
enum StatementPlatform {
  lendenclub('lendenclub', 'LenDenClub'),
  faircent('faircent', 'Faircent'),
  indiaP2p('indiap2p', 'IndiaP2P'),
  gripInvest('grip_invest', 'Grip Invest'),
  wintWealth('wint_wealth', 'Wint Wealth'),
  jiraaf('jiraaf', 'Jiraaf'),
  altifi('altifi', 'Altifi'),
  goldenPi('golden_pi', 'Golden Pi'),
  indiaBonds('indiabonds', 'IndiaBonds'),
  stableMoney('stable_money', 'Stable Money'),
  bankFd('bank_fd', null),
  incomeTaxAis('income_tax_ais', null),
  other('other', null);

  const StatementPlatform(this.analyticsId, this.brandName);

  /// The value sent to Analytics.
  final String analyticsId;

  /// The platform's own name, which is not translated; null for the generic
  /// options, whose labels come from the strings file.
  final String? brandName;
}
