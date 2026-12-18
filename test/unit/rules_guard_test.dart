import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Structural guards for firebase/database.rules.json. The behaviour itself is
/// tested by `node tool/test_rules.mjs` (run in CI); these tests make sure the
/// security-critical clauses cannot be silently removed.
void main() {
  late Map<String, dynamic> rules;

  setUpAll(() {
    final raw = File('firebase/database.rules.json').readAsStringSync();
    rules = (jsonDecode(raw) as Map<String, dynamic>)['rules'] as Map<String, dynamic>;
  });

  String rule(List<String> path, String kind) {
    dynamic node = rules;
    for (final p in path) {
      node = (node as Map<String, dynamic>)[p];
    }
    return (node as Map<String, dynamic>)[kind] as String;
  }

  test('BUG-01: users/\$uid self-write is limited to first vendor signup', () {
    final w = rule(['users', r'$uid'], '.write');
    expect(w, contains("auth.uid == \$uid && !data.exists() && newData.child('role').val() == 'vendor'"));
    expect(w, contains("newData.child('role').val() == data.child('role').val()"));
  });

  test('BUG-02: reading a missing profile is allowed so ownership can be checked', () {
    expect(rule(['users', r'$uid'], '.read'), contains('!data.exists()'));
  });

  test('BUG-03: first vendor write must be a bounded trial', () {
    final w = rule(['vendors', r'$vendorId'], '.write');
    expect(w, contains("newData.child('plan').val() == 'trial'"));
    expect(w, contains('now + 3024000000'));
  });

  test('BUG-04: customers cannot read the plant-wide deliveries tree', () {
    final r = rule(['deliveries', r'$vendorId'], '.read');
    expect(r, contains("'staff'"));
    expect(r, isNot(contains("'customer'")));
  });

  test('BUG-04: customerDeliveries mirror is scoped to the customer refId', () {
    final r = rule(['customerDeliveries', r'$vendorId', r'$customerId'], '.read');
    expect(r, contains("child('refId').val() == \$customerId"));
  });

  test('BUG-04: orders and bills checks include tenant + active', () {
    for (final r in [
      rule(['orders', r'$vendorId', r'$orderId'], '.read'),
      rule(['bills', r'$vendorId', r'$billId'], '.read'),
    ]) {
      expect(r, contains("child('vendorId').val() == \$vendorId"));
      expect(r, contains("child('active').val() == true"));
    }
    expect(
      rule(['orders', r'$vendorId', r'$orderId'], '.write'),
      contains("child('vendorId').val() == \$vendorId && root.child('users').child(auth.uid).child('active')"),
    );
  });

  test('BUG-11: staff cannot delete customers', () {
    expect(rule(['customers', r'$vendorId', r'$customerId'], '.write'), contains('newData.exists()'));
  });
}
