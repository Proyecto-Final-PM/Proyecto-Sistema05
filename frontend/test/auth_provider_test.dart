import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/services/api_service.dart';

const usuarioPrueba = <String, dynamic>{
  'id': 1,
  'nombre': 'Usuario de prueba',
  'correo': 'usuario.prueba@example.com',
  'rol': 'usuario',
};

// Generar un JWT simulado para comprobar su vigencia.
// No representa un token firmado por el backend.
String generarToken(DateTime expiracion) {
  String codificar(Map<String, dynamic> datos) {
    return base64Url.encode(utf8.encode(jsonEncode(datos))).replaceAll('=', '');
  }

  final encabezado = codificar({'alg': 'HS256', 'typ': 'JWT'});

  final contenido = codificar({
    'id': 1,
    'rol': 'usuario',
    'exp': expiracion.millisecondsSinceEpoch / 1000,
  });

  return '$encabezado.$contenido.firma-de-prueba';
}

String tokenVigente() {
  return generarToken(DateTime.now().add(const Duration(hours: 1)));
}

String tokenExpirado() {
  return generarToken(DateTime.now().subtract(const Duration(hours: 1)));
}

// Configurar almacenamiento local simulado.
void prepararAlmacenamiento({String? token, bool guardarUsuario = true}) {
  SharedPreferences.setMockInitialValues({
    'token': ?token,
    if (guardarUsuario) 'usuario': jsonEncode(usuarioPrueba),
    'modo_oscuro': true,
  });
}

// Simular las respuestas del backend.
class BackendDePrueba {
  bool sinConexion = false;

  int codigoRespuesta = 200;

  int consultasAuth = 0;

  Map<String, dynamic> usuarioRespuesta = Map<String, dynamic>.from(
    usuarioPrueba,
  );

  Completer<void>? consultaIniciada;

  Completer<void>? liberarConsulta;

  late final Dio dio;

  late final ApiService api;

