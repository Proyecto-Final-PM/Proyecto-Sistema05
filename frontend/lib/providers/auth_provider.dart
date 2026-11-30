import 'dart:async';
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

  // ISSUE #40: Identificar una sesión restaurada
  // utilizando información local.
  bool _sesionSinConexion = false;

  bool _disposed = false;

  // ISSUE #40: Identificar la sesión actual.
  int _versionSesion = 0;

  bool _validandoSesion = false;

  Timer? _temporizadorExpiracion;

  Future<void>? _cierreSesionPendiente;

  Usuario? get usuario => _usuario;

  bool get isAuthenticated => _usuario != null;

  bool get isLoading => _isLoading;

  bool get isInitializing => _isInitializing;

  String? get errorMessage => _errorMessage;

  bool get sesionSinConexion => _sesionSinConexion;

  bool get validandoSesion => _validandoSesion;

  int get versionSesion => _versionSesion;

  // ISSUE #40: Comprobar que una operación
  // pertenece a la sesión actual.
  bool _sesionVigente(int version) {
    return !_disposed && version == _versionSesion;
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;

    _versionSesion++;

    _detenerTemporizadorExpiracion();

    super.dispose();
  }

  // ISSUE #40: Obtener el contenido del JWT.
  Map<String, dynamic>? _obtenerContenidoToken(String token) {
    try {
      final partes = token.split('.');

      if (partes.length != 3) {
        return null;
      }

      final contenido = utf8.decode(
        base64Url.decode(base64Url.normalize(partes[1])),
      );

      final datos = jsonDecode(contenido);

      if (datos is! Map<String, dynamic>) {
        return null;
      }

      return datos;
    } catch (_) {
      return null;
    }
  }

  // ISSUE #40: Obtener la fecha de expiración.
  DateTime? _obtenerExpiracionToken(String token) {
    try {
      final datos = _obtenerContenidoToken(token);

      if (datos == null) {
        return null;
      }

      final expiracion = datos['exp'];

      if (expiracion is! num || !expiracion.isFinite || expiracion <= 0) {
        return null;
      }

      return DateTime.fromMillisecondsSinceEpoch(
        (expiracion * 1000).floor(),
        isUtc: true,
      );
    } catch (_) {
      return null;
    }
  }

  // ISSUE #40: Comprobar localmente la vigencia
  // temporal del JWT.
  bool _tokenVigente(String token) {
    final datos = _obtenerContenidoToken(token);

    final expiracion = _obtenerExpiracionToken(token);

    if (datos == null || expiracion == null) {
      return false;
    }

    final ahora = DateTime.now().toUtc();

    if (!expiracion.isAfter(ahora)) {
      return false;
    }

    final inicioValidez = datos['nbf'];

    if (inicioValidez != null) {
      final segundosActuales = ahora.millisecondsSinceEpoch / 1000;

      if (inicioValidez is! num ||
          !inicioValidez.isFinite ||
          inicioValidez > segundosActuales) {
        return false;
      }
    }

    return true;
  }

  // ISSUE #40: Programar el cierre de sesión
  // cuando expire el token.
  void _programarExpiracionToken(String token) {
    _detenerTemporizadorExpiracion();

    final expiracion = _obtenerExpiracionToken(token);

    if (expiracion == null) {
      return;
    }

    final version = _versionSesion;

    final restante = expiracion.difference(DateTime.now().toUtc());

    final duracion = restante.isNegative ? Duration.zero : restante;

    _temporizadorExpiracion = Timer(duracion, () {
      if (!_sesionVigente(version) || _usuario == null) {
        return;
      }

      unawaited(
        _cerrarSesionConMensaje(
          'Tu sesión ha expirado. '
          'Vuelve a iniciar sesión.',
        ),
      );
    });
  }

  void _detenerTemporizadorExpiracion() {
    _temporizadorExpiracion?.cancel();

    _temporizadorExpiracion = null;
  }

  // ISSUE #40: Recuperar el usuario almacenado
  // sin activar todavía la sesión.
  Usuario? _obtenerUsuarioLocal(SharedPreferences preferences) {
    try {
      final usuarioGuardado = preferences.getString('usuario');

      if (usuarioGuardado == null) {
        return null;
      }

      final datosGuardados = jsonDecode(usuarioGuardado);

      if (datosGuardados is! Map<String, dynamic>) {
        return null;
      }

      final usuarioLocal = Usuario.fromJson(datosGuardados);

      if (usuarioLocal.id <= 0) {
        return null;
      }

      return usuarioLocal;
    } catch (_) {
      return null;
    }
  }

  // Recuperar la sesión al iniciar la aplicación.
  Future<void> inicializarSesion() async {
    if (_disposed || _isLoading || _usuario != null) {
      return;
    }

    final version = ++_versionSesion;

    _isInitializing = true;
    _errorMessage = null;
    _sesionSinConexion = false;

    notifyListeners();

    try {
      final cierrePendiente = _cierreSesionPendiente;

      if (cierrePendiente != null) {
        await cierrePendiente;
      }

      if (!_sesionVigente(version)) return;

      final token = await _apiService.obtenerToken();

      final preferences = await SharedPreferences.getInstance();

      if (!_sesionVigente(version)) return;

      if (token == null || token.isEmpty) {
        await _limpiarSesion();

        return;
      }

      final usuarioLocal = _obtenerUsuarioLocal(preferences);

      // ISSUE #40: Consultar primero al servidor.
      try {
        final respuesta = await _apiService.get('/auth/me');

        if (!_sesionVigente(version)) return;

        if (respuesta is! Map) {
          throw ApiException('La respuesta de autenticación no es válida.');
        }

        final usuario = Usuario.fromJson(Map<String, dynamic>.from(respuesta));

        if (usuario.id <= 0) {
          throw ApiException('No se pudo identificar al usuario.');
        }

        // Evitar conservar información de otra cuenta.
        if (usuarioLocal != null &&
            (usuarioLocal.id != usuario.id ||
                usuarioLocal.rol != usuario.rol)) {
          await _apiService.endSession(storedUserId: usuarioLocal.id);
        }

        if (!_sesionVigente(version)) return;

        await preferences.setString('usuario', jsonEncode(usuario.toJson()));

        if (!_sesionVigente(version)) return;

        _activarSesion(usuario, token: token);
      } on ApiException catch (e) {
        if (!_sesionVigente(version)) return;

        // Una sesión rechazada no puede recuperarse
        // utilizando información almacenada.
        if (e.statusCode == 401 || e.statusCode == 403) {
          await _cerrarSesionConMensaje(
            e.statusCode == 401
                ? 'Tu sesión ha expirado o no es válida. '
                      'Vuelve a iniciar sesión.'
                : 'No tienes autorización para acceder '
                      'a esta sesión.',
          );

          return;
        }

        // ISSUE #40: Restaurar localmente únicamente
        // ante errores reales de conectividad.
        if (e.esErrorDeConexion && e.statusCode == null) {
          if (!_tokenVigente(token)) {
            await _cerrarSesionConMensaje(
              'Tu sesión ha expirado o no es válida. '
              'Necesitas conexión para iniciar sesión.',
            );

            return;
          }

          if (usuarioLocal != null) {
            _activarSesion(usuarioLocal, token: token, sinConexion: true);

            return;
          }

          _usuario = null;

          _errorMessage =
              'No hay conexión y no existe una '
              'sesión local disponible.';

          return;
        }

        // Los errores HTTP no autorizan una
        // restauración local de la sesión.
        _usuario = null;
        _sesionSinConexion = false;

        _errorMessage = 'No se pudo validar la sesión: ${e.message}';
      }
    } catch (_) {
      if (_sesionVigente(version)) {
        _usuario = null;
        _sesionSinConexion = false;

        _errorMessage = 'No se pudo recuperar la sesión.';
      }
    } finally {
      if (!_disposed) {
        _isInitializing = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #40: Activar exclusivamente la caché
  // correspondiente a la sesión autenticada.
  void _activarSesion(
    Usuario usuario, {
    required String token,
    bool sinConexion = false,
  }) {
    if (_disposed) return;

    _versionSesion++;

    final version = _versionSesion;

    _apiService.startSession(usuario, () async {
      // Una respuesta 401 de una sesión anterior
      // no debe cerrar una sesión nueva.
      if (!_sesionVigente(version)) return;

      await _cerrarSesionConMensaje(
        'Tu sesión ha expirado o no es válida. '
        'Vuelve a iniciar sesión.',
      );
    });

    _usuario = usuario;
    _sesionSinConexion = sinConexion;
    _errorMessage = null;

    _programarExpiracionToken(token);
  }

  // ISSUE #40: Validar la sesión al recuperar
  // la comunicación con el servidor.
  Future<bool> validarSesion() async {
    if (_disposed ||
        _usuario == null ||
        _validandoSesion ||
        _isLoading ||
        _isInitializing) {
      return false;
    }

    final version = _versionSesion;

    final usuarioActual = _usuario!;

    _validandoSesion = true;

    notifyListeners();

    try {
      final token = await _apiService.obtenerToken();

      if (!_sesionVigente(version)) {
        return false;
      }

      if (token == null || !_tokenVigente(token)) {
        await _cerrarSesionConMensaje(
          'Tu sesión ha expirado. '
          'Vuelve a iniciar sesión.',
        );

        return false;
      }

      final respuesta = await _apiService.get('/auth/me');

      if (!_sesionVigente(version)) {
        return false;
      }

      if (respuesta is! Map) {
        throw ApiException('La respuesta de autenticación no es válida.');
      }

      final usuarioValidado = Usuario.fromJson(
        Map<String, dynamic>.from(respuesta),
      );

      // No permitir que una validación cambie
      // silenciosamente la cuenta o su rol.
      if (usuarioValidado.id != usuarioActual.id ||
          usuarioValidado.rol != usuarioActual.rol) {
        await _cerrarSesionConMensaje(
          'La información de la sesión cambió. '
          'Vuelve a iniciar sesión.',
        );

        return false;
      }

      final preferences = await SharedPreferences.getInstance();

      if (!_sesionVigente(version)) {
        return false;
      }

      await preferences.setString(
        'usuario',
        jsonEncode(usuarioValidado.toJson()),
      );

      if (!_sesionVigente(version)) {
        return false;
      }

      // No reiniciar la caché si continúa
      // siendo la misma sesión.
      _usuario = usuarioValidado;
      _sesionSinConexion = false;
      _errorMessage = null;

      _programarExpiracionToken(token);

      notifyListeners();

      return true;
    } on ApiException catch (e) {
      // Comprobar la sesión antes de procesar
      // cualquier error de autorización.
      if (!_sesionVigente(version)) {
        return false;
      }

      if (e.statusCode == 401 || e.statusCode == 403) {
        await _cerrarSesionConMensaje(
          'La sesión ya no está autorizada. '
          'Vuelve a iniciar sesión.',
        );

        return false;
      }

      if (e.esErrorDeConexion && e.statusCode == null) {
        _sesionSinConexion = true;

        _errorMessage = e.message;

        notifyListeners();

        return false;
      }

      // Un error HTTP del servidor no debe
      // interpretarse como una recuperación exitosa.
      _errorMessage = 'No se pudo validar la sesión: ${e.message}';

      notifyListeners();

      return false;
    } catch (_) {
      if (_sesionVigente(version)) {
        _errorMessage = 'No se pudo validar la sesión.';

        notifyListeners();
      }

      return false;
    } finally {
      if (_sesionVigente(version)) {
        _validandoSesion = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #40: Cerrar sesión conservando
  // un mensaje explicativo para el usuario.
  Future<void> _cerrarSesionConMensaje(String mensaje) async {
    final limpieza = _limpiarSesion();

    final version = _versionSesion;

    try {
      await limpieza;

      if (_sesionVigente(version)) {
        _errorMessage = mensaje;
      }
    } catch (_) {
      if (_sesionVigente(version)) {
        _errorMessage =
            '$mensaje No se pudo completar '
            'la limpieza de la sesión local.';
      }
    } finally {
      if (_sesionVigente(version)) {
        notifyListeners();
      }
    }
  }

  // ISSUE #40: Invalidar la sesión inmediatamente
  // y eliminar su información persistente.
  Future<void> _limpiarSesion() {
    final pendiente = _cierreSesionPendiente;

    if (pendiente != null) {
      return pendiente;
    }

    _versionSesion++;

    _validandoSesion = false;

    _detenerTemporizadorExpiracion();

    final completer = Completer<void>();

    final limpieza = completer.future;

    _cierreSesionPendiente = limpieza;

    unawaited(
      _ejecutarLimpiezaSesion().then<void>(
        (_) {
          if (identical(_cierreSesionPendiente, limpieza)) {
            _cierreSesionPendiente = null;
          }

          completer.complete();
        },
        onError: (Object error, StackTrace stack) {
          if (identical(_cierreSesionPendiente, limpieza)) {
            _cierreSesionPendiente = null;
          }

          completer.completeError(error, stack);
        },
      ),
    );

    return limpieza;
  }

  Future<void> _ejecutarLimpiezaSesion() async {
    final activeSession = _apiService.cache.session != null;

    // Invalidar primero la sesión de caché.
    final cleanup = activeSession ? _apiService.endSession() : null;

    _usuario = null;
    _sesionSinConexion = false;

    notifyListeners();

    final preferences = await SharedPreferences.getInstance();

    try {
      if (cleanup == null) {
        await _apiService.endSession(
          storedUserId: _usuarioGuardadoId(preferences),
        );
      } else {
        await cleanup;
      }
    } finally {
      try {
        await _apiService.eliminarToken();
      } finally {
        await preferences.remove('usuario');
      }
    }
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
    if (_disposed || _isLoading || _isInitializing || _usuario != null) {
      return false;
    }

    _isLoading = true;
    _errorMessage = null;

    notifyListeners();

    final version = _versionSesion;

    try {
      final cierrePendiente = _cierreSesionPendiente;

      if (cierrePendiente != null) {
        await cierrePendiente;
      }

      if (!_sesionVigente(version)) {
        return false;
      }

      // El inicio de sesión siempre requiere
      // una respuesta exitosa del servidor.
      final respuesta = await _authRepository.login(
        correo: correo,
        password: password,
      );

      if (!_sesionVigente(version)) {
        return false;
      }

      final token = respuesta['token'] as String;

      final usuarioJson = respuesta['usuario'] as Map<String, dynamic>;

      final usuario = Usuario.fromJson(usuarioJson);

      if (token.isEmpty || usuario.id <= 0) {
        throw ApiException('La respuesta de autenticación no es válida.');
      }

      final preferences = await SharedPreferences.getInstance();

      if (!_sesionVigente(version)) {
        return false;
      }

      final usuarioAnterior = _usuarioGuardadoId(preferences);

      // Eliminar información de una cuenta anterior.
      if (_apiService.cache.session != null ||
          (usuarioAnterior != null && usuarioAnterior != usuario.id)) {
        await _apiService.endSession(storedUserId: usuarioAnterior);
      }

      if (!_sesionVigente(version)) {
        return false;
      }

      await _apiService.guardarToken(token);

      if (!_sesionVigente(version)) {
        return false;
      }

      await preferences.setString('usuario', jsonEncode(usuario.toJson()));

      if (!_sesionVigente(version)) {
        return false;
      }

      _activarSesion(usuario, token: token);

      return true;
    } catch (e) {
      if (_sesionVigente(version)) {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      }

      return false;
    } finally {
      if (!_disposed) {
        _isLoading = false;

        notifyListeners();
      }
    }
  }

  // Registrar usuario.
  Future<bool> registro({
    required String nombre,
    required String correo,
    required String password,
  }) async {
    if (_disposed || _isLoading || _isInitializing) {
      return false;
    }

    final version = _versionSesion;

    _isLoading = true;
    _errorMessage = null;

    notifyListeners();

    try {
      // El registro requiere conexión con el servidor.
      await _authRepository.registro(
        nombre: nombre,
        correo: correo,
        password: password,
      );

      return _sesionVigente(version);
    } catch (e) {
      if (_sesionVigente(version)) {
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      }

      return false;
    } finally {
      if (!_disposed) {
        _isLoading = false;

        notifyListeners();
      }
    }
  }

  // Cerrar sesión.
  Future<void> logout() async {
    if (_disposed) return;

    _errorMessage = null;

    final limpieza = _limpiarSesion();

    final version = _versionSesion;

    try {
      await limpieza;
    } catch (_) {
      if (_sesionVigente(version)) {
        _errorMessage =
            'No se pudo completar la limpieza '
            'de la sesión local.';
      }
    } finally {
      if (_sesionVigente(version)) {
        notifyListeners();
      }
    }
  }

  // Limpiar mensajes de error.
  void limpiarError() {
    _errorMessage = null;

    notifyListeners();
  }
}
