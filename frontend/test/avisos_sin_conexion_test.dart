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

Map<String, dynamic> solicitud({
  int id = 15,
  String descripcion = 'Papel',
  bool cancelada = false,
  String estado = 'solicitada',
}) {
  return {
    'id': id,
    'usuario_id': 1,
    'categoria_id': 2,
    'descripcion': descripcion,
    'direccion': 'Direccion de prueba',
    'latitud': 21.9,
    'longitud': -102.3,
    'estado': estado,
    'cancelada': cancelada,
    'cantidad_recolectada': null,
    'fecha_creacion': '2026-11-20T15:30:00Z',
  };
}

// Backend simulado para las pruebas del ISSUE #41.
class BackendSimulado {
  bool sinConexion = false;

  int? codigoErrorEscritura;

  bool aplicarAntesDeFallar = false;

  final consultas = <RequestOptions>[];

  final solicitudes = <Map<String, dynamic>>[solicitud()];

  Completer<void>? escrituraIniciada;
  Completer<void>? liberarEscritura;

  int siguienteId = 16;

  late final Dio dio;

  BackendSimulado() {
    dio = Dio();

    dio.interceptors.add(InterceptorsWrapper(onRequest: _procesarPeticion));
  }

  // Contadores de peticiones.
  int get totalPost =>
      consultas.where((consulta) => consulta.method == 'POST').length;

  int get totalPut =>
      consultas.where((consulta) => consulta.method == 'PUT').length;

  int get totalPatch =>
      consultas.where((consulta) => consulta.method == 'PATCH').length;

  int get totalGet =>
      consultas.where((consulta) => consulta.method == 'GET').length;

  int get totalEscrituras => totalPost + totalPut + totalPatch;

