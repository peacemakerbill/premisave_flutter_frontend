/// Safaricom (B2C Hakikisha) gives the first name in full and hides most of the other names, for example
/// "John M****** M******". This compares a name a person knows with that answer without ever unmasking anything:
/// a typed name fits when its first name is the name given in full and each other name starts with the letter shown.
bool nameFitsMasked(String typed, {required String first, String middle = '', String last = ''}) {
  final wanted = _words(typed);
  if (wanted.isEmpty) return false;

  final full = <String>[]; // names given in full
  final initials = <String>[]; // the first letter of each hidden name
  for (final part in <String>[first, middle, last]) {
    for (final w in _words(part, keepStars: true)) {
      if (w.contains('*')) {
        final letter = w.replaceAll('*', '');
        if (letter.isNotEmpty) initials.add(letter[0]);
      } else {
        full.add(w);
      }
    }
  }
  if (full.isEmpty) return false;

  var firstFound = false;
  for (final w in wanted) {
    final at = full.indexOf(w);
    if (at >= 0) {
      full.removeAt(at);
      firstFound = true;
      continue;
    }
    final letter = initials.indexOf(w[0]);
    if (letter < 0) return false;
    initials.removeAt(letter);
  }
  return firstFound;
}

/// The names in a text, in lower case, letters only (and stars when [keepStars] is set).
List<String> _words(String text, {bool keepStars = false}) {
  final pattern = keepStars ? RegExp(r"[^\p{L}*']+", unicode: true) : RegExp(r"[^\p{L}']+", unicode: true);
  return text.toLowerCase().split(pattern).where((w) => w.isNotEmpty).toList();
}
