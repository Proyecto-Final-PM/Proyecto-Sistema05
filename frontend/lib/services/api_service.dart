import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';
import '../models/usuario.dart';
import 'cache_service.dart';

// ISSUE #40: Resultado de una consulta con información
// sobre el origen de los datos y su fecha de actualización.
class ResultadoConsulta<T> {
  final T datos;
  final bool desdeCache;
  final DateTime fechaActualizacion;

  const ResultadoConsulta({
    required this.datos,
    required this.desdeCache,
    required this.fechaActualizacion,
  });
}

class ApiService {
  static final ApiService _instance = ApiService._internal();

  factory ApiService() => _instance;

  final Dio _dio;
  final CacheService cache;

  Future<void> Function()? _onSessionExpired;

  ApiService._internal()
    : this.withClient(
        Dio(
          BaseOptions(
            baseUrl: ApiConfig.baseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 10),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
          ),
        ),
      );

  ApiService.withClient(this._dio, {CacheService? cache})
    : cache = cache ?? CacheService() {
    // Interceptor para agregar automáticamente el token JWT.
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final preferences = await SharedPreferences.getInstance();
          final token = preferences.getString('token');

          if (token != null && token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }

          handler.next(options);
        },
      ),
    );
  }

  void startSession(Usuario user, Future<void> Function() onSessionExpired) {
    _onSessionExpired = onSessionExpired;

    cache.startSession(user);
  }

  Future<void> endSession({int? storedUserId}) {
    _onSessionExpired = null;

    return cache.endSession(storedUserId: storedUserId);
  }

  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _request('GET', endpoint, queryParameters: queryParameters);
  }

  // ISSUE #40: Consulta GET que incluye los metadatos.
  Future<ResultadoConsulta<dynamic>> getConMetadatos(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    bool permitirCache = true,
  }) async {
    final resultado = await _request(
      'GET',
      endpoint,
      queryParameters: queryParameters,
      incluirMetadatos: true,
      permitirCache: permitirCache,
    );

    return resultado as ResultadoConsulta<dynamic>;
  }

  Future<dynamic> post(String endpoint, {dynamic data}) {
    return _request('POST', endpoint, data: data, permitirCache: false);
  }

  Future<dynamic> postMultipart(String endpoint, {required FormData data}) {
    return _request(
      'POST',
      endpoint,
      data: data,
      contentType: Headers.multipartFormDataContentType,
      permitirCache: false,
    );
  }

  Future<dynamic> put(String endpoint, {dynamic data}) {
    return _request('PUT', endpoint, data: data, permitirCache: false);
  }

  Future<dynamic> patch(String endpoint, {dynamic data}) {
    return _request('PATCH', endpoint, data: data, permitirCache: false);
  }

  // ISSUE #41: Identificar operaciones de escritura
  // correspondientes a solicitudes y evidencias.
  bool _esEscrituraSolicitud(String method, String endpoint) {
    final esEscritura =
        method == 'POST' ||
        method == 'PUT' ||
        method == 'PATCH' ||
        method == 'DELETE';

    return esEscritura &&
        (endpoint == '/solicitudes' || endpoint.startsWith('/solicitudes/'));
  }

  Future<dynamic> _request(
    String method,
    String endpoint, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    bool incluirMetadatos = false,
    bool permitirCache = true,
    String? contentType,
  }) async {
    final session = cache.session;

    // ISSUE #41: Diferenciar consultas de escrituras.
    final esEscritura = _esEscrituraSolicitud(method, endpoint);

    final read = method == 'GET'
        ? cache.beginRead(endpoint, queryParameters)
        : null;

    try {
      final response = await _dio.request(
        endpoint,
        data: data,
        queryParameters: queryParameters,
        options: Options(method: method, contentType: contentType),
      );

      // ISSUE #40: Evitar entregar datos de una sesión anterior.
      if (!identical(session, cache.session)) {
        throw ApiException('La sesión cambió durante la consulta.');
      }

      final status = response.statusCode ?? 0;

      final fechaActualizacion = DateTime.now().toUtc();

      // ISSUE #41: No considerar exitosa una respuesta
      // que no corresponda a un código HTTP 2xx.
      if (status < 200 || status >= 300) {
        throw ApiException(
          'El servidor no confirmó la operación.',
          statusCode: status,
          resultadoIncierto: esEscritura && (status == 0 || status >= 500),
        );
      }

      if (read != null) {
        await cache.store(read, response.data);
      }

      await _invalidateAfterMutation(session, method, endpoint);

      // Comprobar nuevamente después de las operaciones
      // asíncronas.
      if (!identical(session, cache.session)) {
        throw ApiException('La sesión cambió durante la consulta.');
      }

      // ISSUE #40: Identificar los datos obtenidos desde la API.
      if (incluirMetadatos) {
        return ResultadoConsulta<dynamic>(
          datos: response.data,
          desdeCache: false,
          fechaActualizacion: fechaActualizacion,
        );
      }

      return response.data;
    } on DioException catch (e) {
      final onSessionExpired = _onSessionExpired;

      // Una respuesta de una sesión anterior no debe afectar
      // a la sesión actual.
      if (!identical(session, cache.session)) {
        throw ApiException('La sesión cambió durante la consulta.');
      }

      // ISSUE #40 y #41: Una sesión expirada nunca
      // debe utilizar la caché.
      if (e.response?.statusCode == 401 &&
          endpoint != '/auth/login' &&
          endpoint != '/auth/registro' &&
          session != null &&
          onSessionExpired != null) {
        await onSessionExpired();
      }

      // ISSUE #41: Clasificar el error considerando
      // si corresponde a una operación de escritura.
      final error = ApiException.fromDio(e, esEscritura: esEscritura);

      // ISSUE #40: Recuperar información almacenada únicamente
      // cuando exista un error de conectividad y la consulta
      // permita utilizar la caché.
      if (permitirCache &&
          method == 'GET' &&
          read != null &&
          error.esErrorDeConexion &&
          identical(session, cache.session)) {
        final cached = await cache.read(endpoint, query: queryParameters);

        // Evitar entregar datos si la sesión cambió.
        if (!identical(session, cache.session)) {
          throw ApiException('La sesión cambió durante la consulta.');
        }

        if (cached != null) {
          // Conservar la fecha original de almacenamiento.
          if (incluirMetadatos) {
            return ResultadoConsulta<dynamic>(
              datos: cached.data,
              desdeCache: true,
              fechaActualizacion: cached.updatedAt,
            );
          }

          return cached.data;
        }

        throw ApiException(
          'No hay conexión y no existe información '
          'almacenada para esta consulta.',
          esErrorDeConexion: true,
          sinDatosEnCache: true,
        );
      }

      // ISSUE #41: Las operaciones de escritura
      // nunca recuperan resultados desde la caché.
      // Tampoco se reenvían automáticamente.
      throw error;
    }
  }

  Future<void> _invalidateAfterMutation(
    CacheSession? session,
    String method,
    String endpoint,
  ) async {
    if (method == 'POST' && endpoint == '/solicitudes') {
      await cache.invalidateSolicitudes(session);
    }

    // Invalidar la solicitud cuando se registra una evidencia.
    if (method == 'POST') {
      final match = RegExp(r'^/solicitudes/([1-9][0-9]*)/evidencias$')
          .firstMatch(endpoint);

      if (match != null) {
        await cache.invalidateSolicitudes(session, id: int.parse(match[1]!));
      }
    }

    if (method == 'PUT' || method == 'PATCH') {
      final match = RegExp(r'^/solicitudes/([1-9][0-9]*)(/cancelar|/estado)?$')
          .firstMatch(endpoint);

      if (match != null) {
        await cache.invalidateSolicitudes(session, id: int.parse(match[1]!));
      }
    }
  }

  // Guardar token.
  Future<void> guardarToken(String token) async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.setString('token', token);
  }

  // Recuperar token.
  Future<String?> obtenerToken() async {
    final preferences = await SharedPreferences.getInstance();

    return preferences.getString('token');
  }

  // Eliminar token.
  Future<void> eliminarToken() async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.remove('token');
  }
}