  void _errorConexion(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    handler.reject(
      DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: 'Sin conexion',
      ),
    );
  }

  void _errorHttp(
    RequestOptions options,
    RequestInterceptorHandler handler,
    int codigo,
  ) {
    handler.reject(
      DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(
          requestOptions: options,
          statusCode: codigo,
          data: {'error': 'Error HTTP $codigo'},
        ),
      ),
    );
  }

  void _responder(
    RequestOptions options,
    RequestInterceptorHandler handler,
    Object datos, {
    int codigo = 200,
  }) {
    handler.resolve(
      Response<dynamic>(
        requestOptions: options,
        statusCode: codigo,
        data: datos,
      ),
    );
  }

  Future<void> _procesarPeticion(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    consultas.add(options);

    final esEscritura = options.method != 'GET';

    // Permitir simular peticiones simultaneas.
    if (esEscritura) {
      final iniciada = escrituraIniciada;

      if (iniciada != null && !iniciada.isCompleted) {
        iniciada.complete();
      }

      final pendiente = liberarEscritura;

      if (pendiente != null) {
        await pendiente.future;
      }
    }

    if (sinConexion && (!esEscritura || !aplicarAntesDeFallar)) {
      _errorConexion(options, handler);
      return;
    }

    if (esEscritura && codigoErrorEscritura != null) {
      _errorHttp(options, handler, codigoErrorEscritura!);

      return;
    }

    // CONSULTAR SOLICITUDES.
    if (options.method == 'GET' && options.path == '/solicitudes') {
      _responder(
        options,
        handler,
        solicitudes.map((item) => Map<String, dynamic>.from(item)).toList(),
      );

      return;
    }

    // CONSULTAR CATEGORIAS.
    if (options.method == 'GET' && options.path == '/categorias') {
      _responder(options, handler, [
        {'id': 2, 'nombre': 'Papel'},
      ]);

      return;
    }

    // CREAR SOLICITUD.
    if (options.method == 'POST' && options.path == '/solicitudes') {
      final datos = Map<String, dynamic>.from(options.data as Map);

      final nueva = {...solicitud(id: siguienteId++), ...datos};

      solicitudes.add(nueva);

      // Simular que el servidor guarda la solicitud,
      // pero la respuesta nunca llega al dispositivo.
      if (sinConexion && aplicarAntesDeFallar) {
        _errorConexion(options, handler);
        return;
      }

      _responder(options, handler, {
        'mensaje': 'Solicitud creada',
        'solicitud': Map<String, dynamic>.from(nueva),
      }, codigo: 201);

      return;
    }

    final segmentos = options.path
        .split('/')
        .where((segmento) => segmento.isNotEmpty)
        .toList();

    if (segmentos.length >= 2 && segmentos.first == 'solicitudes') {
      final id = int.tryParse(segmentos[1]);

      final indice = solicitudes.indexWhere((item) => item['id'] == id);

      if (indice == -1) {
        _errorHttp(options, handler, 404);
        return;
      }

      final actual = solicitudes[indice];

      // CONSULTAR DETALLE.
      if (options.method == 'GET' && segmentos.length == 2) {
        _responder(options, handler, Map<String, dynamic>.from(actual));

        return;
      }

      // CONSULTAR HISTORIAL O EVIDENCIAS.
      if (options.method == 'GET' &&
          segmentos.length == 3 &&
          (segmentos[2] == 'historial' || segmentos[2] == 'evidencias')) {
        _responder(options, handler, []);

        return;
      }

      // EDITAR SOLICITUD.
      if (options.method == 'PUT' && segmentos.length == 2) {
        actual.addAll(Map<String, dynamic>.from(options.data as Map));

        if (sinConexion && aplicarAntesDeFallar) {
          _errorConexion(options, handler);
          return;
        }

        _responder(options, handler, {
          'mensaje': 'Solicitud actualizada',
          'solicitud': Map<String, dynamic>.from(actual),
        });

        return;
      }

      // CANCELAR SOLICITUD.
      if (options.method == 'PATCH' &&
          segmentos.length == 3 &&
          segmentos[2] == 'cancelar') {
        if (actual['cancelada'] == true || actual['estado'] != 'solicitada') {
          _errorHttp(options, handler, 409);
          return;
        }

        actual['cancelada'] = true;

        if (sinConexion && aplicarAntesDeFallar) {
          _errorConexion(options, handler);
          return;
        }

        _responder(options, handler, {
          'mensaje': 'Solicitud cancelada',
          'solicitud': Map<String, dynamic>.from(actual),
        });

        return;
      }
    }

    _errorHttp(options, handler, 404);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late BackendSimulado backend;
  late CacheService cache;
  late ApiService api;
  late SolicitudProvider provider;
  late ConectividadService conectividad;

  late int cierresSesion;

  Future<bool> crearSolicitudPrueba() {
    return provider.crearSolicitud(
      categoriaId: 2,
      descripcion: 'Solicitud de prueba ISSUE 41',
      direccion: 'Direccion de prueba',
      latitud: 21.9,
      longitud: -102.3,
    );
  }

  Future<bool> editarSolicitudPrueba() {
    return provider.actualizarSolicitud(
      id: 15,
      categoriaId: 2,
      descripcion: 'Descripcion modificada',
      direccion: 'Direccion actualizada',
      latitud: 21.9,
      longitud: -102.3,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'token': 'token-de-prueba'});

    cierresSesion = 0;

    backend = BackendSimulado();

    cache = CacheService(now: () => DateTime.utc(2026, 11, 30, 12));

    api = ApiService.withClient(backend.dio, cache: cache);

    provider = SolicitudProvider(
      solicitudService: SolicitudService(apiService: api),
    );

    conectividad = ConectividadService();

    provider.vincularConectividad(conectividad);

    api.startSession(usuario, () async {
      cierresSesion++;

      await api.endSession();
      await api.eliminarToken();

      conectividad.limpiarEstado();
      provider.limpiarDatosSesion();
    });
  });

  tearDown(() {
    conectividad.dispose();
    provider.dispose();
    backend.dio.close(force: true);
  });

  group('ISSUE #41 - Operaciones de escritura', () {
    test('01. Consultar solicitudes desde el backend simulado', () async {
      await provider.cargarSolicitudes();

      expect(provider.solicitudes, hasLength(1));
      expect(provider.solicitudes.single.id, 15);
      expect(provider.listadoDesdeCache, isFalse);
      expect(backend.totalEscrituras, 0);
      expect(cierresSesion, 0);
    });

    test('02. Crear solicitud con conexion', () async {
      final resultado = await crearSolicitudPrueba();

      expect(resultado, isTrue);
      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(2));
      expect(provider.errorEscritura, isNull);
      expect(provider.creacionIncierta, isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('03. Editar solicitud con conexion', () async {
      final resultado = await editarSolicitudPrueba();

      expect(resultado, isTrue);
      expect(backend.totalPut, 1);

      expect(
        backend.solicitudes.first['descripcion'],
        'Descripcion modificada',
      );

      expect(provider.errorEscritura, isNull);
      expect(provider.edicionIncierta(15), isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('04. Cancelar solicitud con conexion', () async {
      await provider.cargarSolicitudes();

      final resultado = await provider.cancelarSolicitud(15);

      expect(resultado, isTrue);
      expect(backend.totalPatch, 1);
      expect(backend.solicitudes.first['cancelada'], isTrue);
      expect(provider.cancelacionIncierta(15), isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('05. Bloquear creacion sin conexion conocida', () async {
      conectividad.marcarSinConexion();

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 0);
      expect(backend.solicitudes, hasLength(1));

      expect(provider.errorEscritura?.esErrorDeConexion, isTrue);

      expect(provider.errorEscritura?.resultadoIncierto, isFalse);

      expect(provider.creacionIncierta, isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('06. Bloquear edicion sin conexion conocida', () async {
      conectividad.marcarSinConexion();

      final resultado = await editarSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPut, 0);

      expect(backend.solicitudes.first['descripcion'], 'Papel');

      expect(provider.errorEscritura?.esErrorDeConexion, isTrue);

      expect(provider.edicionIncierta(15), isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('07. Bloquear cancelacion sin conexion conocida', () async {
      await provider.cargarSolicitudes();

      conectividad.marcarSinConexion();

      final resultado = await provider.cancelarSolicitud(15);

      expect(resultado, isFalse);
      expect(backend.totalPatch, 0);
      expect(backend.solicitudes.first['cancelada'], isFalse);

      expect(provider.errorEscritura?.esErrorDeConexion, isTrue);

      expect(provider.cancelacionIncierta(15), isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('08. Permitir escritura al recuperar conexion', () async {
      conectividad.marcarSinConexion();

      expect(await crearSolicitudPrueba(), isFalse);
      expect(backend.totalPost, 0);

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      final recuperada = await conectividad.reintentarConexion();

      expect(recuperada, isTrue);
      expect(conectividad.escriturasRestringidas, isFalse);

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isTrue);
      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(2));
      expect(provider.errorEscritura, isNull);
    });

    test('09. Evitar dos creaciones simultaneas', () async {
      backend.escrituraIniciada = Completer<void>();
      backend.liberarEscritura = Completer<void>();

      final primera = crearSolicitudPrueba();

      await backend.escrituraIniciada!.future;

      try {
        expect(provider.escribiendo, isTrue);

        final segunda = await crearSolicitudPrueba();

        expect(segunda, isFalse);
        expect(backend.totalPost, 1);
      } finally {
        backend.liberarEscritura!.complete();
      }

      expect(await primera, isTrue);
      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(2));
      expect(provider.escribiendo, isFalse);
    });

    test('10. Evitar dos ediciones simultaneas', () async {
      backend.escrituraIniciada = Completer<void>();
      backend.liberarEscritura = Completer<void>();

      final primera = editarSolicitudPrueba();

      await backend.escrituraIniciada!.future;

      try {
        expect(provider.escribiendo, isTrue);

        final segunda = await editarSolicitudPrueba();

        expect(segunda, isFalse);
        expect(backend.totalPut, 1);
      } finally {
        backend.liberarEscritura!.complete();
      }

      expect(await primera, isTrue);
      expect(backend.totalPut, 1);
      expect(provider.escribiendo, isFalse);
    });

    test('11. Evitar dos cancelaciones simultaneas', () async {
      await provider.cargarSolicitudes();

      backend.escrituraIniciada = Completer<void>();
      backend.liberarEscritura = Completer<void>();

      final primera = provider.cancelarSolicitud(15);

      await backend.escrituraIniciada!.future;

      try {
        expect(provider.escribiendo, isTrue);

        final segunda = await provider.cancelarSolicitud(15);

        expect(segunda, isFalse);
        expect(backend.totalPatch, 1);
      } finally {
        backend.liberarEscritura!.complete();
      }

      expect(await primera, isTrue);
      expect(backend.totalPatch, 1);
      expect(backend.solicitudes.first['cancelada'], isTrue);
      expect(provider.escribiendo, isFalse);
    });

    test('12. Bloquear otra escritura mientras existe un envio', () async {
      backend.escrituraIniciada = Completer<void>();
      backend.liberarEscritura = Completer<void>();

      final creacion = crearSolicitudPrueba();

      await backend.escrituraIniciada!.future;

      try {
        expect(await editarSolicitudPrueba(), isFalse);
        expect(await provider.cancelarSolicitud(15), isFalse);

        expect(backend.totalPost, 1);
        expect(backend.totalPut, 0);
        expect(backend.totalPatch, 0);
      } finally {
        backend.liberarEscritura!.complete();
      }

      expect(await creacion, isTrue);
      expect(backend.totalEscrituras, 1);
      expect(provider.escribiendo, isFalse);
    });

    test('13. Error 401 durante la creacion cierra la sesion', () async {
      await provider.cargarSolicitudes();

      backend.codigoErrorEscritura = 401;

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 1);
      expect(cierresSesion, 1);
      expect(await api.obtenerToken(), isNull);
      expect(cache.session, isNull);
      expect(provider.solicitudes, isEmpty);
      expect(provider.creacionIncierta, isFalse);
      expect(provider.escribiendo, isFalse);
    });

    test('14. Error 403 no se confunde con falta de conexion', () async {
      backend.codigoErrorEscritura = 403;

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 1);
      expect(cierresSesion, 0);

      expect(provider.errorEscritura?.accesoDenegado, isTrue);

      expect(provider.errorEscritura?.esErrorDeConexion, isFalse);

      expect(provider.creacionIncierta, isFalse);
      expect(conectividad.escriturasRestringidas, isFalse);
      expect(backend.solicitudes, hasLength(1));
    });

    test('15. Error 500 se identifica como error interno', () async {
      backend.codigoErrorEscritura = 500;

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 1);

      expect(provider.errorEscritura?.errorInternoServidor, isTrue);

      expect(provider.errorEscritura?.esErrorDelServidor, isTrue);

      expect(provider.errorEscritura?.esErrorDeConexion, isFalse);

      expect(provider.creacionIncierta, isTrue);
      expect(conectividad.escriturasRestringidas, isFalse);
      expect(cierresSesion, 0);
    });

    test('16. Error 503 se identifica como servidor no disponible', () async {
      backend.codigoErrorEscritura = 503;

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 1);

      expect(provider.errorEscritura?.servidorNoDisponible, isTrue);

      expect(provider.errorEscritura?.esErrorDelServidor, isTrue);

      expect(provider.errorEscritura?.esErrorDeConexion, isFalse);

      expect(provider.creacionIncierta, isTrue);
      expect(conectividad.escriturasRestringidas, isFalse);
      expect(cierresSesion, 0);
    });

    test('17. Error 400 permite corregir y volver a enviar', () async {
      backend.codigoErrorEscritura = 400;

      expect(await crearSolicitudPrueba(), isFalse);

      expect(provider.creacionIncierta, isFalse);

      expect(provider.errorEscritura?.resultadoIncierto, isFalse);

      expect(backend.solicitudes, hasLength(1));

      backend.codigoErrorEscritura = null;

      expect(await crearSolicitudPrueba(), isTrue);
      expect(backend.totalPost, 2);
      expect(backend.solicitudes, hasLength(2));
      expect(provider.errorEscritura, isNull);
    });
    test('18. Fallo de conexion durante la creacion', () async {
      backend.sinConexion = true;

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(1));

      expect(provider.errorEscritura?.esErrorDeConexion, isTrue);

      expect(provider.errorEscritura?.resultadoIncierto, isTrue);

      expect(provider.creacionIncierta, isTrue);
      expect(conectividad.escriturasRestringidas, isTrue);
      expect(provider.escribiendo, isFalse);
    });

    test('19. Creacion registrada con respuesta perdida', () async {
      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      final resultado = await crearSolicitudPrueba();

      expect(resultado, isFalse);
      expect(backend.totalPost, 1);

      // El servidor si registro la solicitud.
      expect(backend.solicitudes, hasLength(2));

      expect(
        backend.solicitudes.last['descripcion'],
        'Solicitud de prueba ISSUE 41',
      );

      expect(provider.creacionIncierta, isTrue);
      expect(provider.escribiendo, isFalse);
    });

    test('20. Recuperar conexion no reenvia una creacion', () async {
      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      expect(await crearSolicitudPrueba(), isFalse);

      backend.sinConexion = false;

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      expect(await conectividad.reintentarConexion(), isTrue);

      expect(conectividad.escriturasRestringidas, isFalse);

      // La conexion se recupero, pero no se repite el POST.
      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(2));
      expect(provider.creacionIncierta, isTrue);

      // Un nuevo intento directo debe bloquearse.
      expect(await crearSolicitudPrueba(), isFalse);

      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(2));
    });

    test('21. Edicion registrada con respuesta perdida', () async {
      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      expect(await editarSolicitudPrueba(), isFalse);

      expect(backend.totalPut, 1);

      expect(
        backend.solicitudes.first['descripcion'],
        'Descripcion modificada',
      );

      expect(provider.edicionIncierta(15), isTrue);

      backend.sinConexion = false;

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      expect(await conectividad.reintentarConexion(), isTrue);

      expect(await editarSolicitudPrueba(), isFalse);

      expect(backend.totalPut, 1);
      expect(provider.edicionIncierta(15), isTrue);
    });

    test('22. Cancelacion registrada con respuesta perdida', () async {
      await provider.cargarSolicitudes();

      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      expect(await provider.cancelarSolicitud(15), isFalse);

      expect(backend.totalPatch, 1);
      expect(backend.solicitudes.first['cancelada'], isTrue);
      expect(provider.cancelacionIncierta(15), isTrue);

      backend.sinConexion = false;

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      expect(await conectividad.reintentarConexion(), isTrue);

      expect(await provider.cancelarSolicitud(15), isFalse);

      expect(backend.totalPatch, 1);
      expect(provider.cancelacionIncierta(15), isTrue);
    });

    test('23. Error 500 bloquea el reenvio directo', () async {
      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);
      expect(provider.creacionIncierta, isTrue);

      backend.codigoErrorEscritura = null;

      // El servidor vuelve a funcionar, pero todavia
      // no se ha comprobado la operacion anterior.
      expect(await crearSolicitudPrueba(), isFalse);

      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(1));
    });

    test('24. Error 503 bloquea el reenvio directo', () async {
      backend.codigoErrorEscritura = 503;

      expect(await editarSolicitudPrueba(), isFalse);
      expect(provider.edicionIncierta(15), isTrue);

      backend.codigoErrorEscritura = null;

      expect(await editarSolicitudPrueba(), isFalse);

      expect(backend.totalPut, 1);

      expect(backend.solicitudes.first['descripcion'], 'Papel');
    });
    test('25. No resolver una creacion sin consultar al servidor', () async {
      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);
      expect(provider.creacionIncierta, isTrue);

      backend.codigoErrorEscritura = null;

      final resuelta = provider.resolverCreacionIncierta(
        confirmadoPorUsuario: true,
      );

      expect(resuelta, isFalse);
      expect(provider.creacionIncierta, isTrue);
      expect(backend.totalPost, 1);
    });

    test('26. Consultar una creacion registrada sin repetir POST', () async {
      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      expect(await crearSolicitudPrueba(), isFalse);

      backend.sinConexion = false;

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      expect(await conectividad.reintentarConexion(), isTrue);

      final consultasAnteriores = backend.totalGet;

      final registros = await provider.consultarCreacionIncierta();

      expect(registros, hasLength(2));

      expect(registros.last.descripcion, 'Solicitud de prueba ISSUE 41');

      expect(backend.totalGet, greaterThan(consultasAnteriores));

      expect(backend.totalPost, 1);
      expect(provider.creacionIncierta, isTrue);
    });

    test('27. Rechazar autorizacion conserva el bloqueo', () async {
      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);

      backend.codigoErrorEscritura = null;

      await provider.consultarCreacionIncierta();

      final resuelta = provider.resolverCreacionIncierta(
        confirmadoPorUsuario: false,
      );

      expect(resuelta, isFalse);
      expect(provider.creacionIncierta, isTrue);

      expect(await crearSolicitudPrueba(), isFalse);

      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(1));
    });

    test('28. Autorizar reintento no ejecuta otro POST', () async {
      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);

      backend.codigoErrorEscritura = null;

      await provider.consultarCreacionIncierta();

      final resuelta = provider.resolverCreacionIncierta(
        confirmadoPorUsuario: true,
      );

      expect(resuelta, isTrue);
      expect(provider.creacionIncierta, isFalse);
      expect(provider.errorEscritura, isNull);

      // Autorizar no significa volver a enviar.
      expect(backend.totalPost, 1);
      expect(backend.solicitudes, hasLength(1));
    });

    test('29. Permitir un nuevo envio despues de autorizarlo', () async {
      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);

      backend.codigoErrorEscritura = null;

      await provider.consultarCreacionIncierta();

      expect(
        provider.resolverCreacionIncierta(confirmadoPorUsuario: true),
        isTrue,
      );

      // El usuario realiza explicitamente otro envio.
      expect(await crearSolicitudPrueba(), isTrue);

      expect(backend.totalPost, 2);
      expect(backend.solicitudes, hasLength(2));
      expect(provider.creacionIncierta, isFalse);
    });

    test('30. La comprobacion no utiliza datos almacenados', () async {
      await provider.cargarSolicitudes();

      expect(await cache.read('/solicitudes'), isNotNull);

      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);

      backend.codigoErrorEscritura = null;
      backend.sinConexion = true;

      await expectLater(
        provider.consultarCreacionIncierta(),
        throwsA(isA<ApiException>()),
      );

      expect(provider.creacionIncierta, isTrue);

      expect(
        provider.resolverCreacionIncierta(confirmadoPorUsuario: true),
        isFalse,
      );

      expect(backend.totalPost, 1);
      expect(provider.escribiendo, isFalse);
    });
    test('31. Reconocer una edicion registrada sin repetir PUT', () async {
      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      expect(await editarSolicitudPrueba(), isFalse);

      backend.sinConexion = false;

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      expect(await conectividad.reintentarConexion(), isTrue);

      final registro = await provider.consultarSolicitudConfirmada(15);

      expect(registro.descripcion, 'Descripcion modificada');

      expect(provider.edicionIncierta(15), isTrue);

      expect(
        provider.resolverEdicionIncierta(15, confirmadoPorUsuario: true),
        isTrue,
      );

      expect(provider.edicionIncierta(15), isFalse);
      expect(backend.totalPut, 1);
    });

    test('32. Confirmar cancelacion registrada sin repetir PATCH', () async {
      await provider.cargarSolicitudes();

      backend.sinConexion = true;
      backend.aplicarAntesDeFallar = true;

      expect(await provider.cancelarSolicitud(15), isFalse);

      expect(provider.cancelacionIncierta(15), isTrue);
      expect(backend.solicitudes.first['cancelada'], isTrue);

      backend.sinConexion = false;

      conectividad.configurarRecuperacion(provider.recuperarConexion);

      expect(await conectividad.reintentarConexion(), isTrue);

      expect(await provider.confirmarCancelacion(15), isTrue);

      expect(provider.cancelacionIncierta(15), isFalse);
      expect(backend.totalPatch, 1);
      expect(provider.errorEscritura, isNull);
    });

    test('33. Cancelacion no registrada conserva el bloqueo', () async {
      await provider.cargarSolicitudes();

      backend.codigoErrorEscritura = 500;

      expect(await provider.cancelarSolicitud(15), isFalse);

      backend.codigoErrorEscritura = null;

      expect(await provider.confirmarCancelacion(15), isFalse);

      expect(provider.cancelacionIncierta(15), isTrue);
      expect(backend.solicitudes.first['cancelada'], isFalse);
      expect(backend.totalPatch, 1);

      expect(await provider.cancelarSolicitud(15), isFalse);

      expect(backend.totalPatch, 1);
    });

    test('34. Autorizar y realizar otra cancelacion', () async {
      await provider.cargarSolicitudes();

      backend.codigoErrorEscritura = 500;

      expect(await provider.cancelarSolicitud(15), isFalse);

      backend.codigoErrorEscritura = null;

      final registro = await provider.consultarCancelacionIncierta(15);

      expect(registro.cancelada, isFalse);

      expect(
        provider.resolverCancelacionIncierta(15, confirmadoPorUsuario: true),
        isTrue,
      );

      expect(provider.cancelacionIncierta(15), isFalse);

      // Todavia no se ha enviado otra cancelacion.
      expect(backend.totalPatch, 1);

      expect(await provider.cancelarSolicitud(15), isTrue);

      expect(backend.totalPatch, 2);
      expect(backend.solicitudes.first['cancelada'], isTrue);
    });
    test('35. Limpiar operaciones inciertas al cerrar sesion', () async {
      backend.codigoErrorEscritura = 500;

      expect(await crearSolicitudPrueba(), isFalse);
      expect(await editarSolicitudPrueba(), isFalse);

      expect(await provider.cancelarSolicitud(15), isFalse);

      expect(provider.creacionIncierta, isTrue);
      expect(provider.edicionIncierta(15), isTrue);
      expect(provider.cancelacionIncierta(15), isTrue);

      await api.endSession();
      await api.eliminarToken();

      conectividad.limpiarEstado();
      provider.limpiarDatosSesion();

      expect(provider.creacionIncierta, isFalse);
      expect(provider.edicionIncierta(15), isFalse);
      expect(provider.cancelacionIncierta(15), isFalse);

      expect(provider.errorEscritura, isNull);
      expect(provider.escribiendo, isFalse);
      expect(cache.session, isNull);
      expect(await api.obtenerToken(), isNull);
    });

    test('36. Descartar escritura pendiente al cerrar sesion', () async {
      backend.escrituraIniciada = Completer<void>();
      backend.liberarEscritura = Completer<void>();

      final pendiente = crearSolicitudPrueba();

      await backend.escrituraIniciada!.future;

      try {
        await api.endSession();
        await api.eliminarToken();

        conectividad.limpiarEstado();
        provider.limpiarDatosSesion();
      } finally {
        backend.liberarEscritura!.complete();
      }

      expect(await pendiente, isFalse);

      expect(provider.solicitudes, isEmpty);
      expect(provider.errorEscritura, isNull);
      expect(provider.creacionIncierta, isFalse);
      expect(provider.escribiendo, isFalse);
      expect(cache.session, isNull);

      // La respuesta tardia no debe reactivar la sesion.
      expect(await api.obtenerToken(), isNull);
    });
  });
}
