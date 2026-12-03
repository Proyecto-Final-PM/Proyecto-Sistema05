import 'dart:async';

import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';

import '../models/categoria.dart';
import '../models/evidencia.dart';
import '../models/historial.dart';
import '../models/solicitud.dart';
import '../services/api_service.dart';
import '../services/solicitud_service.dart';
import '../models/enums.dart';
import '../services/conectividad_service.dart';

// ISSUE #40: Estado independiente de cada consulta.
class EstadoConsulta {
  bool desdeCache = false;
  bool sinConexion = false;
  bool sinDatosEnCache = false;

  DateTime? fechaActualizacion;

  int _version = 0;

  int iniciar() {
    limpiar();
    return _version;
  }

  bool vigente(int version) => _version == version;

  void actualizar<T>(ResultadoConsulta<T> resultado) {
    desdeCache = resultado.desdeCache;
    sinConexion = resultado.desdeCache;
    sinDatosEnCache = false;
    fechaActualizacion = resultado.fechaActualizacion;
  }

  void registrarError(Object error) {
    desdeCache = false;
    fechaActualizacion = null;

    sinConexion = error is ApiException && error.esErrorDeConexion;

    sinDatosEnCache = error is ApiException && error.sinDatosEnCache;
  }

  void limpiar() {
    _version++;
    desdeCache = false;
    sinConexion = false;
    sinDatosEnCache = false;
    fechaActualizacion = null;
  }
}

class SolicitudProvider extends ChangeNotifier {
  SolicitudProvider({SolicitudService? solicitudService})
    : _solicitudService = solicitudService ?? SolicitudService();

  final SolicitudService _solicitudService;

  // ISSUE #41: Control centralizado de escrituras.
  ConectividadService? _conectividadService;

  bool _escribiendo = false;

  ApiException? _errorEscritura;

  // Operaciones cuyo resultado no ha sido confirmado.
  final Set<String> _escriturasInciertas = <String>{};

  // ISSUE #41: Operaciones inciertas que ya fueron
  // consultadas directamente con el servidor.
  final Set<String> _escriturasRevisadas = <String>{};

  bool get escribiendo => _escribiendo;

  ApiException? get errorEscritura => _errorEscritura;

  bool get creacionIncierta => _escriturasInciertas.contains('crear');

  bool edicionIncierta(int id) => _escriturasInciertas.contains('editar:$id');

  bool cancelacionIncierta(int id) =>
      _escriturasInciertas.contains('cancelar:$id');

  bool evidenciaIncierta(int id) =>
      _escriturasInciertas.contains('evidencia:$id');

  String? get avisoEscritura => _conectividadService?.avisoEscritura;

  bool get escriturasRestringidas =>
      _conectividadService?.escriturasRestringidas ?? false;

  // Vincular el servicio de conectividad con el provider.
  void vincularConectividad(ConectividadService servicio) {
    _conectividadService = servicio;
  }

  // ISSUE #41: Verificar las condiciones antes de escribir.
  bool _iniciarEscritura(String operacion) {
    if (_disposed || _escribiendo) {
      return false;
    }

    _errorEscritura = null;

    if (_escriturasInciertas.contains(operacion)) {
      _errorEscritura = ApiException(
        'Existe una operación anterior sin confirmar. '
        'Comprueba la información registrada antes de volver a enviar.',
        resultadoIncierto: true,
      );

      notifyListeners();

      return false;
    }

    try {
      _conectividadService?.verificarConexionParaEscritura();
    } on ApiException catch (error) {
      _errorEscritura = error;

      notifyListeners();

      return false;
    }

    _escribiendo = true;

    notifyListeners();

    return true;
  }

  // ISSUE #41: Registrar errores sin modificar
  // los estados independientes de las consultas.
  void _registrarErrorEscritura(Object error, String operacion) {
    final apiError = error is ApiException
        ? error
        : ApiException(
            'Ocurrió un error inesperado durante la operación. '
            'No se pudo confirmar el resultado.',
            resultadoIncierto: true,
          );

    _errorEscritura = apiError;

    if (apiError.resultadoIncierto) {
      _escriturasInciertas.add(operacion);

      // Cada nuevo fallo requiere una nueva comprobación.
      _escriturasRevisadas.remove(operacion);
    }

    _conectividadService?.registrarErrorEscritura(apiError);

    notifyListeners();
  }

  // ISSUE #41: Liberar el bloqueo únicamente
  // si la operación pertenece a la sesión actual.
  void _finalizarEscritura(int versionSesion) {
    if (!_sesionVigente(versionSesion)) return;

    _escribiendo = false;

    notifyListeners();
  }

