/// How the app gets its data. Chosen when the app starts:
///   flutter run                                   -> demo (no Firebase needed)
///   flutter run --dart-define=BACKEND=emulator    -> local Firebase emulator
///   flutter run --dart-define=BACKEND=firebase    -> your real Firebase project
const String backendMode = String.fromEnvironment('BACKEND', defaultValue: 'demo');

/// Computer address for the emulator. Set it when you use a real phone.
const String emulatorHost = String.fromEnvironment('EMULATOR_HOST');

/// Must match the region in functions/src/index.js.
const String functionsRegion = 'asia-south1';

const List<String> categories = [
  'Food & Grocery',
  'Medical Assistance',
  'Education',
  'Orphan Support',
  'Emergency Relief',
  'Clean Water',
  'Other',
];