  BackendDePrueba() {
    dio = Dio(BaseOptions(baseUrl: 'http://localhost:3000/api'));

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (options.path == '/auth/me') {
            consultasAuth++;

            final iniciada = consultaIniciada;

            if (iniciada != null && !iniciada.isCompleted) {
              iniciada.complete();
            }

            final pendiente = liberarConsulta;

            if (pendiente != null) {
              await pendiente.future;
            }
          }

          // Simular un fallo real de conectividad.
          if (sinConexion) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.connectionError,
                error: 'Sin conexión',
              ),
            );

            return;
          }

          // Simular errores HTTP del servidor.
          if (codigoRespuesta != 200) {
            handler.reject(
              DioException(
                requestOptions: options,
                type: DioExceptionType.badResponse,
                response: Response<dynamic>(
                  requestOptions: options,
                  statusCode: codigoRespuesta,
                  data: {'error': 'Error HTTP $codigoRespuesta'},
                ),
              ),
            );

            return;
          }

          // Simular usuario autenticado.
          if (options.path == '/auth/me') {
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: usuarioRespuesta,
              ),
            );

            return;
          }

          // Simular categorías para comprobar la caché.
          if (options.path == '/categorias') {
            handler.resolve(
              Response<dynamic>(
                requestOptions: options,
                statusCode: 200,
                data: [
                  {'id': 1, 'nombre': 'Plástico'},
                ],
              ),
            );

            return;
          }

          handler.reject(
            DioException(
              requestOptions: options,
              type: DioExceptionType.badResponse,
              response: Response<dynamic>(
                requestOptions: options,
                statusCode: 404,
                data: {'error': 'Ruta no encontrada'},
              ),
            ),
          );
        },
      ),
    );

    api = ApiService.withClient(dio);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendDePrueba backend;

  late AuthProvider provider;

  setUp(() {
    prepararAlmacenamiento(guardarUsuario: false);

    backend = BackendDePrueba();

    provider = AuthProvider(apiService: backend.api);
  });

  tearDown(() {
    provider.dispose();

    backend.dio.close(force: true);
  });

  group('ISSUE #40 - AuthProvider', () {
    test('01. Inicio sin sesión guardada', () async {
      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.isInitializing, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.sesionSinConexion, isFalse);

      expect(backend.consultasAuth, 0);
    });

    test('02. Restaurar sesión con conexión', () async {
      prepararAlmacenamiento(token: tokenVigente());

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isTrue);
      expect(provider.isInitializing, isFalse);
      expect(provider.usuario?.id, 1);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, isNull);

      expect(backend.consultasAuth, 1);
      expect(backend.api.cache.session, isNotNull);
    });

    test('03. Restaurar sesión sin conexión con JWT vigente', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isTrue);
      expect(provider.usuario?.id, 1);
      expect(provider.sesionSinConexion, isTrue);
      expect(provider.isInitializing, isFalse);

      expect(backend.api.cache.session, isNotNull);
    });

    test('04. Rechazar JWT expirado sin conexión', () async {
      prepararAlmacenamiento(token: tokenExpirado());

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, contains('expirado'));

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);
      expect(backend.api.cache.session, isNull);
    });

    test('05. Rechazar JWT inválido sin conexión', () async {
      prepararAlmacenamiento(token: 'token-invalido');

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, isNotNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);
    });

    test('06. No restaurar sin usuario almacenado', () async {
      prepararAlmacenamiento(token: tokenVigente(), guardarUsuario: false);

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.sesionSinConexion, isFalse);

      expect(provider.errorMessage, contains('sesión local'));
    });

    test('07. Error 401 elimina la sesión almacenada', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.codigoRespuesta = 401;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, isNotNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);
      expect(backend.api.cache.session, isNull);
    });

    test('08. Error 403 rechaza la sesión almacenada', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.codigoRespuesta = 403;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, isNotNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);
    });

    test('09. Error 500 no activa una sesión local', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.codigoRespuesta = 500;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, contains('500'));
      expect(backend.api.cache.session, isNull);

      final preferences = await SharedPreferences.getInstance();

      // Conservar almacenamiento para un nuevo intento.
      expect(preferences.getString('token'), isNotNull);
      expect(preferences.getString('usuario'), isNotNull);
    });

    test('10. Error 503 no activa una sesión local', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.codigoRespuesta = 503;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, contains('503'));
      expect(backend.api.cache.session, isNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNotNull);
      expect(preferences.getString('usuario'), isNotNull);
    });

    test('11. Validar sesión al recuperar conexión', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.sesionSinConexion, isTrue);

      final versionAnterior = provider.versionSesion;

      final cacheAnterior = backend.api.cache.session;

      backend.sinConexion = false;

      final resultado = await provider.validarSesion();

      expect(resultado, isTrue);
      expect(provider.isAuthenticated, isTrue);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.validandoSesion, isFalse);
      expect(provider.errorMessage, isNull);

      expect(provider.versionSesion, versionAnterior);

      expect(backend.api.cache.session, same(cacheAnterior));

      expect(backend.consultasAuth, 2);
    });

    test('12. Invalidar sesión si cambia el rol', () async {
      prepararAlmacenamiento(token: tokenVigente());

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isTrue);

      backend.usuarioRespuesta = {...usuarioPrueba, 'rol': 'operador'};

      final resultado = await provider.validarSesion();

      expect(resultado, isFalse);
      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.errorMessage, contains('cambió'));
      expect(backend.api.cache.session, isNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
    });

    test('13. Logout elimina token, usuario y caché', () async {
      prepararAlmacenamiento(token: tokenVigente());

      await provider.inicializarSesion();

      await backend.api.get('/categorias');

      final cacheAnterior = await backend.api.cache.read('/categorias');

      expect(cacheAnterior, isNotNull);

      final versionAnterior = provider.versionSesion;

      await provider.logout();

      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.validandoSesion, isFalse);

      expect(provider.versionSesion, greaterThan(versionAnterior));

      expect(backend.api.cache.session, isNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);

      // Eliminar únicamente información de sesión.
      expect(preferences.getBool('modo_oscuro'), isTrue);

      expect(
        preferences.getKeys().where(
          (clave) => clave.startsWith('cache:v1:user:1:'),
        ),
        isEmpty,
      );
    });

    test('14. Cerrar sesión automáticamente al expirar JWT', () async {
      prepararAlmacenamiento(
        token: generarToken(DateTime.now().add(const Duration(seconds: 2))),
      );

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isTrue);
      expect(provider.sesionSinConexion, isTrue);

      final cierre = Completer<void>();

      void escucharSesion() {
        if (!provider.isAuthenticated &&
            provider.errorMessage != null &&
            !cierre.isCompleted) {
          cierre.complete();
        }
      }

      provider.addListener(escucharSesion);

      try {
        await cierre.future.timeout(const Duration(seconds: 5));
      } finally {
        provider.removeListener(escucharSesion);
      }

      expect(provider.isAuthenticated, isFalse);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, contains('expirado'));

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);
    });

    test('15. Descartar validación pendiente después del logout', () async {
      prepararAlmacenamiento(token: tokenVigente());

      await provider.inicializarSesion();

      backend.consultaIniciada = Completer<void>();

      backend.liberarConsulta = Completer<void>();

      final validacion = provider.validarSesion();

      await backend.consultaIniciada!.future;

      expect(provider.validandoSesion, isTrue);

      await provider.logout();

      backend.liberarConsulta!.complete();

      expect(await validacion, isFalse);

      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(provider.validandoSesion, isFalse);
      expect(backend.api.cache.session, isNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
      expect(preferences.getString('usuario'), isNull);
    });

    test('16. Impedir validaciones simultáneas', () async {
      prepararAlmacenamiento(token: tokenVigente());

      await provider.inicializarSesion();

      backend.consultaIniciada = Completer<void>();

      backend.liberarConsulta = Completer<void>();

      final primeraValidacion = provider.validarSesion();

      await backend.consultaIniciada!.future;

      expect(provider.validandoSesion, isTrue);

      final segundaValidacion = await provider.validarSesion();

      expect(segundaValidacion, isFalse);

      backend.liberarConsulta!.complete();

      expect(await primeraValidacion, isTrue);
      expect(provider.validandoSesion, isFalse);

      expect(backend.consultasAuth, 2);
    });

    test('17. Error 401 al recuperar conexión cierra sesión', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.isAuthenticated, isTrue);

      backend.sinConexion = false;

      backend.codigoRespuesta = 401;

      final resultado = await provider.validarSesion();

      expect(resultado, isFalse);
      expect(provider.isAuthenticated, isFalse);
      expect(provider.sesionSinConexion, isFalse);
      expect(provider.errorMessage, isNotNull);
      expect(backend.api.cache.session, isNull);

      final preferences = await SharedPreferences.getInstance();

      expect(preferences.getString('token'), isNull);
    });

    test('18. Error 503 no confirma recuperación de sesión', () async {
      prepararAlmacenamiento(token: tokenVigente());

      backend.sinConexion = true;

      await provider.inicializarSesion();

      expect(provider.sesionSinConexion, isTrue);

      backend.sinConexion = false;

      backend.codigoRespuesta = 503;

      final resultado = await provider.validarSesion();

      expect(resultado, isFalse);
      expect(provider.sesionSinConexion, isTrue);
      expect(provider.validandoSesion, isFalse);
      expect(provider.errorMessage, contains('503'));
    });

    test('19. Invalidar sesión si cambia el usuario', () async {
      prepararAlmacenamiento(token: tokenVigente());

      await provider.inicializarSesion();

      backend.usuarioRespuesta = {...usuarioPrueba, 'id': 2};

      final resultado = await provider.validarSesion();

      expect(resultado, isFalse);
      expect(provider.isAuthenticated, isFalse);
      expect(provider.usuario, isNull);
      expect(backend.api.cache.session, isNull);
    });
  });
}