  // ISSUE #40: Metadatos independientes de cada recurso.
  final estadoResumen = EstadoConsulta();
  final estadoListado = EstadoConsulta();
  final estadoDetalle = EstadoConsulta();
  final estadoCategorias = EstadoConsulta();
  final estadoHistorial = EstadoConsulta();
  final estadoEvidencias = EstadoConsulta();

  bool _disposed = false;
  int _versionSesion = 0;

  // ISSUE #40: Conservar los identificadores consultados
  // incluso cuando no exista información en caché.
  int? _idDetalleConsultado;
  int? _idHistorialConsultado;
  int? _idEvidenciasConsultado;

  bool _recuperandoConexion = false;

  bool get recuperandoConexion => _recuperandoConexion;

  // ISSUE #40: Identificar información almacenada en caché.
  bool get listadoDesdeCache => estadoListado.desdeCache;

  bool get resumenDesdeCache => estadoResumen.desdeCache;

  bool get resumenSinConexion => estadoResumen.sinConexion;

  bool get resumenSinDatosEnCache => estadoResumen.sinDatosEnCache;

  bool get detalleDesdeCache => estadoDetalle.desdeCache;

  bool get categoriasDesdeCache => estadoCategorias.desdeCache;

  bool get historialDesdeCache => estadoHistorial.desdeCache;

  bool get evidenciasDesdeCache => estadoEvidencias.desdeCache;

  // ISSUE #40: Fechas de última actualización.
  DateTime? get fechaActualizacionListado => estadoListado.fechaActualizacion;

  DateTime? get fechaActualizacionDetalle => estadoDetalle.fechaActualizacion;

  DateTime? get fechaActualizacionCategorias =>
      estadoCategorias.fechaActualizacion;

  DateTime? get fechaActualizacionHistorial =>
      estadoHistorial.fechaActualizacion;

  DateTime? get fechaActualizacionEvidencias =>
      estadoEvidencias.fechaActualizacion;

  // ISSUE #40: Identificar consultas sin conexión.
  bool get modoSinConexion =>
      estadoListado.sinConexion ||
      estadoDetalle.sinConexion ||
      estadoCategorias.sinConexion ||
      estadoHistorial.sinConexion ||
      estadoEvidencias.sinConexion;

  // Listado
  List<Solicitud> _solicitudes = [];

  List<Solicitud> get solicitudes => _solicitudes;

  // Resumen de solicitudes para la pantalla principal.
  List<Solicitud> _solicitudesResumen = [];
  List<Solicitud> get solicitudesResumen => _solicitudesResumen;

  bool _cargandoResumen = false;
  bool get cargandoResumen => _cargandoResumen;

  String? _errorResumen;
  String? get errorResumen => _errorResumen;

  bool _cargandoSolicitudes = false;

  bool get cargandoSolicitudes => _cargandoSolicitudes;

  String? _errorSolicitudes;

  String? get errorSolicitudes => _errorSolicitudes;

  // Categorías
  List<Categoria> _categorias = [];

  List<Categoria> get categorias => _categorias;

  bool _cargandoCategorias = false;

  bool get cargandoCategorias => _cargandoCategorias;

  String? _errorCategorias;

  String? get errorCategorias => _errorCategorias;

  // Filtros
  String _busqueda = '';

  String get busqueda => _busqueda;

  String? _estadoFiltro;

  String? get estadoFiltro => _estadoFiltro;

  int? _categoriaFiltro;

  int? get categoriaFiltro => _categoriaFiltro;

  bool? _canceladaFiltro;

  bool? get canceladaFiltro => _canceladaFiltro;

  // Detalle
  Solicitud? _solicitudSeleccionada;

  Solicitud? get solicitudSeleccionada => _solicitudSeleccionada;

  bool _cargandoDetalle = false;

  bool get cargandoDetalle => _cargandoDetalle;

  String? _errorDetalle;

  String? get errorDetalle => _errorDetalle;

  // Evidencias
  List<Evidencia> _evidencias = [];

  List<Evidencia> get evidencias => _evidencias;

  bool _cargandoEvidencias = false;

  bool get cargandoEvidencias => _cargandoEvidencias;

  String? _errorEvidencias;

  String? get errorEvidencias => _errorEvidencias;

  // Historial
  List<Historial> _historial = [];

  List<Historial> get historial => _historial;

  bool _cargandoHistorial = false;

  bool get cargandoHistorial => _cargandoHistorial;

  String? _errorHistorial;

  String? get errorHistorial => _errorHistorial;

  // Cancelación
  bool _cancelando = false;

