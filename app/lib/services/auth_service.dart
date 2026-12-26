import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';

class AuthUser {
  const AuthUser({
    required this.uid,
    this.displayName,
    this.email,
    this.photoUrl,
    this.isAnonymous = false,
  });

  final String uid;
  final String? displayName;
  final String? email;
  final String? photoUrl;
  final bool isAnonymous;
}

class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class AuthService {
  AuthUser? get currentUser;

  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  });

  Future<AuthUser> registerWithEmailAndPassword({
    required String name,
    required String email,
    required String password,
  });

  Future<AuthUser> signInWithGoogle();

  Future<AuthUser> signInWithApple();

  Future<AuthUser> signInAnonymously();

  Future<void> sendPasswordResetEmail(String email);

  Future<void> signOut();
}

class FirebaseAuthService implements AuthService {
  FirebaseAuthService({FirebaseAuth? auth}) : _authOverride = auth;

  static const String _googleServerClientId =
      '778439872636-vjn04o8jm09pchqjuq5u70a281r4c8rk.apps.googleusercontent.com';

  final FirebaseAuth? _authOverride;
  bool _googleInitialized = false;

  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;

  Future<void> _ensureGoogleInitialized() async {
    if (kIsWeb || _googleInitialized) return;
    await GoogleSignIn.instance.initialize(
      serverClientId: _googleServerClientId,
    );
    _googleInitialized = true;
  }

