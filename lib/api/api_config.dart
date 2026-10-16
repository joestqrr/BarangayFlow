// API base URL. Override at build/run time:
//   flutter run --dart-define=API_BASE_URL=http://192.168.1.5:5000
// Defaults: Android emulator host loopback, otherwise localhost.
const String apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://localhost:5000',
);