  bool get cancelando => _cancelando;

  String? _errorCancelacion;

  String? get errorCancelacion => _errorCancelacion;

  // ISSUE #40: Identificar consultas en ejecución.
  bool get consultasPendientes =>
      _cargandoSolicitudes ||
      _cargandoCategorias ||
      _cargandoDetalle ||
      _cargandoHistorial ||
      _cargandoEvidencias;

  // ISSUE #40: Evitar actualizar una sesión anterior.
  bool _sesionVigente(int version) {
    return !_disposed && _versionSesion == version;
  }

  // ISSUE #40: Evitar notificaciones después de dispose.
  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  // ISSUE #40: Invalidar consultas pendientes.
  @override
  void dispose() {
    _disposed = true;
    _versionSesion++;

    _idDetalleConsultado = null;
    _idHistorialConsultado = null;
    _idEvidenciasConsultado = null;

    _recuperandoConexion = false;

    estadoListado.limpiar();
    estadoDetalle.limpiar();
    estadoCategorias.limpiar();
    estadoHistorial.limpiar();
    estadoEvidencias.limpiar();

    super.dispose();
  }

  // Obtener un mensaje adecuado según el tipo de error.
  String _mensajeError(Object error) {
    if (error is ApiException) {
      switch (error.statusCode) {
        case 400:
          return error.message.isNotEmpty
              ? error.message
              : 'Datos inválidos (400). Revisa los campos.';

        case 401:
          return error.message.isNotEmpty
              ? error.message
              : 'Tu sesión no es válida (401). '
                    'Vuelve a iniciar sesión.';

        case 403:
          return error.message.isNotEmpty
              ? error.message
              : 'No tienes permisos para realizar '
                    'esta acción (403).';

        case 404:
          return error.message.isNotEmpty
              ? error.message
              : 'La solicitud no fue encontrada (404).';

        case 409:
          return error.message.isNotEmpty
              ? error.message
              : 'Esta solicitud ya no se puede modificar '
                    'por su estado actual (409).';

        default:
          return error.message;
      }
    }

    return error.toString();
  }

  // ISSUE #40: Listar solicitudes aplicando los filtros
  // actuales y conservando los metadatos de caché.
  Future<void> cargarSolicitudes() async {
    if (_disposed) return;

    final version = estadoListado.iniciar();

    _cargandoSolicitudes = true;
    _errorSolicitudes = null;
    _solicitudes = [];

    notifyListeners();

    try {
      final resultado = await _solicitudService.listarSolicitudesConMetadatos(
        busqueda: _busqueda,
        estado: _estadoFiltro,
        categoriaId: _categoriaFiltro,
        cancelada: _canceladaFiltro,
      );

      if (!estadoListado.vigente(version)) return;

      _solicitudes = resultado.datos;

      estadoListado.actualizar(resultado);
    } catch (e) {
      if (!estadoListado.vigente(version)) return;

      _solicitudes = [];
      _errorSolicitudes = _mensajeError(e);

      estadoListado.registrarError(e);
    } finally {
      if (estadoListado.vigente(version)) {
        _cargandoSolicitudes = false;

        notifyListeners();
      }
    }
  }

  // Cargar solicitudes sin filtros para calcular el resumen principal.
  Future<void> cargarResumen() async {
    if (_disposed || _cargandoResumen) return;

    final version = estadoResumen.iniciar();
    final versionSesion = _versionSesion;

    _cargandoResumen = true;
    _errorResumen = null;

    notifyListeners();

    try {
      final resultado = await _solicitudService.listarSolicitudesConMetadatos();

      if (!_sesionVigente(versionSesion) || !estadoResumen.vigente(version)) {
        return;
      }

      _solicitudesResumen = resultado.datos;
      estadoResumen.actualizar(resultado);
    } catch (e) {
      if (!_sesionVigente(versionSesion) || !estadoResumen.vigente(version)) {
        return;
      }

      _errorResumen = _mensajeError(e);
      estadoResumen.registrarError(e);
    } finally {
      if (_sesionVigente(versionSesion) && estadoResumen.vigente(version)) {
        _cargandoResumen = false;
        notifyListeners();
      }
    }
  }

  // Contadores del resumen principal.
  int get totalSolicitudes => _solicitudesResumen.length;

  int get totalSolicitadas => _solicitudesResumen
      .where((s) => !s.cancelada && s.estado == EstadoSolicitud.solicitada)
      .length;

  int get totalAceptadas => _solicitudesResumen
      .where((s) => !s.cancelada && s.estado == EstadoSolicitud.aceptada)
      .length;