  AuthUser _mapUser(User user) {
    return AuthUser(
      uid: user.uid,
      displayName: user.displayName,
      email: user.email,
      photoUrl: user.photoURL,
      isAnonymous: user.isAnonymous,
    );
  }

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : _mapUser(user);
  }

  @override
  Future<AuthUser> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure('Não foi possível obter os dados do usuário.');
      }
      return _mapUser(user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseAuthError(e));
    } catch (_) {
      throw const AuthFailure('Erro inesperado ao entrar. Tente novamente.');
    }
  }

  @override
  Future<AuthUser> registerWithEmailAndPassword({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure('Não foi possível concluir o cadastro.');
      }
      await user.updateDisplayName(name.trim());
      await user.reload();
      final updated = _auth.currentUser ?? user;
      return _mapUser(updated);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseAuthError(e));
    } catch (_) {
      throw const AuthFailure(
        'Erro inesperado ao criar conta. Tente novamente.',
      );
    }
  }

  @override
  Future<AuthUser> signInWithGoogle() async {
    if (kIsWeb) {
      try {
        final provider = GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile')
          ..setCustomParameters({'prompt': 'select_account'});
        final credential = await _auth.signInWithPopup(provider);
        final user = credential.user;
        if (user == null) {
          throw const AuthFailure(
            'Não foi possível concluir o login com Google.',
          );
        }
        return _mapUser(user);
      } on FirebaseAuthException catch (e) {
        debugPrint('Google Web Auth error: ${e.code} - ${e.message}');
        throw AuthFailure(_mapFirebaseAuthError(e));
      } catch (e) {
        debugPrint('Google Web Auth unexpected error: $e');
        throw const AuthFailure('Não foi possível entrar com Google.');
      }
    }

    // Mobile: tenta Google Sign-In nativo primeiro; se o aparelho/emulador não
    // tiver conta Google nativa configurada, usa fallback OAuth do Firebase.
    try {
      await _ensureGoogleInitialized();
      final googleUser = await GoogleSignIn.instance.authenticate();
      final idToken = googleUser.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Não foi possível obter o token da conta Google.',
        );
      }
      final credential = GoogleAuthProvider.credential(idToken: idToken);
      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;
      if (user == null) {
        throw const AuthFailure(
          'Não foi possível concluir o login com Google.',
        );
      }
      return _mapUser(user);
    } on GoogleSignInException catch (e) {
      debugPrint('GoogleSignInException: ${e.code} - ${e.description}');
      if (e.code == GoogleSignInExceptionCode.canceled ||
          e.code == GoogleSignInExceptionCode.interrupted) {
        throw const AuthFailure('Login com Google cancelado.');
      }
      // Fallback para OAuth web (Chrome Custom Tabs) em emuladores sem conta Google
      return _signInWithGoogleWebFallback();
    } on FirebaseAuthException catch (e) {
      debugPrint('Google FirebaseAuthException: ${e.code} - ${e.message}');
      throw AuthFailure(_mapFirebaseAuthError(e));
    } on PlatformException catch (e) {
      debugPrint('Google PlatformException: ${e.code} - ${e.message}');
      return _signInWithGoogleWebFallback();
    } catch (e) {
      if (e is AuthFailure) rethrow;
      debugPrint('Google Sign-In fallback triggered: $e');
      return _signInWithGoogleWebFallback();
    }
  }

  Future<AuthUser> _signInWithGoogleWebFallback() async {
    try {
      final provider = GoogleAuthProvider()
        ..addScope('email')
        ..addScope('profile')
        ..setCustomParameters({'prompt': 'select_account'});
      final credential = await _auth.signInWithProvider(provider);
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure(
          'Não foi possível concluir o login com Google.',
        );
      }
      return _mapUser(user);
    } on FirebaseAuthException catch (e) {
      debugPrint('Google OAuth fallback error: ${e.code} - ${e.message}');
      throw AuthFailure(_mapFirebaseAuthError(e));
    } catch (e) {
      debugPrint('Google OAuth fallback unexpected: $e');
      throw AuthFailure(
        'Não foi possível entrar com Google ($e).',
      );
    }
  }

  @override
  Future<AuthUser> signInWithApple() async {
    try {
      final provider = AppleAuthProvider()
        ..addScope('email')
        ..addScope('name');
      final credential = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure('Não foi possível concluir o login com Apple.');
      }
      return _mapUser(user);
    } on FirebaseAuthException catch (e) {
      debugPrint('Apple FirebaseAuthException: ${e.code} - ${e.message}');
      if (e.code == 'operation-not-allowed' ||
          e.code == 'internal-error' ||
          e.code == 'invalid-credential') {
        throw const AuthFailure(
          'Login com Apple precisa ser ativado no Firebase Console (Authentication > Sign-in method > Apple) com uma conta Apple Developer.',
        );
      }
      throw AuthFailure(_mapFirebaseAuthError(e));
    } catch (e) {
      debugPrint('Apple Auth unexpected error: $e');
      throw const AuthFailure(
        'Login com Apple indisponível no momento. Verifique se o provedor Apple está ativado no Firebase Console.',
      );
    }
  }

  @override
  Future<AuthUser> signInAnonymously() async {
    try {
      final credential = await _auth.signInAnonymously();
      final user = credential.user;
      if (user == null) {
        throw const AuthFailure('Não foi possível entrar como visitante.');
      }
      return _mapUser(user);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseAuthError(e));
    } catch (_) {
      throw const AuthFailure(
        'Erro inesperado ao entrar como visitante. Tente novamente.',
      );
    }
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(_mapFirebaseAuthError(e));
    } catch (_) {
      throw const AuthFailure(
        'Não foi possível enviar o e-mail de recuperação.',
      );
    }
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb && _googleInitialized) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    await _auth.signOut();
  }

  String _mapFirebaseAuthError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'O endereço de e-mail informado não é válido.';
      case 'user-disabled':
        return 'Esta conta foi desativada.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou senha incorretos.';
      case 'email-already-in-use':
        return 'Já existe uma conta cadastrada com este e-mail.';
      case 'account-exists-with-different-credential':
        return 'Já existe uma conta com este e-mail usando outro método de login.';
      case 'weak-password':
        return 'A senha é muito fraca. Escolha uma senha mais forte.';
      case 'too-many-requests':
        return 'Muitas tentativas seguidas. Aguarde alguns instantes.';
      case 'network-request-failed':
        return 'Sem conexão com a internet. Verifique sua rede.';
      case 'web-context-cancelled':
      case 'canceled':
      case 'popup-closed-by-user':
        return 'Login cancelado.';
      case 'operation-not-allowed':
        return 'Este método de login precisa estar ativado no Firebase Console (Authentication > Sign-in method).';
      default:
        return e.message ?? 'Erro de autenticação (${e.code}).';
    }
  }
}
