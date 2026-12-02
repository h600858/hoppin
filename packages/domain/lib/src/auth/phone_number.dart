/// Turns what someone types into E.164, or null if it cannot be a mobile
/// number. Norwegian numbers can be typed without +47:
///
///   "412 34 567"      -> "+4741234567"
///   "+47 412 34 567"  -> "+4741234567"
///   "0047 41234567"   -> "+4741234567"
///   "+46 70 123 45 67" -> "+46701234567"
String? normalizePhoneNumber(String input) {
  final compact = input.replaceAll(RegExp(r'[\s\-().]'), '');
  final String international;
  if (compact.startsWith('+')) {
    international = compact;
  } else if (RegExp(r'^\d{8}$').hasMatch(compact)) {
    // Before the 00 prefix: eight digits starting with 00 can never be a
    // valid number abroad (too short), but are the made up numbers in the
    // Bjørkelia seed, such as 00000101.
    international = '+47$compact';
  } else if (compact.startsWith('00')) {
    international = '+${compact.substring(2)}';
  } else {
    return null;
  }
  // The same rule as PhoneNumber in common.schema.json.
  if (!RegExp(r'^\+[1-9][0-9]{7,14}$').hasMatch(international)) {
    return null;
  }
  // A Norwegian number has exactly eight digits after +47.
  if (international.startsWith('+47') && international.length != 11) {
    return null;
  }
  return international;
}