  int get totalEnRecoleccion => _solicitudesResumen
      .where((s) => !s.cancelada && s.estado == EstadoSolicitud.enRecoleccion)
      .length;

  int get totalFinalizadas => _solicitudesResumen
      .where((s) => !s.cancelada && s.estado == EstadoSolicitud.finalizada)
      .length;

  int get totalCanceladas =>
      _solicitudesResumen.where((s) => s.cancelada).length;

  // Solicitudes recientes del usuario.
  List<Solicitud> get solicitudesRecientes =>
      _solicitudesResumen.where((s) => !s.cancelada).toList()..sort((a, b) {
        final fechaA = a.fechaCreacion ?? DateTime(2000);
        final fechaB = b.fechaCreacion ?? DateTime(2000);
        return fechaB.compareTo(fechaA);
      });

  List<Solicitud> get ultimasTresSolicitudes =>
      solicitudesRecientes.take(3).toList();

  // Solicitudes que requieren atención del operador.
  List<Solicitud> get solicitudesPendientes => _solicitudesResumen
      .where((s) => !s.cancelada && s.estado == EstadoSolicitud.solicitada)
      .toList();

  List<Solicitud> get solicitudesEnRecoleccion => _solicitudesResumen
      .where((s) => !s.cancelada && s.estado == EstadoSolicitud.enRecoleccion)
      .toList();

  // Crear solicitud y refrescar el listado.
  Future<bool> crearSolicitud({
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
    bool refrescarListado = true,
  }) async {
    final solicitud = await crearSolicitudConResultado(
      categoriaId: categoriaId,
      descripcion: descripcion,
      direccion: direccion,
      latitud: latitud,
      longitud: longitud,
      refrescarListado: refrescarListado,
    );

    return solicitud != null;
  }

  // ISSUE #41: Crear una solicitud evitando envíos simultáneos
  // y conservando los errores de escritura.
  Future<Solicitud?> crearSolicitudConResultado({
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
    bool refrescarListado = true,
  }) async {
    const operacion = 'crear';

    final versionSesion = _versionSesion;

    if (!_iniciarEscritura(operacion)) {
      return null;
    }

    try {
      final solicitud = await _solicitudService.crearSolicitud(
        categoriaId: categoriaId,
        descripcion: descripcion,
        direccion: direccion,
        latitud: latitud,
        longitud: longitud,
      );

      if (!_sesionVigente(versionSesion)) return null;

      _escriturasInciertas.remove(operacion);

      if (refrescarListado) {
        await cargarSolicitudes();
      }

      if (!_sesionVigente(versionSesion)) return null;

      return solicitud;
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return null;

      _registrarErrorEscritura(e, operacion);

      return null;
    } finally {
      _finalizarEscritura(versionSesion);
    }
  }

  // ISSUE #41: Subir evidencia evitando envíos simultáneos.
  Future<bool> subirEvidencia({
    required int solicitudId,
    required XFile imagen,
  }) async {
    final operacion = 'evidencia:$solicitudId';

    final versionSesion = _versionSesion;

    if (!_iniciarEscritura(operacion)) {
      return false;
    }

    try {
      await _solicitudService.subirEvidencia(
        solicitudId: solicitudId,
        imagen: imagen,
      );

      if (!_sesionVigente(versionSesion)) return false;

      _escriturasInciertas.remove(operacion);

      // Actualizar las evidencias si la solicitud
      // continúa seleccionada en la pantalla de detalle.
      if (_solicitudSeleccionada?.id == solicitudId) {
        await cargarEvidencias(solicitudId);
      }

      return _sesionVigente(versionSesion);
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return false;

      _registrarErrorEscritura(e, operacion);

      return false;
    } finally {
      _finalizarEscritura(versionSesion);
    }
  }

  // ISSUE #41: Actualizar una solicitud conservando
  // los errores y evitando operaciones duplicadas.
  Future<bool> actualizarSolicitud({
    required int id,
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
  }) async {
    final operacion = 'editar:$id';

    final versionSesion = _versionSesion;

    if (!_iniciarEscritura(operacion)) {
      return false;
    }

    try {
      await _solicitudService.actualizarSolicitud(
        id: id,
        categoriaId: categoriaId,
        descripcion: descripcion,
        direccion: direccion,
        latitud: latitud,
        longitud: longitud,
      );

      if (!_sesionVigente(versionSesion)) return false;

      _escriturasInciertas.remove(operacion);

      await cargarSolicitudes();

      if (!_sesionVigente(versionSesion)) return false;

      if (_solicitudSeleccionada?.id == id) {
        await cargarDetalle(id);
      }

      return _sesionVigente(versionSesion);
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return false;

      _registrarErrorEscritura(e, operacion);

      return false;
    } finally {
      _finalizarEscritura(versionSesion);
    }
  }

