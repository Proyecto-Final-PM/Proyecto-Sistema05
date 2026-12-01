import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'api_service.dart';

// ISSUE #40: Servicio centralizado para detectar
// cambios de conectividad del dispositivo.
class ConectividadService extends ChangeNotifier {
  ConectividadService({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  StreamSubscription<List<ConnectivityResult>>? _suscripcion;

  Timer? _temporizador;

  bool _inicializado = false;
  bool _disposed = false;
  bool _estadoConocido = false;

  bool _hayRed = true;

  bool _requiereRecuperacion = false;
  bool _recuperandoConexion = false;

  // ISSUE #40: Invalidar recuperaciones anteriores.
  int _generacion = 0;

  // Evitar que una consulta inicial sobrescriba
  // un cambio de conectividad más reciente.
  int _versionRed = 0;

  // ISSUE #40: Identificar recuperaciones confirmadas.
  int _recuperacionesConfirmadas = 0;

  Future<bool> Function()? _alRecuperarConexion;

  bool get hayRed => _hayRed;

  bool get estadoConocido => _estadoConocido;

  bool get requiereRecuperacion => _requiereRecuperacion;

  bool get recuperandoConexion => _recuperandoConexion;

  // ISSUE #41: Identificar la ausencia confirmada de red.
  bool get sinRedConfirmada => _estadoConocido && !_hayRed;

  // ISSUE #41: Identificar si las operaciones de escritura
  // deben esperar a que se recupere la conexión.
  bool get escriturasRestringidas =>
      sinRedConfirmada || _requiereRecuperacion || _recuperandoConexion;

  // ISSUE #41: Mensaje correspondiente al estado de conexión.
  String? get avisoEscritura {
    if (sinRedConfirmada) {
      return 'No tienes conexión de red. '
          'Necesitas conexión para realizar esta operación.';
    }

    if (_recuperandoConexion) {
      return 'Se está comprobando la conexión con el servidor. '
          'Espera un momento antes de continuar.';
    }

    if (_requiereRecuperacion) {
      return 'No se ha recuperado la conexión con el servidor. '
          'Intenta nuevamente cuando esté disponible.';
    }

    return null;
  }

  // ISSUE #40: Verificar que una recuperación
  // pertenezca a la generación actual.
  bool _generacionVigente(int generacion) {
    return !_disposed && _generacion == generacion;
  }

  int get recuperacionesConfirmadas => _recuperacionesConfirmadas;

  // Evitar notificaciones después de dispose.
  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  // ISSUE #40: Iniciar la detección de cambios
  // de conectividad.
  Future<void> inicializar() async {
    if (_inicializado || _disposed) return;

    _inicializado = true;

    try {
      _suscripcion = _connectivity.onConnectivityChanged.listen(
        (resultados) {
          _versionRed++;

          _procesarConectividad(resultados);
        },

        onError: (Object error) {
          debugPrint(
            'No se pudo detectar el cambio '
            'de conectividad.',
          );
        },
      );

      final versionInicial = _versionRed;

      final resultados = await _connectivity.checkConnectivity();

      if (_disposed || versionInicial != _versionRed) {
        return;
      }

      _procesarConectividad(resultados);
    } catch (_) {
      // Las consultas HTTP determinarán si
      // realmente existe acceso al servidor.
      debugPrint('No se pudo consultar la conectividad inicial.');
    }
  }

  // ISSUE #40: Procesar los cambios de red.
  void _procesarConectividad(List<ConnectivityResult> resultados) {
    if (_disposed) return;

    final teniaRed = _hayRed;

    final estadoAnteriorConocido = _estadoConocido;

    _estadoConocido = true;

    _hayRed = resultados.any(
      (resultado) => resultado != ConnectivityResult.none,
    );

    final cambioRed = !estadoAnteriorConocido || teniaRed != _hayRed;

    if (!_hayRed) {
      // No realizar comprobaciones periódicas
      // mientras el dispositivo no tenga red.
      _detenerTemporizador();

      if (cambioRed) {
        notifyListeners();
      }

      return;
    }

    if (cambioRed) {
      notifyListeners();
    }

    // Una red disponible no garantiza que
    // el servidor esté funcionando.
    if (_requiereRecuperacion) {
      _iniciarTemporizador();

      unawaited(reintentarConexion());
    }
  }

  // ISSUE #41: Comprobar la conectividad antes de iniciar
  // una operación de escritura.
  void verificarConexionParaEscritura() {
    final aviso = avisoEscritura;

    if (aviso != null) {
      throw ApiException(
        aviso,
        esErrorDeConexion: true,
        resultadoIncierto: false,
      );
    }
  }

  // ISSUE #41: Registrar errores de conectividad
  // producidos durante una operación de escritura.
  void registrarErrorEscritura(ApiException error) {
    if (error.esErrorDeConexion) {
      marcarSinConexion();
    }
  }

  // ISSUE #40: Registrar un fallo de conectividad
  // detectado mediante una consulta HTTP.
  void marcarSinConexion() {
    if (_disposed) return;

    final cambio = !_requiereRecuperacion;

    _requiereRecuperacion = true;

    _iniciarTemporizador();

    if (cambio) {
      notifyListeners();
    }
  }

  // ISSUE #40: Registrar la función responsable
  // de validar la sesión y actualizar los recursos.
  void configurarRecuperacion(Future<bool> Function() callback) {
    if (_disposed) return;

    _alRecuperarConexion = callback;

    if (_requiereRecuperacion) {
      _iniciarTemporizador();
    }
  }

  // ISSUE #40: Eliminar el callback cuando
  // el coordinador deje de estar disponible.
  void eliminarRecuperacion() {
    if (_disposed) return;

    _alRecuperarConexion = null;

    limpiarEstado();
  }

  // ISSUE #40: Comprobar periódicamente la
  // recuperación mientras exista un fallo de red.
  void _iniciarTemporizador() {
    if (_disposed ||
        _temporizador != null ||
        !_requiereRecuperacion ||
        _alRecuperarConexion == null) {
      return;
    }

    // No iniciar comprobaciones si el dispositivo
    // informa que no dispone de ninguna red.
    if (_estadoConocido && !_hayRed) {
      return;
    }

    _temporizador = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_disposed) return;

      if (!_requiereRecuperacion) {
        _detenerTemporizador();

        return;
      }

      if (_estadoConocido && !_hayRed) {
        _detenerTemporizador();

        return;
      }

      if (_recuperandoConexion) {
        return;
      }

      unawaited(reintentarConexion());
    });
  }

  // ISSUE #40: Evitar comprobaciones simultáneas
  // y descartar resultados de sesiones anteriores.
  Future<bool> reintentarConexion() async {
    if (_disposed || _recuperandoConexion || !_requiereRecuperacion) {
      return false;
    }

    if (_estadoConocido && !_hayRed) {
      return false;
    }

    final callback = _alRecuperarConexion;

    if (callback == null) {
      return false;
    }

    final generacionActual = _generacion;

    _recuperandoConexion = true;

    notifyListeners();

    try {
      final recuperada = await callback();

      // Ignorar resultados de una sesión anterior.
      if (!_generacionVigente(generacionActual)) {
        return false;
      }

      // Si la red desapareció durante la consulta,
      // conservar el estado de recuperación pendiente.
      if (_estadoConocido && !_hayRed) {
        return false;
      }

      if (recuperada) {
        _requiereRecuperacion = false;

        _recuperacionesConfirmadas++;

        _detenerTemporizador();
      }

      return recuperada;
    } catch (_) {
      // Conservar la recuperación pendiente.
      return false;
    } finally {
      // Una recuperación antigua no debe modificar
      // el estado de una sesión nueva.
      if (_generacionVigente(generacionActual)) {
        _recuperandoConexion = false;

        if (_requiereRecuperacion) {
          _iniciarTemporizador();
        }

        // El operador escucha esta notificación
        // para recuperar sus consultas pendientes.
        notifyListeners();
      }
    }
  }

  // Detener las comprobaciones periódicas.
  void _detenerTemporizador() {
    _temporizador?.cancel();

    _temporizador = null;
  }

  // ISSUE #40: Limpiar el estado de recuperación
  // cuando finalice la sesión del usuario.
  void limpiarEstado() {
    if (_disposed) return;

    // Invalidar cualquier recuperación anterior.
    _generacion++;

    final cambio = _requiereRecuperacion || _recuperandoConexion;

    _requiereRecuperacion = false;
    _recuperandoConexion = false;

    _detenerTemporizador();

    if (cambio) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;

    // Invalidar operaciones pendientes.
    _generacion++;
    _versionRed++;

    _requiereRecuperacion = false;
    _recuperandoConexion = false;

    _detenerTemporizador();

    final suscripcion = _suscripcion;

    if (suscripcion != null) {
      unawaited(suscripcion.cancel());
    }

    _suscripcion = null;
    _alRecuperarConexion = null;

    super.dispose();
  }
}
