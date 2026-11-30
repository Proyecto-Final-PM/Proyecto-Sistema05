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

  // ISSUE #40: Metadatos independientes de cada recurso.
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
    if (_cargandoResumen) return;

    _cargandoResumen = true;
    _errorResumen = null;
    notifyListeners();

    try {
      _solicitudesResumen = await _solicitudService.listarSolicitudes();
    } catch (e) {
      _errorResumen = _mensajeError(e);
    } finally {
      _cargandoResumen = false;
      notifyListeners();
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

  // Crear solicitud y devolver el objeto para obtener su ID.
  Future<Solicitud?> crearSolicitudConResultado({
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
    bool refrescarListado = true,
  }) async {
    if (_disposed) return null;

    final versionSesion = _versionSesion;

    _errorSolicitudes = null;
    notifyListeners();

    try {
      final solicitud = await _solicitudService.crearSolicitud(
        categoriaId: categoriaId,
        descripcion: descripcion,
        direccion: direccion,
        latitud: latitud,
        longitud: longitud,
      );

      if (!_sesionVigente(versionSesion)) return null;

      if (refrescarListado) {
        await cargarSolicitudes();
      }

      if (!_sesionVigente(versionSesion)) return null;

      return solicitud;
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return null;

      _errorSolicitudes = _mensajeError(e);
      notifyListeners();

      return null;
    }
  }

  // Subir fotografía como evidencia de una solicitud.
  Future<bool> subirEvidencia({
    required int solicitudId,
    required XFile imagen,
  }) async {
    if (_disposed) return false;

    final versionSesion = _versionSesion;

    _errorSolicitudes = null;
    notifyListeners();

    try {
      await _solicitudService.subirEvidencia(
        solicitudId: solicitudId,
        imagen: imagen,
      );

      if (!_sesionVigente(versionSesion)) return false;

      return true;
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return false;

      _errorSolicitudes = _mensajeError(e);
      notifyListeners();

      return false;
    }
  }

  // Actualizar solicitud existente y refrescar
  // el listado y el detalle.
  Future<bool> actualizarSolicitud({
    required int id,
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
  }) async {
    if (_disposed) return false;

    final versionSesion = _versionSesion;

    _errorSolicitudes = null;

    notifyListeners();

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

      await cargarSolicitudes();

      if (!_sesionVigente(versionSesion)) return false;

      if (_solicitudSeleccionada?.id == id) {
        await cargarDetalle(id);
      }

      return _sesionVigente(versionSesion);
    } catch (e) {
      if (!_sesionVigente(versionSesion)) return false;

      _errorSolicitudes = _mensajeError(e);

      notifyListeners();

      return false;
    }
  }

  // Cambiar búsqueda.
  Future<void> cambiarBusqueda(String valor) async {
    _busqueda = valor;

    await cargarSolicitudes();
  }

  // Cambiar filtro de estado.
  Future<void> cambiarEstadoFiltro(String? estado) async {
    _estadoFiltro = estado;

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

    // Evitar interferir con una cancelación en curso.
    if (_cancelando) {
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

  // Cancelar solicitud.
  Future<bool> cancelarSolicitud(int id) async {
    if (_disposed || _cancelando) return false;

    final versionSesion = _versionSesion;

    _cancelando = true;
    _errorCancelacion = null;

    notifyListeners();

    try {
      await _solicitudService.cancelarSolicitud(id);

      if (!_sesionVigente(versionSesion)) return false;

      // Actualizar listado después de cancelar.
      await cargarSolicitudes();

      if (!_sesionVigente(versionSesion)) return false;

      // Actualizar detalle e historial si corresponde.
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

      _errorCancelacion = _mensajeError(e);

      return false;
    } finally {
      if (_sesionVigente(versionSesion)) {
        _cancelando = false;

        notifyListeners();
      }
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
