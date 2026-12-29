import 'rows.dart';

/// A message that is safe and useful to show to the user.
class AppException implements Exception {
  AppException(this.message);
  final String message;
  @override
  String toString() => message;
}

class Account {
  const Account({required this.uid, required this.email, required this.verified, this.name = ''});
  final String uid;
  final String email;
  final bool verified;
  final String name;
}

/// The only door between the screens and the data.
/// FirebaseStore talks to Firebase; DemoStore keeps sample data in memory.
abstract class Store {
  bool get isDemo;

  Account? get account;
  Stream<Account?> get accountChanges;
  Future<void> signIn(String email, String password);
  Future<void> signUp(String email, String password);
  Future<void> signInWithGoogle();
  Future<void> resetPassword(String email);
  Future<void> sendVerification();
  Future<void> refreshAccount();
  Future<void> signOut();

  /// Live list of records where every field in [where] matches.
  Stream<List<Rec>> watch(String collection, {Map<String, Object> where = const {}, int? latest});

  /// Live single record, or null when it does not exist.
  Stream<Rec?> watchDoc(String collection, String id);

  /// Runs an action on the trusted backend. This is the only way to change data.
  Future<Rec> call(String action, [Rec data = const {}]);
}

/// Set once in main().
late Store store;
