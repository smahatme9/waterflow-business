import '../../data/models/customer_model.dart';
import '../../data/models/staff_model.dart';

class PhoneValidator {
  PhoneValidator._();

  /// Returns the trailing 10 digits of a phone string (or all digits if shorter).
  static String last10Digits(String raw) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  /// Checks whether [phone] already belongs to any staff member or customer in
  /// this plant. Pass [excludeStaffId] / [excludeCustomerId] when editing an
  /// existing record so it does not collide with itself.
  ///
  /// Returns a user-facing error message if a duplicate is found, or `null`.
  static String? findPlantDuplicate({
    required String phone,
    required List<StaffModel> staffList,
    required List<CustomerModel> customerList,
    String? excludeStaffId,
    String? excludeCustomerId,
  }) {
    final digits = last10Digits(phone);
    if (digits.length != 10) return null;

    for (final s in staffList) {
      if (excludeStaffId != null && s.id == excludeStaffId) continue;
      if (last10Digits(s.phone) == digits) {
        return 'Mobile $digits is already registered to staff "${s.name}".';
      }
    }
    for (final c in customerList) {
      if (excludeCustomerId != null && c.id == excludeCustomerId) continue;
      if (last10Digits(c.phone) == digits) {
        return 'Mobile $digits is already registered to customer "${c.name}".';
      }
    }
    return null;
  }
}
