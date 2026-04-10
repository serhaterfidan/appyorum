import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';
import '../models/user_model.dart';
import '../core/constants.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseDatabase _db = FirebaseDatabase.instance;

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // Email/Password Sign Up
  Future<UserModel> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    final credential = await _auth.createUserWithEmailAndPassword(
      email: email,
      password: password,
    );

    await credential.user?.updateDisplayName(displayName);

    final userModel = UserModel(
      uid: credential.user!.uid,
      email: email,
      displayName: displayName,
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
      lastSignInProvider: 'password',
    );

    await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(credential.user!.uid)
        .set(userModel.toMap());

    return userModel;
  }

  // Email/Password Sign In
  Future<UserModel> signInWithEmail({
    required String email,
    required String password,
  }) async {
    final credential = await _auth.signInWithEmailAndPassword(
      email: email,
      password: password,
    );

    final snapshot = await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(credential.user!.uid)
        .get();

    if (snapshot.exists) {
      await snapshot.ref.update({
        'lastLoginAt': DateTime.now().millisecondsSinceEpoch,
        'lastSignInProvider': 'password',
      });
      return UserModel.fromRTDB(snapshot.key!, snapshot.value as Map<dynamic, dynamic>);
    }

    // If user doc doesn't exist, create it
    final userModel = UserModel(
      uid: credential.user!.uid,
      email: email,
      displayName: credential.user!.displayName ?? email.split('@')[0],
      photoUrl: credential.user!.photoURL,
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
      lastSignInProvider: 'password',
    );

    await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(credential.user!.uid)
        .set(userModel.toMap());

    return userModel;
  }

  // Google Sign In
  Future<UserModel> signInWithGoogle() async {
    UserCredential userCredential;

    if (kIsWeb) {
      userCredential = await _auth.signInWithPopup(GoogleAuthProvider());
    } else {
      final googleSignIn = GoogleSignIn();
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) throw Exception('Google Sign In iptal edildi');

      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      userCredential = await _auth.signInWithCredential(credential);
    }

    final snapshot = await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(userCredential.user!.uid)
        .get();

    if (snapshot.exists) {
      await snapshot.ref.update({
        'lastLoginAt': DateTime.now().millisecondsSinceEpoch,
        'photoUrl': userCredential.user!.photoURL,
        'lastSignInProvider': 'google.com',
      });
      return UserModel.fromRTDB(snapshot.key!, snapshot.value as Map<dynamic, dynamic>);
    }

    final userModel = UserModel(
      uid: userCredential.user!.uid,
      email: userCredential.user!.email ?? '',
      displayName: userCredential.user!.displayName ?? 'Kullanıcı',
      photoUrl: userCredential.user!.photoURL,
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
      lastSignInProvider: 'google.com',
    );

    await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(userCredential.user!.uid)
        .set(userModel.toMap());

    return userModel;
  }

  // Apple Sign In
  Future<UserModel> signInWithApple() async {
    UserCredential userCredential;
    final appleProvider = OAuthProvider('apple.com');

    appleProvider.addScope('email');

    if (kIsWeb) {
      try {
        debugPrint('Apple Sign-In: trying popup...');
        userCredential = await _auth.signInWithPopup(appleProvider);
        debugPrint('Apple Sign-In popup success: ${userCredential.user?.uid}');
      } on FirebaseAuthException catch (e) {
        if (e.code == 'popup-blocked' || e.code == 'popup-closed-by-user') {
          debugPrint('Apple Sign-In: popup blocked/closed, trying redirect...');
          await _auth.signInWithRedirect(appleProvider);
          // Sayfa yeniden yüklenecek, redirect result splash_screen'de yakalanacak
          return UserModel(uid: '', email: '', displayName: '', createdAt: DateTime.now(), lastLoginAt: DateTime.now());
        }
        if (e.code == 'user-cancelled') {
          throw Exception('Giriş iptal edildi');
        }
        rethrow;
      }
    } else {
      userCredential = await _auth.signInWithProvider(appleProvider);
    }

    return await _createOrUpdateUser(userCredential, providerId: 'apple.com');
  }

  // Redirect sonrası çağrılır (splash_screen'den)
  Future<UserModel?> handleRedirectResult() async {
    if (!kIsWeb) return null;
    
    try {
      debugPrint('Checking redirect result...');
      final result = await _auth.getRedirectResult();
      
      if (result.user != null) {
        debugPrint('Redirect result found user: ${result.user!.uid}');
        // As Apple is our only redirect provider for now, we can safely set apple.com. 
        // If we add Google in the future for web, we can check result.credential or similar.
        return await _createOrUpdateUser(result, providerId: 'apple.com');
      }
      
      debugPrint('No redirect result found');
      return null;
    } catch (e) {
      debugPrint('Redirect result error: $e');
      return null;
    }
  }

  Future<UserModel> _createOrUpdateUser(UserCredential userCredential, {String providerId = 'apple.com'}) async {
    final snapshot = await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(userCredential.user!.uid)
        .get();

    if (snapshot.exists) {
      await snapshot.ref.update({
        'lastLoginAt': DateTime.now().millisecondsSinceEpoch,
        'lastSignInProvider': providerId,
      });
      return UserModel.fromRTDB(snapshot.key!, snapshot.value as Map<dynamic, dynamic>);
    }

    final userModel = UserModel(
      uid: userCredential.user!.uid,
      email: userCredential.user!.email ?? '',
      displayName: userCredential.user!.displayName ?? 'Apple Kullanıcısı',
      photoUrl: userCredential.user!.photoURL,
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
      lastSignInProvider: providerId,
    );

    await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(userCredential.user!.uid)
        .set(userModel.toMap());

    return userModel;
  }

  // Fallback for Redirects
  Future<void> createMissingUser(User firebaseUser) async {
    final snapshot = await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(firebaseUser.uid)
        .get();

    if (!snapshot.exists) {
      final userModel = UserModel(
        uid: firebaseUser.uid,
        email: firebaseUser.email ?? '',
        displayName: firebaseUser.displayName ?? 'Kullanıcı',
        photoUrl: firebaseUser.photoURL,
        createdAt: DateTime.now(),
        lastLoginAt: DateTime.now(),
        lastSignInProvider: 'apple.com', // Assuming redirect comes from Apple in this context
      );
      await _db
          .ref()
          .child(AppConstants.usersCollection)
          .child(firebaseUser.uid)
          .set(userModel.toMap());
    }
  }

  Future<void> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> signOut() async {
    if (!kIsWeb) {
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  Future<UserModel?> getUserModel(String uid) async {
    final snapshot = await _db
        .ref()
        .child(AppConstants.usersCollection)
        .child(uid)
        .get();
    if (snapshot.exists) {
      return UserModel.fromRTDB(snapshot.key!, snapshot.value as Map<dynamic, dynamic>);
    }
    return null;
  }

  Future<void> updateProfile({
    required String uid,
    String? displayName,
    String? bio,
    String? photoUrl,
  }) async {
    final updates = <String, dynamic>{};
    if (displayName != null) updates['displayName'] = displayName;
    if (bio != null) updates['bio'] = bio;
    if (photoUrl != null) updates['photoUrl'] = photoUrl;

    if (updates.isNotEmpty) {
      await _db
          .ref()
          .child(AppConstants.usersCollection)
          .child(uid)
          .update(updates);
    }
  }
}
