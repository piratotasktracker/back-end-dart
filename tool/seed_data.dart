/// Local test accounts created by `tool/seed.dart` and used by
/// `tool/load_test.dart`. Never use these outside local databases.
const adminEmail = 'admin@tracker.test';
const adminPassword = 'admin-password';
const loadUserPassword = 'load-password';

String loadUserEmail(int index) => 'load-$index@tracker.test';