  // Cambiar búsqueda.
  Future<void> cambiarBusqueda(String valor) async {
    _busqueda = valor;

    await cargarSolicitudes();
  }

  // Cambiar filtro de estado.
  Future<void> cambiarEstadoFiltro(String? estado) async {
    if (estado == 'cancelada') {
      _estadoFiltro = null;
      _canceladaFiltro = true;
    } else {
      _estadoFiltro = estado;
      _canceladaFiltro = estado == null ? null : false;
    }

    await cargarSolicitudes();
  }

  // Cambiar filtro de categoría.
  Future<void> cambiarCategoriaFiltro(int? categoriaId) async {
    _categoriaFiltro = categoriaId;

    await cargarSolicitudes();
  }

  // Cambiar filtro de cancelación.
  Future<void> cambiarCanceladaFiltro(bool? cancelada) async {
    _canceladaFiltro = cancelada;

    await cargarSolicitudes();
  }

  // Limpiar todos los filtros.
  Future<void> limpiarFiltros() async {
    _busqueda = '';
    _estadoFiltro = null;
    _categoriaFiltro = null;
    _canceladaFiltro = null;

    await cargarSolicitudes();
  }

  // Aplicar filtros provenientes de las tarjetas del dashboard.
  Future<void> aplicarFiltrosDashboard({
    String? estado,
    bool? cancelada,
  }) async {
    _busqueda = '';
    _estadoFiltro = estado;
    _categoriaFiltro = null;
    _canceladaFiltro = cancelada;

    await cargarSolicitudes();
  }

