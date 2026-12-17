import 'dart:convert';
import 'package:flutter/services.dart';

class IndiaLocations {
  IndiaLocations._();

  static Map<String, List<String>>? _cache;

  static Future<Map<String, List<String>>> load() async {
    if (_cache != null) return _cache!;
    final raw = await rootBundle.loadString('assets/india_states_cities.json');
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final statesMap = decoded['states'] as Map<String, dynamic>;
    _cache = statesMap.map(
      (k, v) => MapEntry(k, (v as List<dynamic>).map((e) => e.toString()).toList()),
    );
    return _cache!;
  }
}
