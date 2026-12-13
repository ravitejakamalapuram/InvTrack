import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:inv_tracker/core/calculations/investment_projector.dart';
import 'package:inv_tracker/core/utils/amount_input.dart';
import 'package:inv_tracker/core/utils/date_utils.dart';
import 'package:inv_tracker/features/investment/domain/services/investment_renewal.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// What the user typed on the renew sheet; the notifier checks it.
typedef RenewalInput = ({
  double maturityAmount,
  double renewedAmount,
  double ratePercent,
  int tenureMonths,
});

/// Bottom sheet that asks for the new term of a matured deposit. Returns the
/// input, or null when cancelled. Amounts and the rate start from
/// [paidOutGuess] and the current term; with [hideGuess] (privacy mode) the
/// amounts start empty, so none is shown.
Future<RenewalInput?> showRenewFdSheet(
  BuildContext context, {
  required DateTime maturityDate,
  required String currencySymbol,
  required String locale,
  required double? paidOutGuess,
  required double? currentRate,
  required int? currentTenureMonths,
  required bool hideGuess,
}) {
  return showModalBottomSheet<RenewalInput>(
    context: context,
    isScrollControlled: true,
    builder: (context) => _RenewFdSheet(
      maturityDate: maturityDate,
      currencySymbol: currencySymbol,
      locale: locale,
      paidOutGuess: hideGuess ? null : paidOutGuess,
      currentRate: currentRate,
      currentTenureMonths: currentTenureMonths,
    ),
  );
}

class _RenewFdSheet extends StatefulWidget {
  final DateTime maturityDate;
  final String currencySymbol;
  final String locale;
  final double? paidOutGuess;
  final double? currentRate;
  final int? currentTenureMonths;

  const _RenewFdSheet({
    required this.maturityDate,
    required this.currencySymbol,
    required this.locale,
    required this.paidOutGuess,
    required this.currentRate,
    required this.currentTenureMonths,
  });

  @override
  State<_RenewFdSheet> createState() => _RenewFdSheetState();
}

class _RenewFdSheetState extends State<_RenewFdSheet> {
  late final TextEditingController _paidOut;
  late final TextEditingController _renewed;
  late final TextEditingController _rate;
  late final TextEditingController _tenure;
  bool _invalid = false;

  @override
  void initState() {
    super.initState();
    final guess = widget.paidOutGuess == null
        ? ''
        : amountInputText(widget.paidOutGuess!, widget.locale);
    _paidOut = TextEditingController(text: guess);
    _renewed = TextEditingController(text: guess);
    _rate = TextEditingController(
      text: widget.currentRate == null
          ? ''
          : amountInputText(widget.currentRate!, widget.locale),
    );
    _tenure = TextEditingController(
      text: widget.currentTenureMonths?.toString() ?? '',
    );
    // The new maturity line follows the tenure.
    _tenure.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _paidOut.dispose();
    _renewed.dispose();
    _rate.dispose();
    _tenure.dispose();
    super.dispose();
  }

  // Locale-aware: "7,1" is 7.1, and an ambiguous "75,000" is refused rather
  // than saved 100 or 1000 times off.
  double? _number(TextEditingController c) =>
      parseAmountInput(c.text, widget.locale);

  void _submit() {
    final paid = _number(_paidOut);
    final renewed = _number(_renewed);
    final rate = _number(_rate);
    final tenure = int.tryParse(_tenure.text.trim());
    final ok =
        paid != null &&
        paid > 0 &&
        renewed != null &&
        renewed > 0 &&
        rate != null &&
        rate > 0 &&
        rate <= 100 &&
        tenure != null &&
        tenure >= 1 &&
        tenure <= InvestmentRenewal.maxTenureMonths;
    if (!ok) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop((
      maturityAmount: paid,
      renewedAmount: renewed,
      ratePercent: rate,
      tenureMonths: tenure,
    ));
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? prefix,
    bool decimal = true,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      inputFormatters: [
        FilteringTextInputFormatter.allow(
          RegExp(decimal ? r'[0-9.,]' : r'[0-9]'),
        ),
      ],
      decoration: InputDecoration(labelText: label, prefixText: prefix),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tenure = int.tryParse(_tenure.text.trim());
    final newMaturity = tenure == null || tenure < 1
        ? null
        : InvestmentProjector.calculateMaturityDate(
            startDate: widget.maturityDate,
            tenureMonths: tenure,
          );
    final symbol = '${widget.currencySymbol} ';
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          16 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.renewSheetTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              l10n.renewSheetSubtitle(
                AppDateUtils.formatShort(widget.maturityDate),
              ),
            ),
            _field(_paidOut, l10n.renewPaidOutLabel, prefix: symbol),
            _field(_renewed, l10n.renewRenewedLabel, prefix: symbol),
            _field(_rate, l10n.renewRateLabel),
            _field(_tenure, l10n.renewTenureLabel, decimal: false),
            if (newMaturity != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  l10n.renewNewMaturity(AppDateUtils.formatShort(newMaturity)),
                ),
              ),
            if (_invalid)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  l10n.renewInvalid,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.cancel),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: _submit,
                  child: Text(l10n.renewConfirm),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