// Manejo centralizado de errores.
class ApiException implements Exception {
  final String message;

  final int? statusCode;

  // ISSUE #40: Clasificación de errores de conectividad.
  final bool esErrorDeConexion;

  final bool sinDatosEnCache;

  // ISSUE #41: Indica que no se puede determinar
  // si el servidor realizó una operación de escritura.
  final bool resultadoIncierto;

  ApiException(
    this.message, {
    this.statusCode,
    this.esErrorDeConexion = false,
    this.sinDatosEnCache = false,
    this.resultadoIncierto = false,
  });

  // ISSUE #41: Identificar errores de autenticación.
  bool get sesionExpirada => statusCode == 401;

  bool get accesoDenegado => statusCode == 403;

  // ISSUE #41: Identificar errores del servidor.
  bool get esErrorDelServidor =>
      statusCode != null && statusCode! >= 500 && statusCode! < 600;

  bool get servidorNoDisponible => statusCode == 503;

  bool get errorInternoServidor => statusCode == 500;

  factory ApiException.fromDio(DioException error, {bool esEscritura = false}) {
    final statusCode = error.response?.statusCode;

    // ISSUE #41: Mensajes específicos para errores HTTP.
    if (esEscritura && statusCode != null) {
      switch (statusCode) {
        case 401:
          return ApiException(
            'Tu sesión ha expirado. '
            'Inicia sesión nuevamente.',
            statusCode: statusCode,
          );

        case 403:
          return ApiException(
            'No tienes permisos para realizar esta operación.',
            statusCode: statusCode,
          );

        case 500:
          return ApiException(
            'Error 500: ocurrió un problema interno '
            'en el servidor. No se pudo confirmar la operación.',
            statusCode: statusCode,
            resultadoIncierto: true,
          );

        case 503:
          return ApiException(
            'Error 503: el servicio no está disponible '
            'temporalmente. No se pudo confirmar la operación.',
            statusCode: statusCode,
            resultadoIncierto: true,
          );
      }
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
        return ApiException(
          esEscritura
              ? 'No se pudo establecer conexión con el servidor. '
                    'Verifica tu conexión antes de continuar.'
              : 'La conexión tardó demasiado. Intenta nuevamente.',
          statusCode: statusCode,
          esErrorDeConexion: statusCode == null,
          resultadoIncierto: esEscritura,
        );

      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          esEscritura
              ? 'Se agotó el tiempo de espera. '
                    'No se pudo confirmar si el servidor '
                    'realizó la operación.'
              : 'La conexión tardó demasiado. Intenta nuevamente.',
          statusCode: statusCode,
          esErrorDeConexion: statusCode == null,
          resultadoIncierto: esEscritura,
        );

      case DioExceptionType.connectionError:
        return ApiException(
          esEscritura
              ? 'No se pudo comunicar con el servidor. '
                    'Verifica tu conexión. '
                    'No se pudo confirmar la operación.'
              : 'No se pudo conectar con el servidor. '
                    'Verifica que el backend esté funcionando.',
          statusCode: statusCode,
          esErrorDeConexion: statusCode == null,
          resultadoIncierto: esEscritura,
        );

      case DioExceptionType.badResponse:
        final responseData = error.response?.data;

        final resultadoIncierto =
            esEscritura && (statusCode == null || statusCode >= 500);

        if (responseData is Map && responseData['error'] != null) {
          return ApiException(
            responseData['error'].toString(),
            statusCode: statusCode,
            resultadoIncierto: resultadoIncierto,
          );
        }

        return ApiException(
          'Error del servidor (código $statusCode).',
          statusCode: statusCode,
          resultadoIncierto: resultadoIncierto,
        );

      case DioExceptionType.cancel:
        return ApiException(
          esEscritura
              ? 'El envío fue interrumpido. '
                    'No se pudo confirmar la operación.'
              : 'La solicitud fue cancelada.',
          statusCode: statusCode,
          resultadoIncierto: esEscritura,
        );

      default:
        return ApiException(
          esEscritura
              ? 'Ocurrió un error inesperado. '
                    'No se pudo confirmar la operación.'
              : 'Ocurrió un error inesperado al comunicarse '
                    'con el servidor.',
          statusCode: statusCode,
          resultadoIncierto: esEscritura,
        );
    }
  }

  @override
  String toString() => message;
}
