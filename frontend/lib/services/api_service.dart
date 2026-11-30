import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_config.dart';
import '../models/usuario.dart';
import 'cache_service.dart';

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

  Future<dynamic> post(String endpoint, {dynamic data}) {
    return _request('POST', endpoint, data: data);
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
        options: Options(method: method),
      );
      final status = response.statusCode ?? 0;
      if (status >= 200 && status < 300) {
        if (read != null) await cache.store(read, response.data);
        await _invalidateAfterMutation(session, method, endpoint);
      }
      return response.data;
      } on DioException catch (e) {
        final onSessionExpired = _onSessionExpired;

        if (e.response?.statusCode == 401 &&
            endpoint != '/auth/login' &&
            endpoint != '/auth/registro' &&
            session != null &&
            identical(session, cache.session) &&
            onSessionExpired != null) {
          await onSessionExpired();
        }

        // Si falla una consulta GET por problemas de conexión,
        // intentar recuperar la información desde la caché local.
        final esErrorDeConexion =
            e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout;

        if (method == 'GET' && read != null && esErrorDeConexion) {
          final cached = await cache.read(
            endpoint,
            query: queryParameters,
          );

          if (cached != null) {
            return cached.data;
          }
        }

        throw ApiException.fromDio(e);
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
    if (method == 'PUT' || method == 'PATCH') {
      final match = RegExp(r'^/solicitudes/([1-9][0-9]*)(/cancelar|/estado)?$')
          .firstMatch(endpoint);
      if (match != null) {
        await cache.invalidateSolicitudes(session, id: int.parse(match[1]!));
      }
    }
  }

  // Guardar token
  Future<void> guardarToken(String token) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('token', token);
  }

  // Recuperar token
  Future<String?> obtenerToken() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString('token');
  }

  // Eliminar token
  Future<void> eliminarToken() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove('token');
  }
}

// Manejo centralizado de errores
class ApiException implements Exception {
  final String message;
  final int? statusCode;

  ApiException(this.message, {this.statusCode});

  factory ApiException.fromDio(DioException error) {
    final statusCode = error.response?.statusCode;

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException(
          'La conexión tardó demasiado. Intenta nuevamente.',
          statusCode: statusCode,
        );

      case DioExceptionType.connectionError:
        return ApiException(
          'No se pudo conectar con el servidor. '
          'Verifica que el backend esté funcionando.',
          statusCode: statusCode,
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
