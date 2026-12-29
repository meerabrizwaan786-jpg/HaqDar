/// Checks for the login, sign-up and profile forms.
/// Each one returns null when the value is fine, otherwise the message to show.

const Map<String, String> _emailTypos = {
  'gmial.com': 'gmail.com',
  'gmai.com': 'gmail.com',
  'gamil.com': 'gmail.com',
  'gmail.co': 'gmail.com',
  'gmail.con': 'gmail.com',
  'gnail.com': 'gmail.com',
  'hotmial.com': 'hotmail.com',
  'hotmail.con': 'hotmail.com',
  'yaho.com': 'yahoo.com',
  'yahoo.con': 'yahoo.com',
  'outlok.com': 'outlook.com',
};

String? checkName(String value) {
  final name = value.trim();
  if (RegExp(r'[0-9]').hasMatch(name)) return 'A name cannot contain numbers';
  if (!RegExp(r"^[\p{L}\p{M} .'’-]+$", unicode: true).hasMatch(name)) return 'Use only letters and spaces';
  if (RegExp(r'\p{L}', unicode: true).allMatches(name).length < 3) return 'Enter at least 3 letters';
  return name.length > 80 ? 'The name is too long' : null;
}

String? checkEmail(String value) {
  final email = value.trim().toLowerCase();
  if (email.contains(' ')) return 'An email address cannot contain spaces';
  if (!email.contains('@')) return 'The @ sign is missing, for example name@gmail.com';
  final ok = RegExp(r'^[a-z0-9_%+-]+(\.[a-z0-9_%+-]+)*@([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$').hasMatch(email);
  if (!ok) return 'Enter a valid email, for example name@gmail.com';
  final better = _emailTypos[email.split('@').last];
  return better == null ? null : 'Did you mean @$better?';
}

/// Only for a new password. At login any password is sent to the server.
String? checkPassword(String value) {
  if (value.contains(RegExp(r'\s'))) return 'A password cannot contain spaces';
  final missing = [
    if (value.length < 8) '8 characters',
    if (!value.contains(RegExp(r'[A-Z]'))) 'a capital letter',
    if (!value.contains(RegExp(r'[a-z]'))) 'a small letter',
    if (!value.contains(RegExp(r'[0-9]'))) 'a number',
  ];
  return missing.isEmpty ? null : 'Still needed: ${missing.join(', ')}';
}

String? checkPhone(String value) {
  final phone = value.replaceAll(RegExp(r'[\s()-]'), '');
  return RegExp(r'^(\+92|0092|0)[0-9]{9,10}$').hasMatch(phone) ? null : 'Enter a valid number, for example 0300 1234567';
}

String? Function(String) atLeast(int length) => (value) => value.trim().length < length ? 'Write at least $length characters' : null;