  // Cargar categorías.
  // ISSUE #40: Consultar categorías con metadatos.
  Future<void> cargarCategorias() async {
    if (_disposed || _cargandoCategorias) return;

    final version = estadoCategorias.iniciar();

    _cargandoCategorias = true;
    _errorCategorias = null;

    notifyListeners();

    try {
      final resultado = await _solicitudService.listarCategoriasConMetadatos();

      if (!estadoCategorias.vigente(version)) return;

      _categorias = resultado.datos;

      estadoCategorias.actualizar(resultado);
    } catch (e) {
      if (!estadoCategorias.vigente(version)) return;

      _categorias = [];
      _errorCategorias = _mensajeError(e);

      estadoCategorias.registrarError(e);
    } finally {
      if (estadoCategorias.vigente(version)) {
        _cargandoCategorias = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #40: Consultar detalle desde servidor o caché.
  Future<void> cargarDetalle(int id) async {
    if (_disposed) return;

    // Conservar el ID aunque no exista información almacenada.
    _idDetalleConsultado = id;

    final version = estadoDetalle.iniciar();

    _cargandoDetalle = true;
    _errorDetalle = null;
    _solicitudSeleccionada = null;

    notifyListeners();

    try {
      final resultado = await _solicitudService.obtenerSolicitudConMetadatos(
        id,
      );

      if (!estadoDetalle.vigente(version)) return;

      _solicitudSeleccionada = resultado.datos;

      estadoDetalle.actualizar(resultado);
    } catch (e) {
      if (!estadoDetalle.vigente(version)) return;

      _solicitudSeleccionada = null;
      _errorDetalle = _mensajeError(e);

      estadoDetalle.registrarError(e);
    } finally {
      if (estadoDetalle.vigente(version)) {
        _cargandoDetalle = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #40: Consultar metadatos de evidencias.
  Future<void> cargarEvidencias(int solicitudId) async {
    if (_disposed) return;

    // Conservar el identificador para recuperar la consulta.
    _idEvidenciasConsultado = solicitudId;

    final version = estadoEvidencias.iniciar();

    _cargandoEvidencias = true;
    _errorEvidencias = null;
    _evidencias = [];

    notifyListeners();

    try {
      final resultado = await _solicitudService.listarEvidenciasConMetadatos(
        solicitudId,
      );

      if (!estadoEvidencias.vigente(version)) return;

      _evidencias = resultado.datos;

      estadoEvidencias.actualizar(resultado);
    } catch (e) {
      if (!estadoEvidencias.vigente(version)) return;

      _evidencias = [];
      _errorEvidencias = _mensajeError(e);

      estadoEvidencias.registrarError(e);
    } finally {
      if (estadoEvidencias.vigente(version)) {
        _cargandoEvidencias = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #40: Consultar historial desde servidor o caché.
  Future<void> cargarHistorial(int solicitudId) async {
    if (_disposed) return;

    // Conservar el identificador para recuperar la consulta.
    _idHistorialConsultado = solicitudId;

    final version = estadoHistorial.iniciar();

    _cargandoHistorial = true;
    _errorHistorial = null;
    _historial = [];

    notifyListeners();

    try {
      final resultado = await _solicitudService.listarHistorialConMetadatos(
        solicitudId,
      );

      if (!estadoHistorial.vigente(version)) return;

      _historial = resultado.datos;

      estadoHistorial.actualizar(resultado);
    } catch (e) {
      if (!estadoHistorial.vigente(version)) return;

      _historial = [];
      _errorHistorial = _mensajeError(e);

      estadoHistorial.registrarError(e);
    } finally {
      if (estadoHistorial.vigente(version)) {
        _cargandoHistorial = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #40: Reintentar listado y categorías.
  Future<void> reintentarListado() async {
    if (_disposed) return;

    await Future.wait([cargarSolicitudes(), cargarCategorias()]);
  }

  // ISSUE #40: Reintentar información del detalle.
  Future<void> reintentarDetalle(int id) async {
    if (_disposed) return;

    await Future.wait([
      cargarDetalle(id),
      cargarHistorial(id),
      cargarEvidencias(id),
    ]);
  }

  // ISSUE #40: Recuperar únicamente los recursos
  // afectados por errores de conectividad.
  Future<bool> recuperarConexion() async {
    if (_disposed || _recuperandoConexion) {
      return false;
    }

    // ISSUE #41: Evitar interferir con escrituras en curso.
    if (_cancelando || _escribiendo) {
      return false;
    }

    final versionSesion = _versionSesion;

    _recuperandoConexion = true;

    notifyListeners();

    try {
      final consultas = <Future<void>>[];

      final idDetalle = _idDetalleConsultado;
      final idHistorial = _idHistorialConsultado;
      final idEvidencias = _idEvidenciasConsultado;

      // Recuperar el listado conservando los filtros.
      if (estadoListado.sinConexion && !_cargandoSolicitudes) {
        consultas.add(cargarSolicitudes());
      }

      // Recuperar el catálogo de categorías.
      if (estadoCategorias.sinConexion && !_cargandoCategorias) {
        consultas.add(cargarCategorias());
      }

      // Recuperar el detalle aunque la consulta
      // anterior no haya encontrado datos almacenados.
      if (estadoDetalle.sinConexion && !_cargandoDetalle && idDetalle != null) {
        consultas.add(cargarDetalle(idDetalle));
      }

      // Recuperar el historial correspondiente.
      if (estadoHistorial.sinConexion &&
          !_cargandoHistorial &&
          idHistorial != null) {
        consultas.add(cargarHistorial(idHistorial));
      }

      // Recuperar los metadatos de las evidencias.
      if (estadoEvidencias.sinConexion &&
          !_cargandoEvidencias &&
          idEvidencias != null) {
        consultas.add(cargarEvidencias(idEvidencias));
      }

      await Future.wait(consultas);

      // No actualizar una sesión que ya terminó.
      if (!_sesionVigente(versionSesion)) {
        return false;
      }

      // La recuperación de conectividad termina cuando
      // ya no existen fallos de red ni consultas pendientes.
      //
      // Los errores HTTP siguen visibles en cada recurso.
      return !modoSinConexion && !consultasPendientes;
    } catch (_) {
      return false;
    } finally {
      if (_sesionVigente(versionSesion)) {
        _recuperandoConexion = false;

        notifyListeners();
      }
    }
  }

  // ISSUE #41: Cancelar una solicitud únicamente
  // cuando sea posible comunicarse con el servidor.
  Future<bool> cancelarSolicitud(int id) async {
    if (_disposed || _cancelando || _escribiendo) {
      return false;
    }

    final operacion = 'cancelar:$id';

    final versionSesion = _versionSesion;

    _errorCancelacion = null;

    if (!_iniciarEscritura(operacion)) {
      _errorCancelacion = _errorEscritura?.message;

      notifyListeners();

      return false;
    }

    _cancelando = true;

    notifyListeners();

    try {
      await _solicitudService.cancelarSolicitud(id);

      if (!_sesionVigente(versionSesion)) return false;

      _escriturasInciertas.remove(operacion);

      await cargarSolicitudes();

      if (!_sesionVigente(versionSesion)) return false;

      if (_solicitudSeleccionada?.id == id) {
        await cargarDetalle(id);

        if (!_sesionVigente(versionSesion)) return false;

        if (_solicitudSeleccionada?.id == id) {
          await cargarHistorial(id);
        }
      }

      return _sesionVigente(versionSesion);
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return false;

      _registrarErrorEscritura(e, operacion);

      _errorCancelacion = _errorEscritura?.message;

      return false;
    } finally {
      if (_sesionVigente(versionSesion)) {
        _cancelando = false;

        _finalizarEscritura(versionSesion);
      }
    }
  }

  // ISSUE #41: Consultar directamente al servidor
  // para resolver una operación incierta.
  Future<T> _revisarEscritura<T>(
    String operacion,
    Future<T> Function() consultar,
  ) async {
    if (_disposed || _escribiendo || _recuperandoConexion) {
      throw ApiException('Existe otra operación en curso. Espera un momento.');
    }

    final versionSesion = _versionSesion;

    _escriturasRevisadas.remove(operacion);

    _escribiendo = true;
    _errorEscritura = null;

    notifyListeners();

    try {
      final resultado = await consultar();

      if (!_sesionVigente(versionSesion)) {
        throw ApiException('La sesión cambió durante la consulta.');
      }

      if (_escriturasInciertas.contains(operacion)) {
        _escriturasRevisadas.add(operacion);
      }

      return resultado;
    } catch (error) {
      if (_sesionVigente(versionSesion)) {
        final apiError = error is ApiException
            ? error
            : ApiException(
                'No se pudo comprobar la operación '
                'con el servidor.',
              );

        _errorEscritura = apiError;

        _conectividadService?.registrarErrorEscritura(apiError);

        notifyListeners();
      }

      rethrow;
    } finally {
      _finalizarEscritura(versionSesion);
    }
  }

  // ISSUE #41: Consultar las solicitudes registradas
  // sin utilizar información almacenada en caché.
  Future<List<Solicitud>> consultarCreacionIncierta() {
    return _revisarEscritura(
      'crear',
      () => _solicitudService.listarSolicitudesDesdeServidor(),
    );
  }

  // ISSUE #41: Consultar el estado real de una solicitud.
  Future<Solicitud> consultarSolicitudConfirmada(int id) {
    return _revisarEscritura(
      'editar:$id',
      () => _solicitudService.obtenerSolicitudDesdeServidor(id),
    );
  }

  // ISSUE #41: Consultar las evidencias reales
  // registradas en el servidor.
  Future<List<Evidencia>> consultarEvidenciasConfirmadas(int id) {
    return _revisarEscritura(
      'evidencia:$id',
      () => _solicitudService.listarEvidenciasDesdeServidor(id),
    );
  }

  // ISSUE #41: Resolver el bloqueo solamente después
  // de realizar una consulta real al servidor.
  bool _resolverEscrituraRevisada(String operacion) {
    if (_disposed ||
        _escribiendo ||
        _recuperandoConexion ||
        escriturasRestringidas) {
      return false;
    }

    if (!_escriturasInciertas.contains(operacion) ||
        !_escriturasRevisadas.contains(operacion)) {
      return false;
    }

    _escriturasInciertas.remove(operacion);
    _escriturasRevisadas.remove(operacion);

    _errorEscritura = null;

    if (operacion.startsWith('cancelar:')) {
      _errorCancelacion = null;
    }

    notifyListeners();

    return true;
  }

  // ISSUE #41: Resolver una creación después de revisar
  // las solicitudes registradas y confirmar la decisión.
  bool resolverCreacionIncierta({required bool confirmadoPorUsuario}) {
    if (!confirmadoPorUsuario) return false;

    return _resolverEscrituraRevisada('crear');
  }

  // ISSUE #41: Resolver una edición después de consultar
  // los datos actuales de la solicitud.
  bool resolverEdicionIncierta(int id, {required bool confirmadoPorUsuario}) {
    if (!confirmadoPorUsuario) return false;

    return _resolverEscrituraRevisada('editar:$id');
  }

  // ISSUE #41: Resolver una evidencia después de revisar
  // las fotografías registradas.
  bool resolverEvidenciaIncierta(int id, {required bool confirmadoPorUsuario}) {
    if (!confirmadoPorUsuario) return false;

    return _resolverEscrituraRevisada('evidencia:$id');
  }

  // ISSUE #41: Consultar una cancelación incierta
  // directamente con el servidor.
  Future<Solicitud> consultarCancelacionIncierta(int id) {
    return _revisarEscritura(
      'cancelar:$id',
      () => _solicitudService.obtenerSolicitudDesdeServidor(id),
    );
  }

  // ISSUE #41: Autorizar un nuevo intento de cancelación
  // únicamente después de revisar el estado actual.
  bool resolverCancelacionIncierta(
    int id, {
    required bool confirmadoPorUsuario,
  }) {
    if (!confirmadoPorUsuario) return false;

    return _resolverEscrituraRevisada('cancelar:$id');
  }

  // ISSUE #41: Comprobar una cancelación incierta
  // sin volver a enviar el PATCH.
  Future<bool> confirmarCancelacion(int id) async {
    if (_disposed || _escribiendo || !cancelacionIncierta(id)) {
      return false;
    }

    final versionSesion = _versionSesion;

    try {
      final solicitud = await consultarCancelacionIncierta(id);

      if (!_sesionVigente(versionSesion)) return false;

      if (!solicitud.cancelada) {
        _errorEscritura = ApiException(
          'La solicitud todavía aparece como no cancelada. '
          'Revisa su estado antes de autorizar otro intento.',
          resultadoIncierto: true,
        );

        _errorCancelacion = _errorEscritura?.message;

        notifyListeners();

        return false;
      }

      // El servidor confirma que la solicitud está cancelada.
      if (!_resolverEscrituraRevisada('cancelar:$id')) {
        return false;
      }

      await cargarSolicitudes();

      if (!_sesionVigente(versionSesion)) return false;

      if (_solicitudSeleccionada?.id == id) {
        await cargarDetalle(id);

        if (!_sesionVigente(versionSesion)) return false;

        if (_solicitudSeleccionada?.id == id) {
          await cargarHistorial(id);
        }
      }

      return _sesionVigente(versionSesion);
    } catch (error) {
      if (!_sesionVigente(versionSesion)) return false;

      _errorCancelacion =
          _errorEscritura?.message ?? 'No se pudo comprobar la cancelación.';

      notifyListeners();

      return false;
    }
  }

  // Obtener URL de una evidencia.
  String obtenerUrlEvidencia(Evidencia evidencia) {
    return _solicitudService.obtenerUrlEvidencia(evidencia);
  }

  // Obtener headers de autenticación para imágenes.
  Future<Map<String, String>> obtenerHeadersEvidencia() {
    return _solicitudService.obtenerHeadersEvidencia();
  }

  // ISSUE #40: Limpiar detalle e invalidar
  // consultas pendientes al salir de la pantalla.
  void limpiarDetalle() {
    if (_disposed) return;

    // Evitar recuperar un detalle que ya no está seleccionado.
    _idDetalleConsultado = null;
    _idHistorialConsultado = null;
    _idEvidenciasConsultado = null;

    estadoDetalle.limpiar();
    estadoHistorial.limpiar();
    estadoEvidencias.limpiar();

    _solicitudSeleccionada = null;
    _evidencias = [];
    _historial = [];

    _errorDetalle = null;
    _errorEvidencias = null;
    _errorHistorial = null;

    _cargandoDetalle = false;
    _cargandoEvidencias = false;
    _cargandoHistorial = false;

    notifyListeners();
  }

  // ISSUE #40: Limpiar información al cerrar
  // sesión o cambiar de cuenta.
  void limpiarDatosSesion() {
    if (_disposed) return;

    _versionSesion++;

    // ISSUE #41: Limpiar los estados de escritura.
    _escribiendo = false;

    _errorEscritura = null;

    _escriturasInciertas.clear();
    _escriturasRevisadas.clear();

    // Limpiar también los datos del resumen principal.
    _solicitudesResumen = [];

    _cargandoResumen = false;

    _errorResumen = null;

    // Invalidar la recuperación de la sesión anterior.
    _idDetalleConsultado = null;
    _idHistorialConsultado = null;
    _idEvidenciasConsultado = null;

    _recuperandoConexion = false;

    estadoListado.limpiar();
    estadoCategorias.limpiar();
    estadoDetalle.limpiar();
    estadoHistorial.limpiar();
    estadoEvidencias.limpiar();
    estadoResumen.limpiar();

    _solicitudes = [];
    _categorias = [];
    _solicitudSeleccionada = null;
    _historial = [];
    _evidencias = [];

    _errorSolicitudes = null;
    _errorCategorias = null;
    _errorDetalle = null;
    _errorHistorial = null;
    _errorEvidencias = null;
    _errorCancelacion = null;

    _cargandoSolicitudes = false;
    _cargandoCategorias = false;
    _cargandoDetalle = false;
    _cargandoHistorial = false;
    _cargandoEvidencias = false;
    _cancelando = false;

    _busqueda = '';
    _estadoFiltro = null;
    _categoriaFiltro = null;
    _canceladaFiltro = null;

    notifyListeners();
  }
}
