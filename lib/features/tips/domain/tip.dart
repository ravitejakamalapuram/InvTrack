/// One short money-learning tip. Content only, never user data.
library;

class Tip {
  const Tip({
    required this.id,
    required this.title,
    required this.body,
    this.action,
  });

  /// [action] of a tip whose button opens the Family handover sheet.
  static const handoverAction = 'handover';

  factory Tip.fromJson(Map<String, dynamic> json) => Tip(
    id: json['id'] as String,
    title: json['title'] as String,
    body: json['body'] as String,
    action: json['action'] as String?,
  );

  final String id;
  final String title;
  final String body;

  /// The screen the tip's button opens; null for a tip that is only text.
  final String? action;
}
