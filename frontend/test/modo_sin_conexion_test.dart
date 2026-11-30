import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:frontend/models/enums.dart';
import 'package:frontend/models/usuario.dart';
import 'package:frontend/providers/solicitud_provider.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/cache_service.dart';
import 'package:frontend/services/conectividad_service.dart';
import 'package:frontend/services/solicitud_service.dart';

const usuario = Usuario(
  id: 1,
  nombre: 'Usuario de prueba',
  correo: 'prueba@example.test',
  rol: RolUsuario.usuario,
);

Map<String, dynamic> solicitud({int id = 15, String descripcion = 'Papel'}) {
  return {
    'id': id,
    'usuario_id': 1,
    'categoria_id': 2,
    'descripcion': descripcion,
    'direccion': 'Dirección de prueba',
    'latitud': 21.9,
    'longitud': -102.3,
    'estado': 'solicitada',
    'cancelada': false,
    'cantidad_recolectada': null,
    'fecha_creacion': '2026-11-20T15:30:00Z',
  };
}

class BackendSimulado {
  bool sinConexion = false;

  int codigoRespuesta = 200;

  bool listadoVacio = false;

  String descripcion = 'Papel';

  final consultas = <RequestOptions>[];

  Completer<void>? consultaIniciada;
  Completer<void>? liberarConsulta;

  late final Dio dio;

