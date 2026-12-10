/// Canonical Indonesia-only phone format. Empty/missing values stay empty.
String? normalizeIndonesianPhone(Object? value) {
  if (value == null) return null;
  final original = value.toString().trim();
  if (original.isEmpty) return null;
  if (!RegExp(r'^\+?[0-9 ()-]+$').hasMatch(original)) return original;
  var national = original.replaceAll(RegExp(r'[ ()-]'), '');
  if (national.startsWith('+62')) {
    national = national.substring(3);
  } else if (national.startsWith('+')) {
    return original;
  } else if (national.startsWith('62')) {
    national = national.substring(2);
  } else if (national.startsWith('0')) {
    national = national.substring(1);
  }
  final canonical = '+62$national';
  return RegExp(r'^\+62[1-9][0-9]{7,12}$').hasMatch(canonical) ? canonical : original;
}
