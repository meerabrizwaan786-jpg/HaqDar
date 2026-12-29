import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../core/rows.dart';
import '../core/store.dart';
import '../firebase_options.dart';

/// Talks to Firebase: either your real project or the local emulator.
class FirebaseStore implements Store {
  FirebaseStore._();

  static Future<FirebaseStore> start() async {
    if (backendMode == 'emulator') {
      const projectId = 'demo-transparent-welfare';
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: 'A${'0' * 38}',
          appId: kIsWeb ? '1:1234567890:web:abcdef123456' : '1:1234567890:android:abcdef123456',
          messagingSenderId: '1234567890',
          projectId: projectId,
        ),
      );
      final host = emulatorHost.isNotEmpty ? emulatorHost : (kIsWeb ? 'localhost' : '10.0.2.2');
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFirestore.instance.useFirestoreEmulator(host, 8080);
      FirebaseFunctions.instanceFor(region: functionsRegion).useFunctionsEmulator(host, 5001);
    } else {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    }
    return FirebaseStore._();
  }

  FirebaseAuth get _auth => FirebaseAuth.instance;

  @override
  bool get isDemo => false;

  Account? _account(User? u) {
    if (u == null) return null;
    return Account(uid: u.uid, email: u.email ?? '', verified: u.emailVerified || backendMode == 'emulator', name: u.displayName ?? '');
  }

  @override
  Account? get account => _account(_auth.currentUser);

  @override
  Stream<Account?> get accountChanges => _auth.userChanges().map(_account);

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on FirebaseAuthException catch (e) {
      throw AppException(_authMessage(e.code, e.message));
    } on FirebaseFunctionsException catch (e) {
      throw AppException(e.code == 'unavailable' || e.code == 'deadline-exceeded' ? 'The server could not be reached. Check your internet connection.' : (e.message ?? 'Something went wrong.'));
    }
  }

  String _authMessage(String code, String? message) {
    switch (code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
        return 'The email or password is not correct.';
      case 'invalid-email':
        return 'Enter a valid email address.';
      case 'email-already-in-use':
        return 'An account with this email already exists. Please log in.';
      case 'weak-password':
        return 'Use a stronger password.';
      case 'user-disabled':
        return 'This account is suspended.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait and try again.';
      case 'network-request-failed':
        return 'Check your internet connection and try again.';
      case 'popup-closed-by-user':
      case 'web-context-canceled':
        return 'Google sign-in was cancelled.';
      case 'operation-not-allowed':
        return 'This login method is not enabled in the Firebase console.';
      default:
        return message ?? 'Login failed. Please try again.';
    }
  }

  @override
  Future<void> signIn(String email, String password) => _guard(() async {
        await _auth.signInWithEmailAndPassword(email: email, password: password);
      });

  @override
  Future<void> signUp(String email, String password) => _guard(() async {
        await _auth.createUserWithEmailAndPassword(email: email, password: password);
        if (backendMode != 'emulator') await _auth.currentUser?.sendEmailVerification();
      });

  @override
  Future<void> signInWithGoogle() => _guard(() async {
        final provider = GoogleAuthProvider();
        if (kIsWeb) {
          await _auth.signInWithPopup(provider);
        } else {
          await _auth.signInWithProvider(provider);
        }
      });

  @override
  Future<void> resetPassword(String email) => _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> sendVerification() => _guard(() async {
        await _auth.currentUser?.sendEmailVerification();
      });

  @override
  Future<void> refreshAccount() => _guard(() async {
        await _auth.currentUser?.reload();
        await _auth.currentUser?.getIdToken(true);
      });

  @override
  Future<void> signOut() => _auth.signOut();

  @override
  Stream<List<Rec>> watch(String collection, {Map<String, Object> where = const {}, int? latest}) {
    Query<Map<String, dynamic>> q = FirebaseFirestore.instance.collection(collection);
    where.forEach((field, value) {
      q = q.where(field, isEqualTo: value);
    });
    if (latest != null && where.isEmpty) q = q.orderBy('createdAt', descending: true).limit(latest);
    return q.snapshots().map((s) => s.docs.map((d) => toRow(d.data())).toList());
  }

  @override
  Stream<Rec?> watchDoc(String collection, String id) {
    return FirebaseFirestore.instance.collection(collection).doc(id).snapshots().map((d) {
      final data = d.data();
      return data == null ? null : toRow(data);
    });
  }

  @override
  Future<Rec> call(String action, [Rec data = const {}]) => _guard(() async {
        final api = FirebaseFunctions.instanceFor(region: functionsRegion).httpsCallable('api');
        final result = await api.call<dynamic>({'action': action, 'data': data});
        final r = result.data;
        return r is Map ? toRow(r) : <String, dynamic>{};
      });
}
