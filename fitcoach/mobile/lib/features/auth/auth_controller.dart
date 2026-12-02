import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_error.dart';
import '../../core/sync/record_store.dart';
import '../../data/remote.dart';
import '../../providers.dart';

enum AuthStatus { loading, signedOut, signedIn }

class AuthState {
  const AuthState({required this.status, this.user, this.onboarded = false});

  const AuthState.loading() : this(status: AuthStatus.loading);

  const AuthState.signedOut() : this(status: AuthStatus.signedOut);

  final AuthStatus status;
  final Map<String, dynamic>? user;
  final bool onboarded;

  String? get userId => user?['id'] as String?;
}

/// Entrada, cadastro e saída. Erros chegam à tela como [ApiException].
class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() {
    ref.read(sessionManagerProvider).onExpired = () {
      // Sessão recusada pelo servidor: volta ao login sem apagar dados.
      state = const AuthState.signedOut();
    };
    Future.microtask(_restore);
    return const AuthState.loading();
  }

  Future<void> _restore() async {
    Map<String, dynamic>? user;
    var onboarded = false;
    try {
      final session = ref.read(sessionManagerProvider);
      user = await session.load();
      if (user != null) onboarded = await _checkOnboarding(user['id'] as String);
      // A sessão pode ter sido recusada durante a consulta.
      if (session.refreshToken == null) user = null;
    } catch (_) {
      // Armazenamento indisponível: pede login.
      user = null;
    }
    if (!ref.mounted) return;
    state = user == null
        ? const AuthState.signedOut()
        : AuthState(status: AuthStatus.signedIn, user: user, onboarded: onboarded);
  }

  /// Usa o perfil guardado; só consulta o servidor se não houver cópia
  /// ou se a avaliação ainda constar como incompleta.
  Future<bool> _checkOnboarding(String userId) async {
    final database = ref.read(databaseProvider);
    var profile = await cachedProfile(database, userId);
    if (profile?['onboarding_completed'] != true) {
      try {
        profile = await refreshProfile(ref.read(apiProvider), database, userId);
      } on ApiException {
        // Sem conexão: vale o que estiver guardado.
      }
    }
    return profile?['onboarding_completed'] == true;
  }

  Future<void> login(String email, String password) =>
      _authenticate('auth/login/', {'email': email, 'password': password});

  Future<void> register(Map<String, dynamic> data) => _authenticate('auth/register/', data);

  Future<void> _authenticate(String path, Map<String, dynamic> data) async {
    final body = Map<String, dynamic>.from(
      await ref.read(apiProvider).post(path, data) as Map,
    );
    final user = Map<String, dynamic>.from(body['user'] as Map);
    await ref.read(sessionManagerProvider).start(
          access: body['access'] as String,
          refresh: body['refresh'] as String,
          user: user,
        );
    final onboarded = await _checkOnboarding(user['id'] as String);
    state = AuthState(status: AuthStatus.signedIn, user: user, onboarded: onboarded);
  }

  void completeOnboarding() {
    state = AuthState(status: AuthStatus.signedIn, user: state.user, onboarded: true);
  }

  Future<void> updateUser(Map<String, dynamic> user) async {
    await ref.read(sessionManagerProvider).updateUser(user);
    state = AuthState(status: state.status, user: user, onboarded: state.onboarded);
  }

  /// Sai da conta e apaga os dados deste usuário no aparelho.
  Future<void> logout() async {
    final session = ref.read(sessionManagerProvider);
    final refresh = session.refreshToken;
    if (refresh != null) {
      try {
        await ref.read(apiProvider).post('auth/logout/', {'refresh': refresh});
      } on ApiException {
        // Sem conexão, o token expira sozinho no servidor.
      }
    }
    await _forget();
  }

  Future<void> deleteAccount(String password) async {
    await ref.read(apiProvider).delete('account/', data: {'password': password});
    await _forget();
  }

  Future<void> _forget() async {
    final userId = state.userId;
    final database = ref.read(databaseProvider);
    await ref.read(sessionManagerProvider).clear();
    state = const AuthState.signedOut();
    // Criado aqui porque recordStoreProvider depende deste controlador.
    if (userId != null) await RecordStore(database, userId).wipe();
  }
}
