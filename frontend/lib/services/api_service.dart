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
  // Permite desactivar la recuperación desde caché cuando
  // se requiere información confirmada por el servidor.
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
    return _request('POST', endpoint, data: data);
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
    return _request('PUT', endpoint, data: data);
  }

  Future<dynamic> patch(String endpoint, {dynamic data}) {
    return _request('PATCH', endpoint, data: data);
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

      if (status >= 200 && status < 300) {
        if (read != null) {
          await cache.store(read, response.data);
        }

        await _invalidateAfterMutation(session, method, endpoint);
      }

      // Comprobar nuevamente después de las operaciones asíncronas.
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

      // Una sesión expirada nunca debe utilizar la caché.
      if (e.response?.statusCode == 401 &&
          endpoint != '/auth/login' &&
          endpoint != '/auth/registro' &&
          session != null &&
          onSessionExpired != null) {
        await onSessionExpired();
      }

      final error = ApiException.fromDio(e);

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

        // ISSUE #40: Informar cuando no exista información local.
        throw ApiException(
          'No hay conexión y no existe información '
          'almacenada para esta consulta.',
          esErrorDeConexion: true,
          sinDatosEnCache: true,
        );
      }

      // ISSUE #40: Si permitirCache es false, el error de red
      // se devuelve directamente sin recuperar datos locales.
      // Los errores HTTP tampoco deben ocultarse con la caché.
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

  ApiException(
    this.message, {
    this.statusCode,
    this.esErrorDeConexion = false,
    this.sinDatosEnCache = false,
  });

  factory ApiException.fromDio(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          'La conexión tardó demasiado. Intenta nuevamente.',
          statusCode: statusCode,
          esErrorDeConexion: statusCode == null,
        );

      case DioExceptionType.connectionError:
        return ApiException(
          'No se pudo conectar con el servidor. '
          'Verifica que el backend esté funcionando.',
          statusCode: statusCode,
          esErrorDeConexion: statusCode == null,
        );

      case DioExceptionType.badResponse:
        final responseData = error.response?.data;

        if (responseData is Map && responseData['error'] != null) {
          return ApiException(
            responseData['error'].toString(),
            statusCode: statusCode,
          );
        }

        return ApiException(
          'Error del servidor (código $statusCode).',
          statusCode: statusCode,
        );

      case DioExceptionType.cancel:
        return ApiException(
          'La solicitud fue cancelada.',
          statusCode: statusCode,
        );

      default:
        return ApiException(
          'Ocurrió un error inesperado al comunicarse con el servidor.',
          statusCode: statusCode,
        );
    }
  }

  @override
  String toString() => message;
}
