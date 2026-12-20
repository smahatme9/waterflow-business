/// Small pure checks for money fields typed into dialogs.
class AmountValidator {
  AmountValidator._();

  /// Income / expense entries must be a real number greater than 0.
  /// (`double.tryParse` accepts "NaN" and "Infinity", hence `isFinite`.)
  static bool isValidEntryAmount(double value) => value.isFinite && value > 0;

  /// Maintenance cost may be 0, but never negative or non-finite.
  static bool isValidCost(double value) => value.isFinite && value >= 0;
}
