import 'dart:async';

import 'package:dio/dio.dart';
import 'package:image_picker/image_picker.dart';

import '../core/api_config.dart';
import '../models/categoria.dart';
import '../models/evidencia.dart';
import '../models/historial.dart';
import '../models/solicitud.dart';
import 'api_service.dart';

class SolicitudService {
  final ApiService _apiService;

  // ISSUE #40: Permite inyectar ApiService para realizar pruebas.
  SolicitudService({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  // Subir una fotografía como evidencia de una solicitud.
  Future<dynamic> subirEvidencia({
    required int solicitudId,
    required XFile imagen,
  }) async {
    final bytes = await imagen.readAsBytes();

    final formulario = FormData.fromMap({
      'imagen': MultipartFile.fromBytes(bytes, filename: imagen.name),
    });

    return _apiService.postMultipart(
      '/solicitudes/$solicitudId/evidencias',
      data: formulario,
    );
  }

  // ISSUE #40: Convierte los datos conservando los metadatos.
  ResultadoConsulta<T> _convertirResultado<T>(
    ResultadoConsulta<dynamic> resultado,
    T datos,
  ) {
    return ResultadoConsulta<T>(
      datos: datos,
      desdeCache: resultado.desdeCache,
      fechaActualizacion: resultado.fechaActualizacion,
    );
  }

  // Listar solicitudes con búsqueda y filtros.
  Future<List<Solicitud>> listarSolicitudes({
    String? busqueda,
    String? estado,
    int? categoriaId,
    bool? cancelada,
  }) async {
    final resultado = await listarSolicitudesConMetadatos(
      busqueda: busqueda,
      estado: estado,
      categoriaId: categoriaId,
      cancelada: cancelada,
    );

    return resultado.datos;
  }

  // ISSUE #40: Listado con origen y fecha de actualización.
  Future<ResultadoConsulta<List<Solicitud>>> listarSolicitudesConMetadatos({
    String? busqueda,
    String? estado,
    int? categoriaId,
    bool? cancelada,
  }) async {
    final Map<String, dynamic> parametros = {};

    if (busqueda != null && busqueda.trim().isNotEmpty) {
      parametros['q'] = busqueda.trim();
    }

    if (estado != null && estado.isNotEmpty) {
      parametros['estado'] = estado;
    }

    if (categoriaId != null) {
      parametros['categoria_id'] = categoriaId;
    }

    if (cancelada != null) {
      parametros['cancelada'] = cancelada;
    }

    final resultado = await _apiService.getConMetadatos(
      '/solicitudes',
      queryParameters: parametros.isEmpty ? null : parametros,
    );

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta de solicitudes no es válida.');
    }

    final solicitudes = respuesta
        .map((json) => Solicitud.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    return _convertirResultado(resultado, solicitudes);
  }

  // Crear una nueva solicitud.
  Future<Solicitud> crearSolicitud({
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
  }) async {
    final respuesta = await _apiService.post(
      '/solicitudes',
      data: {
        'categoria_id': categoriaId,
        'descripcion': descripcion,
        'direccion': direccion,
        'latitud': latitud,
        'longitud': longitud,
      },
    );

    if (respuesta is Map && respuesta['solicitud'] is Map) {
      return Solicitud.fromJson(
        Map<String, dynamic>.from(respuesta['solicitud']),
      );
    }

    if (respuesta is Map) {
      return Solicitud.fromJson(Map<String, dynamic>.from(respuesta));
    }

    throw ApiException('No se pudo crear la solicitud.');
  }

  // Actualizar una solicitud existente.
  Future<Solicitud> actualizarSolicitud({
    required int id,
    required int categoriaId,
    required String descripcion,
    required String direccion,
    required double latitud,
    required double longitud,
  }) async {
    final respuesta = await _apiService.put(
      '/solicitudes/$id',
      data: {
        'categoria_id': categoriaId,
        'descripcion': descripcion,
        'direccion': direccion,
        'latitud': latitud,
        'longitud': longitud,
      },
    );

    if (respuesta is Map && respuesta['solicitud'] is Map) {
      return Solicitud.fromJson(
        Map<String, dynamic>.from(respuesta['solicitud']),
      );
    }

    if (respuesta is Map) {
      return Solicitud.fromJson(Map<String, dynamic>.from(respuesta));
    }

    throw ApiException('No se pudo actualizar la solicitud.');
  }

  // Obtener el detalle de una solicitud.
  Future<Solicitud> obtenerSolicitud(int id) async {
    final resultado = await obtenerSolicitudConMetadatos(id);

    return resultado.datos;
  }

  // ISSUE #40: Detalle con origen y fecha de actualización.
  Future<ResultadoConsulta<Solicitud>> obtenerSolicitudConMetadatos(
    int id,
  ) async {
    final resultado = await _apiService.getConMetadatos('/solicitudes/$id');

    final respuesta = resultado.datos;

    if (respuesta is! Map) {
      throw ApiException('La respuesta de la solicitud no es válida.');
    }

    final solicitud = Solicitud.fromJson(Map<String, dynamic>.from(respuesta));

    if (solicitud.id != id) {
      throw ApiException('La solicitud recibida no corresponde al ID.');
    }

    return _convertirResultado(resultado, solicitud);
  }

  // Obtener el historial de una solicitud.
  Future<List<Historial>> listarHistorial(int solicitudId) async {
    final resultado = await listarHistorialConMetadatos(solicitudId);

    return resultado.datos;
  }

  // ISSUE #40: Historial con metadatos de caché.
  Future<ResultadoConsulta<List<Historial>>> listarHistorialConMetadatos(
    int solicitudId,
  ) async {
    final resultado = await _apiService.getConMetadatos(
      '/solicitudes/$solicitudId/historial',
    );

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta del historial no es válida.');
    }

    final historial = respuesta
        .map((json) => Historial.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    return _convertirResultado(resultado, historial);
  }

  // Cancelar una solicitud.
  Future<void> cancelarSolicitud(int id) async {
    await _apiService.patch('/solicitudes/$id/cancelar');
  }

  // Obtener categorías disponibles.
  Future<List<Categoria>> listarCategorias() async {
    final resultado = await listarCategoriasConMetadatos();

    return resultado.datos;
  }

  // ISSUE #40: Categorías con metadatos de caché.
  Future<ResultadoConsulta<List<Categoria>>>
  listarCategoriasConMetadatos() async {
    final resultado = await _apiService.getConMetadatos('/categorias');

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta de categorías no es válida.');
    }

    final categorias = respuesta
        .map((json) => Categoria.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    return _convertirResultado(resultado, categorias);
  }

  // Obtener evidencias de una solicitud.
  Future<List<Evidencia>> listarEvidencias(int solicitudId) async {
    final resultado = await listarEvidenciasConMetadatos(solicitudId);

    return resultado.datos;
  }

  // ISSUE #40: Evidencias con metadatos de caché.
  Future<ResultadoConsulta<List<Evidencia>>> listarEvidenciasConMetadatos(
    int solicitudId,
  ) async {
    final resultado = await _apiService.getConMetadatos(
      '/solicitudes/$solicitudId/evidencias',
    );

    final respuesta = resultado.datos;

    if (respuesta is! List) {
      throw ApiException('La respuesta de evidencias no es válida.');
    }

    final evidencias = respuesta
        .map((json) => Evidencia.fromJson(Map<String, dynamic>.from(json)))
        .toList();

    return _convertirResultado(resultado, evidencias);
  }

  // Construir la URL completa de una evidencia.
  String obtenerUrlEvidencia(Evidencia evidencia) {
    final baseUri = Uri.parse(ApiConfig.baseUrl);

    return baseUri.resolve(evidencia.url).toString();
  }

  // Obtener headers para cargar imágenes protegidas.
  Future<Map<String, String>> obtenerHeadersEvidencia() async {
    final token = await _apiService.obtenerToken();

    if (token == null || token.isEmpty) {
      throw ApiException('No hay una sesión autenticada.');
    }

    return {'Authorization': 'Bearer $token'};
  }
}