  BackendSimulado() {
    dio = Dio();

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          consultas.add(options);

          final iniciada = consultaIniciada;

          if (iniciada != null && !iniciada.isCompleted) {
            iniciada.complete();
          }

          final pendiente = liberarConsulta;

          if (pendiente != null) {
            await pendiente.future;
          }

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

          final Object datos;

          switch (options.path) {
            case '/solicitudes':
              datos = listadoVacio ? [] : [solicitud(descripcion: descripcion)];

            case '/solicitudes/15':
              datos = solicitud(descripcion: descripcion);

            case '/categorias':
              datos = [
                {'id': 2, 'nombre': 'Papel'},
              ];

            case '/solicitudes/15/historial':
              datos = [];

            case '/solicitudes/15/evidencias':
              datos = [];

            default:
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

              return;
          }

          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: datos,
            ),
          );
        },
      ),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendSimulado backend;
  late CacheService cache;
  late ApiService api;
  late SolicitudProvider provider;
  late ConectividadService conectividad;

  late DateTime ahora;

  late int cierresSesion;

  setUp(() {
    SharedPreferences.setMockInitialValues({'token': 'token-de-prueba'});

    ahora = DateTime.utc(2026, 11, 30, 12);

    cierresSesion = 0;

    backend = BackendSimulado();

    cache = CacheService(now: () => ahora);

    api = ApiService.withClient(backend.dio, cache: cache);

    provider = SolicitudProvider(
      solicitudService: SolicitudService(apiService: api),
    );

    conectividad = ConectividadService();

    api.startSession(usuario, () async {
      cierresSesion++;

      await api.endSession();

      await api.eliminarToken();

      provider.limpiarDatosSesion();
    });
  });

  tearDown(() {
    conectividad.dispose();
    provider.dispose();
    backend.dio.close(force: true);
  });

  group('ISSUE #40 - Integración modo sin conexión', () {
    test('01. Obtener listado y categorías desde la API', () async {
      await provider.reintentarListado();

      expect(provider.solicitudes, hasLength(1));
      expect(provider.categorias, hasLength(1));

      expect(provider.listadoDesdeCache, isFalse);
      expect(provider.categoriasDesdeCache, isFalse);
      expect(provider.modoSinConexion, isFalse);

      expect(provider.errorSolicitudes, isNull);
      expect(provider.errorCategorias, isNull);

      expect(await cache.read('/solicitudes'), isNotNull);

      expect(await cache.read('/categorias'), isNotNull);
    });

    test('02. Recuperar listado y categorías sin conexión', () async {
      await provider.reintentarListado();

      backend.sinConexion = true;

      await provider.reintentarListado();

      expect(provider.solicitudes, hasLength(1));
      expect(provider.categorias, hasLength(1));

      expect(provider.listadoDesdeCache, isTrue);
      expect(provider.categoriasDesdeCache, isTrue);
      expect(provider.modoSinConexion, isTrue);

      expect(provider.errorSolicitudes, isNull);
      expect(provider.errorCategorias, isNull);
    });

    test('03. Informar cuando no existe información almacenada', () async {
      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      expect(provider.solicitudes, isEmpty);

      expect(provider.estadoListado.sinConexion, isTrue);

      expect(provider.estadoListado.sinDatosEnCache, isTrue);

      expect(provider.listadoDesdeCache, isFalse);

      expect(provider.errorSolicitudes, contains('información almacenada'));
    });

    test('04. Conservar la fecha original de la caché', () async {
      await provider.cargarSolicitudes();

      final fechaOriginal = (await cache.read('/solicitudes'))!.updatedAt;

      ahora = ahora.add(const Duration(minutes: 10));

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      expect(provider.fechaActualizacionListado, fechaOriginal);

      expect(provider.listadoDesdeCache, isTrue);
    });

    test('05. Actualizar información al recuperar conexión', () async {
      await provider.cargarSolicitudes();

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      expect(provider.listadoDesdeCache, isTrue);

      backend.sinConexion = false;

      backend.descripcion = 'Papel actualizado';

      ahora = ahora.add(const Duration(minutes: 5));

      expect(await provider.recuperarConexion(), isTrue);

      expect(provider.solicitudes.single.descripcion, 'Papel actualizado');

      expect(provider.listadoDesdeCache, isFalse);
      expect(provider.modoSinConexion, isFalse);

      expect((await cache.read('/solicitudes'))?.updatedAt, ahora);
    });

    test('06. Mantener información local si falla recuperación', () async {
      await provider.cargarSolicitudes();

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      expect(await provider.recuperarConexion(), isFalse);

      expect(provider.listadoDesdeCache, isTrue);
      expect(provider.modoSinConexion, isTrue);
      expect(provider.solicitudes, hasLength(1));
    });

    test('07. Error 401 invalida la sesión y limpia datos', () async {
      await provider.cargarSolicitudes();

      backend.codigoRespuesta = 401;

      await provider.cargarSolicitudes();

      expect(cierresSesion, 1);
      expect(cache.session, isNull);

      expect(provider.solicitudes, isEmpty);
      expect(provider.listadoDesdeCache, isFalse);

      expect(await api.obtenerToken(), isNull);
    });

    for (final codigo in [403, 500, 503]) {
      test('Error HTTP $codigo no utiliza la caché', () async {
        await provider.cargarSolicitudes();

        final entradaAnterior = await cache.read('/solicitudes');

        backend.codigoRespuesta = codigo;

        await provider.cargarSolicitudes();

        expect(provider.solicitudes, isEmpty);
        expect(provider.listadoDesdeCache, isFalse);
        expect(provider.modoSinConexion, isFalse);

        expect(provider.errorSolicitudes, contains('$codigo'));

        final entradaActual = await cache.read('/solicitudes');

        expect(entradaActual?.data, entradaAnterior?.data);

        expect(entradaActual?.updatedAt, entradaAnterior?.updatedAt);
      });
    }

    test('11. Recuperar detalle, historial y evidencias', () async {
      await provider.reintentarDetalle(15);

      expect(provider.solicitudSeleccionada?.id, 15);

      backend.sinConexion = true;

      await provider.reintentarDetalle(15);

      expect(provider.detalleDesdeCache, isTrue);
      expect(provider.historialDesdeCache, isTrue);
      expect(provider.evidenciasDesdeCache, isTrue);

      expect(provider.historial, isEmpty);
      expect(provider.evidencias, isEmpty);

      expect(provider.estadoHistorial.sinDatosEnCache, isFalse);

      expect(provider.estadoEvidencias.sinDatosEnCache, isFalse);

      backend.sinConexion = false;

      backend.descripcion = 'Detalle actualizado';

      expect(await provider.recuperarConexion(), isTrue);

      expect(
        provider.solicitudSeleccionada?.descripcion,
        'Detalle actualizado',
      );

      expect(provider.detalleDesdeCache, isFalse);
      expect(provider.historialDesdeCache, isFalse);
      expect(provider.evidenciasDesdeCache, isFalse);
    });

    test('12. Recuperar detalle que no tenía caché', () async {
      backend.sinConexion = true;

      await provider.reintentarDetalle(15);

      expect(provider.solicitudSeleccionada, isNull);

      expect(provider.estadoDetalle.sinDatosEnCache, isTrue);

      backend.sinConexion = false;

      expect(await provider.recuperarConexion(), isTrue);

      expect(provider.solicitudSeleccionada?.id, 15);

      expect(provider.modoSinConexion, isFalse);
    });

    test('13. Diferenciar listado vacío de caché inexistente', () async {
      backend.listadoVacio = true;

      await provider.cargarSolicitudes();

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      expect(provider.solicitudes, isEmpty);
      expect(provider.listadoDesdeCache, isTrue);

      expect(provider.estadoListado.sinDatosEnCache, isFalse);

      expect(provider.errorSolicitudes, isNull);
    });

    test('14. Conservar filtros durante recuperación', () async {
      await provider.cambiarEstadoFiltro('solicitada');

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      expect(provider.listadoDesdeCache, isTrue);

      backend.sinConexion = false;

      expect(await provider.recuperarConexion(), isTrue);

      expect(provider.estadoFiltro, 'solicitada');

      expect(backend.consultas.last.queryParameters['estado'], 'solicitada');

      expect(provider.listadoDesdeCache, isFalse);
    });

    test('15. No recuperar recursos que no fueron afectados', () async {
      await provider.reintentarListado();

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      backend.sinConexion = false;

      backend.consultas.clear();

      expect(await provider.recuperarConexion(), isTrue);

      expect(backend.consultas.map((consulta) => consulta.path), [
        '/solicitudes',
      ]);
    });

    test('16. Descartar consulta pendiente al cerrar sesión', () async {
      backend.consultaIniciada = Completer<void>();

      backend.liberarConsulta = Completer<void>();

      final consulta = provider.cargarSolicitudes();

      await backend.consultaIniciada!.future;

      await api.endSession();

      provider.limpiarDatosSesion();

      backend.liberarConsulta!.complete();

      await consulta;

      expect(provider.solicitudes, isEmpty);
      expect(provider.errorSolicitudes, isNull);
      expect(provider.consultasPendientes, isFalse);
      expect(provider.modoSinConexion, isFalse);
    });

    test('17. No recuperar detalle después de abandonar pantalla', () async {
      await provider.reintentarDetalle(15);

      backend.sinConexion = true;

      await provider.reintentarDetalle(15);

      expect(provider.modoSinConexion, isTrue);

      provider.limpiarDetalle();

      backend.sinConexion = false;

      backend.consultas.clear();

      expect(await provider.recuperarConexion(), isTrue);

      expect(backend.consultas, isEmpty);
      expect(provider.solicitudSeleccionada, isNull);
    });

    test('18. Coordinar recuperación mediante servicio central', () async {
      await provider.cargarSolicitudes();

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      conectividad.marcarSinConexion();

      expect(await conectividad.reintentarConexion(), isFalse);

      expect(conectividad.requiereRecuperacion, isTrue);

      backend.sinConexion = false;

      backend.descripcion = 'Información recuperada';

      expect(await conectividad.reintentarConexion(), isTrue);

      expect(conectividad.recuperacionesConfirmadas, 1);

      expect(conectividad.requiereRecuperacion, isFalse);

      expect(provider.modoSinConexion, isFalse);

      expect(provider.solicitudes.single.descripcion, 'Información recuperada');
    });

    test('19. Invalidar recuperación durante cierre de sesión', () async {
      await provider.cargarSolicitudes();

      backend.sinConexion = true;

      await provider.cargarSolicitudes();

      backend.sinConexion = false;

      backend.consultaIniciada = Completer<void>();

      backend.liberarConsulta = Completer<void>();

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      conectividad.marcarSinConexion();

      final recuperacion = conectividad.reintentarConexion();

      await backend.consultaIniciada!.future;

      conectividad.limpiarEstado();

      await api.endSession();

      provider.limpiarDatosSesion();

      backend.liberarConsulta!.complete();

      expect(await recuperacion, isFalse);

      expect(conectividad.recuperacionesConfirmadas, 0);

      expect(provider.solicitudes, isEmpty);
      expect(provider.modoSinConexion, isFalse);
      expect(provider.recuperandoConexion, isFalse);
    });
  });
}
