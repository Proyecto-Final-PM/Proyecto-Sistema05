import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/usuario.dart';
import '../services/api_service.dart';
import '../services/auth_repository.dart';

class AuthProvider extends ChangeNotifier {
  AuthProvider({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final AuthRepository _authRepository = AuthRepository();
  final ApiService _apiService;

  Usuario? _usuario;
  bool _isLoading = false;
  bool _isInitializing = true;
  String? _errorMessage;

  Usuario? get usuario => _usuario;
  bool get isAuthenticated => _usuario != null;
  bool get isLoading => _isLoading;
  bool get isInitializing => _isInitializing;
  String? get errorMessage => _errorMessage;

  // Recuperar la sesión al iniciar la aplicación.
  Future<void> inicializarSesion() async {
    try {
      final token = await _apiService.obtenerToken();

      if (token == null || token.isEmpty) {
        _usuario = null;
        return;
      }

      // Restaurar primero el usuario guardado localmente.
      final preferences = await SharedPreferences.getInstance();
      final usuarioGuardado = preferences.getString('usuario');

      if (usuarioGuardado != null) {
        try {
          final datosGuardados = jsonDecode(usuarioGuardado);

          if (datosGuardados is Map<String, dynamic>) {
            final usuarioLocal = Usuario.fromJson(datosGuardados);

            if (usuarioLocal.id > 0) {
              _activarSesion(usuarioLocal);
            }
          }
        } catch (e) {
          debugPrint('No se pudo restaurar el usuario local: $e');
        }
      }

      // Intentar validar la sesión con el servidor.
      try {
        final respuesta = await _apiService.get('/auth/me');

        final datosUsuario = Map<String, dynamic>.from(respuesta);
        final usuario = Usuario.fromJson(datosUsuario);

        await preferences.setString(
          'usuario',
          jsonEncode(usuario.toJson()),
        );

        _activarSesion(usuario);
      } on ApiException catch (e) {
        if (e.statusCode == 401) {
          await _limpiarSesion();
        }
        // Si no hay conexión, se conserva la sesión local.
      }
    } catch (e) {
      debugPrint('Error al inicializar la sesión: $e');
    } finally {
      _isInitializing = false;
      notifyListeners();
    }
  }

  void _activarSesion(Usuario usuario) {
    _apiService.startSession(usuario, logout);
    _usuario = usuario;
  }

  Future<void> _limpiarSesion() async {
    final activeSession = _apiService.cache.session != null;
    final cleanup = activeSession ? _apiService.endSession() : null;
    final preferences = await SharedPreferences.getInstance();
    if (cleanup == null) {
      await _apiService.endSession(
        storedUserId: _usuarioGuardadoId(preferences),
      );
    } else {
      await cleanup;
    }
    await _apiService.eliminarToken();
    await preferences.remove('usuario');

    _usuario = null;
  }

  int? _usuarioGuardadoId(SharedPreferences preferences) {
    try {
      final raw = preferences.getString('usuario');
      if (raw == null) return null;
      final user = jsonDecode(raw);
      final id = user is Map ? user['id'] : null;
      return id is int && id > 0 ? id : null;
    } catch (_) {
      return null;
    }
  }

  // Iniciar sesión.
  Future<bool> login({required String correo, required String password}) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final respuesta = await _authRepository.login(
        correo: correo,
        password: password,
      );

      final token = respuesta['token'] as String;

      final usuarioJson = respuesta['usuario'] as Map<String, dynamic>;

      final usuario = Usuario.fromJson(usuarioJson);

      if (_apiService.cache.session != null) await _apiService.endSession();
      await _apiService.guardarToken(token);

      final preferences = await SharedPreferences.getInstance();

      await preferences.setString('usuario', jsonEncode(usuario.toJson()));

      _activarSesion(usuario);
      _isLoading = false;
      notifyListeners();

      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();

      return false;
    }
  }

  // Registrar usuario.
  Future<bool> registro({
    required String nombre,
    required String correo,
    required String password,
  }) async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      await _authRepository.registro(
        nombre: nombre,
        correo: correo,
        password: password,
      );

      _isLoading = false;
      notifyListeners();

      return true;
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
      _isLoading = false;
      notifyListeners();

      return false;
    }
  }

  // Cerrar sesión.
  Future<void> logout() async {
    await _limpiarSesion();
    _errorMessage = null;

    notifyListeners();
  }

  // Limpiar mensajes de error.
  void limpiarError() {
    _errorMessage = null;
    notifyListeners();
  }
}
