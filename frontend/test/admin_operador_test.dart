import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/app_routes.dart';
import 'package:frontend/models/enums.dart';
import 'package:frontend/models/usuario.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/screens/admin_operador/operador.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/operador.dart';
import 'package:provider/provider.dart';
import 'package:frontend/services/conectividad_service.dart';

const operador = Usuario(
  id: 3,
  nombre: 'Operador',
  correo: '',
  rol: RolUsuario.operador,
);

const usuario = Usuario(
  id: 4,
  nombre: 'Usuario',
  correo: '',
  rol: RolUsuario.usuario,
);

Map<String, dynamic> fila({
  int id = 8,
  String estado = 'solicitada',
  String descripcion = 'Papel de prueba',
  bool cancelada = false,
  num? cantidad,
}) => {
  'id': id,
  'usuario_id': 4,
  'categoria_id': 1,
  'descripcion': descripcion,
  'direccion': 'Calle de prueba',
  'latitud': 21.0,
  'longitud': -102.0,
  'estado': estado,
  'cancelada': cancelada,
  'cantidad_recolectada': cantidad,
};

Map<String, dynamic> respuestaPatch(Map<String, dynamic> fila) => {
  'mensaje': 'Cambio confirmado por el servidor',
  'solicitud': {
    for (final campo in ['id', 'estado', 'cancelada', 'cantidad_recolectada'])
      campo: fila[campo],
  },
};

class SesionDePrueba extends AuthProvider {
  SesionDePrueba(this.usuario, {this.isInitializing = false});

  @override
  Usuario? usuario;

  @override
  bool isInitializing;

  void terminarCarga(Usuario? cuenta) {
    usuario = cuenta;
    isInitializing = false;
    notifyListeners();
  }
}

class ApiDePrueba implements ApiService {
  ApiDePrueba({Map<String, dynamic>? inicial}) : solicitud = inicial ?? fila();

  Map<String, dynamic> solicitud;

  Future<List<Map<String, dynamic>>> Function(Map<String, dynamic>)? listar;

  Future<Map<String, dynamic>> Function()? obtener;

  Future<Map<String, dynamic>> Function(Map<String, dynamic>)? cambiar;

  final consultas = <Map<String, dynamic>>[];
  final cambios = <Map<String, dynamic>>[];

  int detalles = 0;
  int historiales = 0;

  // ISSUE #40: Simular consultas almacenadas.
  final cacheSimulada = <String, Object>{};

  final consultasConMetadatos = <({String endpoint, bool permitirCache})>[];

  bool sinConexion = false;

  final fechaCache = DateTime.utc(2026, 11, 29, 12, 30);

  @override
  Future<dynamic> get(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
  }) async {
    switch (endpoint) {
      case '/categorias':
        return [
          {'id': 1, 'nombre': 'Papel'},
          {'id': 2, 'nombre': 'Vidrio'},
        ];

      case '/solicitudes':
        final parametros = queryParameters ?? <String, dynamic>{};

        consultas.add(parametros);

        return listar == null ? [solicitud] : await listar!(parametros);

      case '/solicitudes/8':
        detalles++;

        return obtener == null ? solicitud : await obtener!();

      case '/solicitudes/8/historial':
        historiales++;
        return [];

      default:
        throw StateError('GET inesperado $endpoint');
    }
  }

  // ISSUE #40: Implementar el nuevo método de ApiService.
  @override
  Future<ResultadoConsulta<dynamic>> getConMetadatos(
    String endpoint, {
    Map<String, dynamic>? queryParameters,
    bool permitirCache = true,
  }) async {
    consultasConMetadatos.add((
      endpoint: endpoint,
      permitirCache: permitirCache,
    ));

    if (sinConexion) {
      if (!permitirCache) {
        throw ApiException(
          'Sin conexión con el servidor.',
          esErrorDeConexion: true,
        );
      }

      final datos = cacheSimulada[endpoint];

      if (datos == null) {
        throw ApiException(
          'No hay conexión y no existe información '
          'almacenada para esta consulta.',
          esErrorDeConexion: true,
          sinDatosEnCache: true,
        );
      }

      return ResultadoConsulta<dynamic>(
        datos: datos,
        desdeCache: true,
        fechaActualizacion: fechaCache,
      );
    }

    final datos = await get(endpoint, queryParameters: queryParameters);

    return ResultadoConsulta<dynamic>(
      datos: datos,
      desdeCache: false,
      fechaActualizacion: DateTime.now().toUtc(),
    );
  }

  @override
  Future<dynamic> patch(String endpoint, {dynamic data}) async {
    expect(endpoint, '/solicitudes/8/estado');

    final body = Map<String, dynamic>.from(data as Map);

    cambios.add(body);

    if (cambiar != null) {
      return await cambiar!(body);
    }

    solicitud = {
      ...solicitud,
      'estado': body['estado'],
      if (body.containsKey('cantidad_recolectada'))
        'cantidad_recolectada': body['cantidad_recolectada'],
    };

    return respuestaPatch(solicitud);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> abrirPanel(
  WidgetTester tester,
  ApiDePrueba api, {
  SesionDePrueba? sesion,
  ConectividadService? conectividad,
}) async {
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => sesion ?? SesionDePrueba(operador),
        ),
        if (conectividad != null)
          ChangeNotifierProvider<ConectividadService>.value(
            value: conectividad,
          ),
      ],
      child: MaterialApp(
        home: AdminOperadorScreen(servicio: OperadorService(apiService: api)),
      ),
    ),
  );

  await tester.pumpAndSettle();
}

Future<void> pulsar(WidgetTester tester, String texto) async {
  final elemento = find.text(texto);

  await tester.ensureVisible(elemento);
  await tester.tap(elemento);
  await tester.pumpAndSettle();
}

void main() {
  // ==================================================
  // PRUEBAS DE LA SEGUNDA RONDA
  // ==================================================

  test('el servicio procesa todos los campos documentados del PATCH', () async {
    final api = ApiDePrueba()
      ..cambiar = (_) async => respuestaPatch(
        fila(estado: 'finalizada', cancelada: true, cantidad: 12.5),
      );

    final resultado = await OperadorService(apiService: api)
        .cambiarEstadoSolicitud(
          solicitudId: 8,
          nuevoEstado: EstadoSolicitud.finalizada,
          cantidadRecolectada: 12,
        );

    expect(api.cambios.single, {
      'estado': 'finalizada',
      'cantidad_recolectada': 12,
    });

    expect(resultado.id, 8);
    expect(resultado.estado, EstadoSolicitud.finalizada);
    expect(resultado.cancelada, isTrue);
    expect(resultado.cantidadRecolectada, 12.5);

    expect(resultado.mensaje, 'Cambio confirmado por el servidor');
  });

  testWidgets('el operador cambia de estado y actualiza el historial abierto', (
    tester,
  ) async {
    final api = ApiDePrueba();

    await abrirPanel(tester, api);

    await pulsar(tester, 'Papel de prueba');

    expect(find.text('Sin registros en el historial.'), findsOneWidget);

    await pulsar(tester, 'Aceptar');

    expect(api.cambios.single, {'estado': 'aceptada'});

    expect(api.consultas, hasLength(2));
    expect(api.historiales, 2);

    expect(find.text('Iniciar recolección'), findsOneWidget);

    expect(
      find.textContaining('Cambio confirmado por el servidor'),
      findsOneWidget,
    );
  });

  testWidgets('un 409 reconcilia el estado y descarta un listado regresivo', (
    tester,
  ) async {
    final api = ApiDePrueba();

    api.cambiar = (_) async =>
        throw ApiException('Transición rechazada', statusCode: 409);

    api.obtener = () async => fila(estado: 'aceptada');

    await abrirPanel(tester, api);

    await pulsar(tester, 'Aceptar');

    expect(api.detalles, 1);

    expect(
      find.textContaining('Error 409: Transición rechazada'),
      findsOneWidget,
    );

    expect(find.text('Aceptar'), findsNothing);

    expect(find.text('Iniciar recolección'), findsOneWidget);
  });

  testWidgets('un 409 con GET fallido bloquea la acción y permite reintentar', (
    tester,
  ) async {
    final api = ApiDePrueba();

    api.cambiar = (_) async =>
        throw ApiException('Transición rechazada', statusCode: 409);

    api.obtener = () async => throw ApiException('Sin conexión');

    await abrirPanel(tester, api);

    await pulsar(tester, 'Aceptar');

    expect(find.text('Aceptar'), findsNothing);

    expect(find.text('Consultar estado'), findsOneWidget);

    expect(api.detalles, 1);

    api.obtener = () async => fila(estado: 'aceptada', cancelada: true);

    await pulsar(tester, 'Consultar estado');

    expect(api.detalles, 2);
    expect(api.cambios, hasLength(1));

    expect(find.text('Consultar estado'), findsNothing);

    expect(find.text('Aceptar'), findsNothing);

    expect(find.text('Iniciar recolección'), findsNothing);
  });

  testWidgets('un GET fallido conserva cantidad y estado confirmados', (
    tester,
  ) async {
    final api = ApiDePrueba(inicial: fila(estado: 'en_recoleccion'))
      ..cambiar = (_) async =>
          respuestaPatch(fila(estado: 'finalizada', cantidad: 7.5));

    await abrirPanel(tester, api);

    api.listar = (_) async => throw ApiException('Servicio no disponible');

    await pulsar(tester, 'Finalizar');

    await tester.enterText(find.byType(TextFormField), '7');

    await pulsar(tester, 'Confirmar');

    expect(
      find.textContaining('Cambio confirmado por el servidor'),
      findsOneWidget,
    );

    expect(
      find.textContaining('No se pudo actualizar el listado'),
      findsOneWidget,
    );

    expect(find.text('Recolectado: 7.5 kg'), findsOneWidget);

    expect(find.text('Finalizar'), findsNothing);
  });

  testWidgets('un GET exitoso pero anterior conserva el resultado del PATCH', (
    tester,
  ) async {
    final api = ApiDePrueba()
      ..cambiar = (_) async => respuestaPatch(fila(estado: 'aceptada'));

    await abrirPanel(tester, api);

    await pulsar(tester, 'Aceptar');

    expect(find.text('Iniciar recolección'), findsOneWidget);

    expect(find.text('Aceptar'), findsNothing);
  });

  testWidgets('respuestas fuera de orden respetan la búsqueda vigente', (
    tester,
  ) async {
    final anterior = Completer<List<Map<String, dynamic>>>();

    final actual = Completer<List<Map<String, dynamic>>>();

    final api = ApiDePrueba();

    await abrirPanel(tester, api);

    api.listar = (parametros) =>
        parametros['q'] == 'anterior' ? anterior.future : actual.future;

    final busqueda = find.widgetWithText(
      TextField,
      'Buscar por descripción o dirección',
    );

    await tester.enterText(busqueda, 'anterior');
    await tester.pump();

    await tester.enterText(busqueda, 'actual');
    await tester.pump();

    actual.complete([fila(descripcion: 'Resultado actual')]);

    await tester.pumpAndSettle();

    anterior.completeError(ApiException('Error anterior'));

    await tester.pumpAndSettle();

    expect(find.text('Resultado actual'), findsOneWidget);

    expect(find.textContaining('Error anterior'), findsNothing);
  });

  testWidgets('el filtro de estado aplica solo la respuesta correspondiente', (
    tester,
  ) async {
    final api = ApiDePrueba();

    await abrirPanel(tester, api);

    api.listar = (_) async => [
      fila(estado: 'aceptada', descripcion: 'Fila aceptada'),
    ];

    await pulsar(tester, 'Todos');
    await pulsar(tester, 'Aceptada');

    expect(api.consultas.last['estado'], 'aceptada');

    expect(find.text('Fila aceptada'), findsOneWidget);

    expect(find.text('Papel de prueba'), findsNothing);
  });

  testWidgets('un nuevo filtro fallido no muestra datos del anterior', (
    tester,
  ) async {
    final api = ApiDePrueba();

    await abrirPanel(tester, api);

    api.listar = (_) async => throw ApiException('Consulta fallida');

    final filtroCategoria = find.byType(
      DropdownButtonFormField<int?>,
    ).last;

    await tester.ensureVisible(filtroCategoria);
    await tester.tap(filtroCategoria);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Vidrio').last);
    await tester.pumpAndSettle();

    expect(api.consultas.last['categoria_id'], 2);

    expect(find.text('Papel de prueba'), findsNothing);

    expect(find.textContaining('Consulta fallida'), findsOneWidget);

    expect(find.text('No hay solicitudes para mostrar.'), findsNothing);

    api.listar = (_) async => [];

    await pulsar(tester, 'Reintentar listado');

    expect(api.consultas.last['categoria_id'], 2);

    expect(find.text('No hay solicitudes para mostrar.'), findsOneWidget);
  });

  testWidgets('una acción en espera no puede enviar un segundo PATCH', (
    tester,
  ) async {
    final respuesta = Completer<Map<String, dynamic>>();

    final api = ApiDePrueba()..cambiar = (_) => respuesta.future;

    await abrirPanel(tester, api);

    final aceptar = find.text('Aceptar');

    await tester.tap(aceptar);
    await tester.tap(aceptar);
    await tester.pump();

    expect(api.cambios, hasLength(1));

    respuesta.complete(respuestaPatch(fila(estado: 'aceptada')));

    await tester.pumpAndSettle();
  });

  testWidgets('carga la sesión y solo entonces consulta como operador', (
    tester,
  ) async {
    final api = ApiDePrueba();

    final sesion = SesionDePrueba(null, isInitializing: true);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>.value(
        value: sesion,
        child: MaterialApp(
          home: AdminOperadorScreen(servicio: OperadorService(apiService: api)),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    expect(api.consultas, isEmpty);

    sesion.terminarCarga(operador);

    await tester.pumpAndSettle();

    expect(find.text('Papel de prueba'), findsOneWidget);

    expect(api.consultas, hasLength(1));

    sesion.terminarCarga(null);

    await tester.pumpAndSettle();

    expect(find.text('Papel de prueba'), findsNothing);

    sesion.dispose();
  });

  for (final cuenta in [usuario, null]) {
    testWidgets('restringe el panel para '
        '${cuenta?.rol.name ?? 'sesión inexistente'}', (tester) async {
      final api = ApiDePrueba();

      await abrirPanel(tester, api, sesion: SesionDePrueba(cuenta));

      expect(api.consultas, isEmpty);

      expect(find.text('Aceptar'), findsNothing);
    });
  }

  testWidgets('la ruta ignora un operador recibido en argumentos', (
    tester,
  ) async {
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => SesionDePrueba(null),
        child: MaterialApp(
          routes: AppRoutes.routes,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.adminOperador,
                  arguments: operador,
                ),
                child: const Text('Abrir panel'),
              ),
            ),
          ),
        ),
      ),
    );

    await pulsar(tester, 'Abrir panel');

    expect(find.text('Inicia sesión para acceder al panel.'), findsOneWidget);

    expect(find.text('Aceptar'), findsNothing);
  });

  testWidgets(
    'finalizar rechaza cantidad inválida y envía kilogramos válidos',
    (tester) async {
      final api = ApiDePrueba(inicial: fila(estado: 'en_recoleccion'));

      await abrirPanel(tester, api);

      await pulsar(tester, 'Finalizar');

      for (final valor in ['', '0', '-1', '1.234']) {
        await tester.enterText(find.byType(TextFormField), valor);

        await pulsar(tester, 'Confirmar');

        expect(api.cambios, isEmpty);
      }

      await tester.enterText(find.byType(TextFormField), '0,25');

      await pulsar(tester, 'Confirmar');

      expect(api.cambios.single, {
        'estado': 'finalizada',
        'cantidad_recolectada': 0.25,
      });

      expect(find.text('Recolectado: 0.25 kg'), findsOneWidget);
    },
  );

  // ==================================================
  // ISSUE #40: PRUEBAS DEL MODO SIN CONEXIÓN
  // ==================================================

  test(
    'el servicio conserva los metadatos de solicitudes almacenadas',
    () async {
      final api = ApiDePrueba()..sinConexion = true;

      api.cacheSimulada['/solicitudes'] = [
        fila(descripcion: 'Solicitud almacenada'),
      ];

      final servicio = OperadorService(apiService: api);

      final resultado = await servicio.listarSolicitudesOperadorConMetadatos();

      expect(resultado.desdeCache, isTrue);

      expect(resultado.fechaActualizacion, api.fechaCache);

      expect(resultado.datos, hasLength(1));

      expect(resultado.datos.single.descripcion, 'Solicitud almacenada');
    },
  );

  test(
    'el servicio conserva los metadatos de categorías almacenadas',
    () async {
      final api = ApiDePrueba()..sinConexion = true;

      api.cacheSimulada['/categorias'] = [
        {'id': 1, 'nombre': 'Papel'},
      ];

      final servicio = OperadorService(apiService: api);

      final resultado = await servicio.listarCategoriasConMetadatos();

      expect(resultado.desdeCache, isTrue);

      expect(resultado.fechaActualizacion, api.fechaCache);

      expect(resultado.datos.single.nombre, 'Papel');
    },
  );

  test(
    'un historial almacenado vacío sigue siendo una consulta válida',
    () async {
      final api = ApiDePrueba()..sinConexion = true;

      api.cacheSimulada['/solicitudes/8/historial'] = <Map<String, dynamic>>[];

      final servicio = OperadorService(apiService: api);

      final resultado = await servicio.obtenerHistorialSolicitudConMetadatos(8);

      expect(resultado.desdeCache, isTrue);
      expect(resultado.datos, isEmpty);

      expect(resultado.fechaActualizacion, api.fechaCache);
    },
  );

  test('el detalle informativo puede utilizar datos almacenados', () async {
    final api = ApiDePrueba()..sinConexion = true;

    api.cacheSimulada['/solicitudes/8'] = fila(estado: 'aceptada');

    final servicio = OperadorService(apiService: api);

    final resultado = await servicio.obtenerSolicitudConMetadatos(8);

    expect(resultado.desdeCache, isTrue);

    expect(resultado.datos.estado, EstadoSolicitud.aceptada);
  });

  test('la confirmación de estado no utiliza caché', () async {
    final api = ApiDePrueba()..sinConexion = true;

    api.cacheSimulada['/solicitudes/8'] = fila(estado: 'aceptada');

    final servicio = OperadorService(apiService: api);

    await expectLater(
      servicio.obtenerSolicitud(8),
      throwsA(
        isA<ApiException>().having(
          (error) => error.esErrorDeConexion,
          'esErrorDeConexion',
          isTrue,
        ),
      ),
    );

    expect(api.consultasConMetadatos.last.endpoint, '/solicitudes/8');

    expect(api.consultasConMetadatos.last.permitirCache, isFalse);
  });

  test('una consulta sin conexión y sin caché informa el error', () async {
    final api = ApiDePrueba()..sinConexion = true;

    final servicio = OperadorService(apiService: api);

    await expectLater(
      servicio.listarSolicitudesOperadorConMetadatos(),
      throwsA(
        isA<ApiException>()
            .having(
              (error) => error.esErrorDeConexion,
              'esErrorDeConexion',
              isTrue,
            )
            .having(
              (error) => error.sinDatosEnCache,
              'sinDatosEnCache',
              isTrue,
            ),
      ),
    );
  });

  testWidgets('el operador visualiza solicitudes almacenadas y su fecha', (
    tester,
  ) async {
    final api = ApiDePrueba()..sinConexion = true;

    api.cacheSimulada['/solicitudes'] = [
      fila(descripcion: 'Solicitud almacenada'),
    ];

    api.cacheSimulada['/categorias'] = [
      {'id': 1, 'nombre': 'Papel'},
    ];

    await abrirPanel(tester, api);

    expect(find.text('Solicitud almacenada'), findsOneWidget);

    expect(find.text('Modo sin conexión: Solicitudes'), findsOneWidget);

    expect(find.text('Modo sin conexión: Categorías'), findsOneWidget);

    expect(find.textContaining('Última actualización:'), findsWidgets);

    final boton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Aceptar'),
    );

    expect(boton.onPressed, isNull);
    expect(api.cambios, isEmpty);
  });

  testWidgets('reintentar recupera datos del servidor y elimina los avisos', (
    tester,
  ) async {
    final api = ApiDePrueba()..sinConexion = true;

    api.cacheSimulada['/solicitudes'] = [
      fila(descripcion: 'Solicitud almacenada'),
    ];

    api.cacheSimulada['/categorias'] = [
      {'id': 1, 'nombre': 'Papel'},
    ];

    await abrirPanel(tester, api);

    expect(find.text('Solicitud almacenada'), findsOneWidget);

    api.sinConexion = false;

    api.solicitud = fila(descripcion: 'Solicitud actualizada');

    await tester.tap(find.byTooltip('Actualizar'));

    await tester.pumpAndSettle();

    expect(find.text('Solicitud actualizada'), findsOneWidget);

    expect(find.text('Solicitud almacenada'), findsNothing);

    expect(find.textContaining('Modo sin conexión:'), findsNothing);

    final boton = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Aceptar'),
    );

    expect(boton.onPressed, isNotNull);
  });

  testWidgets('sin conexión y sin datos se muestra un aviso específico', (
    tester,
  ) async {
    final api = ApiDePrueba()..sinConexion = true;

    await abrirPanel(tester, api);

    expect(find.text('Modo sin conexión: Solicitudes'), findsOneWidget);

    expect(
      find.textContaining('No existe información almacenada'),
      findsWidgets,
    );

    expect(find.text('Papel de prueba'), findsNothing);

    expect(find.text('Aceptar'), findsNothing);
  });

  testWidgets('el historial almacenado muestra su propio aviso', (
    tester,
  ) async {
    final api = ApiDePrueba()..sinConexion = true;

    api.cacheSimulada['/solicitudes'] = [fila()];

    api.cacheSimulada['/categorias'] = [
      {'id': 1, 'nombre': 'Papel'},
    ];

    api.cacheSimulada['/solicitudes/8/historial'] = <Map<String, dynamic>>[];

    await abrirPanel(tester, api);

    await pulsar(tester, 'Papel de prueba');

    expect(find.text('Modo sin conexión: Historial'), findsOneWidget);

    expect(find.text('Sin registros en el historial.'), findsOneWidget);
  });

  testWidgets('un conflicto 409 no puede confirmarse utilizando caché', (
    tester,
  ) async {
    final api = ApiDePrueba();

    api.cacheSimulada['/solicitudes/8'] = fila(estado: 'aceptada');

    api.cambiar = (_) async {
      api.sinConexion = true;

      throw ApiException('Transición rechazada', statusCode: 409);
    };

    await abrirPanel(tester, api);

    await pulsar(tester, 'Aceptar');

    expect(find.text('Consultar estado'), findsOneWidget);

    expect(find.text('Iniciar recolección'), findsNothing);

    final confirmacion = api.consultasConMetadatos.last;

    expect(confirmacion.endpoint, '/solicitudes/8');

    expect(confirmacion.permitirCache, isFalse);

    expect(api.cambios, hasLength(1));

    // Recuperar conexión y confirmar con el servidor.
    api.sinConexion = false;

    api.obtener = () async => fila(estado: 'aceptada');

    await pulsar(tester, 'Consultar estado');

    expect(find.text('Consultar estado'), findsNothing);

    expect(find.text('Iniciar recolección'), findsOneWidget);

    expect(api.cambios, hasLength(1));
  });

  for (final codigo in [401, 403, 500, 503]) {
    testWidgets('el error HTTP $codigo no se presenta como modo sin conexión', (
      tester,
    ) async {
      final api = ApiDePrueba();

      api.cacheSimulada['/solicitudes'] = [
        fila(descripcion: 'Información almacenada'),
      ];

      api.listar = (_) async =>
          throw ApiException('Error HTTP $codigo', statusCode: codigo);

      await abrirPanel(tester, api);

      expect(find.textContaining('Error HTTP $codigo'), findsOneWidget);

      expect(find.textContaining('Modo sin conexión:'), findsNothing);

      expect(find.text('Información almacenada'), findsNothing);

      expect(find.text('Aceptar'), findsNothing);
    });
    // ==================================================
    // ISSUE #41: RESTRICCIONES DE ESCRITURA DEL OPERADOR
    // ==================================================

    group('ISSUE #41 - Operaciones del operador', () {
      testWidgets('47. Cambiar estado sin conexion no envia PATCH', (
        tester,
      ) async {
        final api = ApiDePrueba();
        final conectividad = ConectividadService();

        addTearDown(conectividad.dispose);

        await abrirPanel(tester, api, conectividad: conectividad);

        conectividad.marcarSinConexion();

        await tester.pumpAndSettle();

        await pulsar(tester, 'Aceptar');

        expect(api.cambios, isEmpty);

        expect(api.solicitud['estado'], 'solicitada');

        expect(find.text('Iniciar recolección'), findsNothing);

        expect(
          find.textContaining('Cambio confirmado por el servidor'),
          findsNothing,
        );
      });

      testWidgets('48. Finalizar conserva la cantidad si se pierde conexion', (
        tester,
      ) async {
        final api = ApiDePrueba(inicial: fila(estado: 'en_recoleccion'));

        final conectividad = ConectividadService();

        addTearDown(conectividad.dispose);

        await abrirPanel(tester, api, conectividad: conectividad);

        await pulsar(tester, 'Finalizar');

        await tester.enterText(find.byType(TextFormField), '7.5');

        // La conexion se pierde mientras el dialogo
        // de cantidad permanece abierto.
        conectividad.marcarSinConexion();

        await tester.pumpAndSettle();

        await pulsar(tester, 'Confirmar');

        expect(api.cambios, isEmpty);

        expect(api.solicitud['estado'], 'en_recoleccion');

        conectividad.configurarRecuperacion(() async => true);

        expect(await conectividad.reintentarConexion(), isTrue);

        await tester.pumpAndSettle();

        await pulsar(tester, 'Finalizar');

        final campoCantidad = tester.widget<TextFormField>(
          find.byType(TextFormField),
        );

        expect(campoCantidad.controller!.text, '7.5');

        await pulsar(tester, 'Confirmar');

        expect(api.cambios.single, {
          'estado': 'finalizada',
          'cantidad_recolectada': 7.5,
        });

        expect(find.text('Recolectado: 7.5 kg'), findsOneWidget);
      });

      testWidgets('49. Recuperar conexion permite cambiar estado', (
        tester,
      ) async {
        final api = ApiDePrueba();
        final conectividad = ConectividadService();

        addTearDown(conectividad.dispose);

        await abrirPanel(tester, api, conectividad: conectividad);

        conectividad.marcarSinConexion();

        await tester.pumpAndSettle();

        await pulsar(tester, 'Aceptar');

        expect(api.cambios, isEmpty);

        conectividad.configurarRecuperacion(() async => true);

        expect(await conectividad.reintentarConexion(), isTrue);

        await tester.pumpAndSettle();

        // No debe existir un reenvio automatico.
        expect(api.cambios, isEmpty);

        await pulsar(tester, 'Aceptar');

        expect(api.cambios.single, {'estado': 'aceptada'});

        expect(find.text('Iniciar recolección'), findsOneWidget);
      });

      testWidgets('50. Error 500 no confirma un cambio de estado', (
        tester,
      ) async {
        final api = ApiDePrueba()
          ..cambiar = (_) async => throw ApiException(
            'Error interno del servidor',
            statusCode: 500,
            resultadoIncierto: true,
          );

        await abrirPanel(tester, api);

        await pulsar(tester, 'Aceptar');

        expect(api.cambios, hasLength(1));

        expect(api.solicitud['estado'], 'solicitada');

        expect(find.text('Iniciar recolección'), findsNothing);

        expect(find.text('Consultar estado'), findsOneWidget);

        expect(find.textContaining('Error interno del servidor'), findsWidgets);

        expect(
          find.textContaining('Cambio confirmado por el servidor'),
          findsNothing,
        );

        expect(find.textContaining('Modo sin conexión:'), findsNothing);
      });

      testWidgets('51. Error 503 no se confunde con falta de conexion', (
        tester,
      ) async {
        final api = ApiDePrueba()
          ..cambiar = (_) async => throw ApiException(
            'Servidor no disponible',
            statusCode: 503,
            resultadoIncierto: true,
          );

        final conectividad = ConectividadService();

        addTearDown(conectividad.dispose);

        await abrirPanel(tester, api, conectividad: conectividad);

        await pulsar(tester, 'Aceptar');

        expect(api.cambios, hasLength(1));

        expect(conectividad.requiereRecuperacion, isFalse);

        expect(find.textContaining('Servidor no disponible'), findsWidgets);

        expect(find.textContaining('Modo sin conexión:'), findsNothing);

        expect(find.text('Consultar estado'), findsOneWidget);

        expect(find.text('Iniciar recolección'), findsNothing);
      });

      testWidgets('52. Cambio registrado sin respuesta requiere confirmacion', (
        tester,
      ) async {
        final api = ApiDePrueba();

        api.cambiar = (body) async {
          // El servidor aplica el cambio.
          api.solicitud = {...api.solicitud, 'estado': body['estado']};

          // El dispositivo no recibe la respuesta.
          api.sinConexion = true;

          throw ApiException(
            'Sin conexión con el servidor',
            esErrorDeConexion: true,
            resultadoIncierto: true,
          );
        };

        await abrirPanel(tester, api);

        await pulsar(tester, 'Aceptar');

        expect(api.cambios, hasLength(1));

        expect(api.solicitud['estado'], 'aceptada');

        expect(find.text('Consultar estado'), findsOneWidget);

        expect(find.text('Iniciar recolección'), findsNothing);

        expect(
          find.textContaining('Cambio confirmado por el servidor'),
          findsNothing,
        );

        // Intentar confirmar mientras no existe conexion.
        await pulsar(tester, 'Consultar estado');

        expect(api.cambios, hasLength(1));

        expect(api.consultasConMetadatos.last.endpoint, '/solicitudes/8');

        expect(api.consultasConMetadatos.last.permitirCache, isFalse);

        // Recuperar conexion.
        api.sinConexion = false;
        api.cambiar = null;

        await pulsar(tester, 'Consultar estado');

        expect(api.cambios, hasLength(1));

        expect(find.text('Consultar estado'), findsNothing);

        expect(find.text('Iniciar recolección'), findsOneWidget);
      });

      testWidgets('53. Finalizar dos veces solo envia un PATCH', (
        tester,
      ) async {
        final respuesta = Completer<Map<String, dynamic>>();

        final api = ApiDePrueba(inicial: fila(estado: 'en_recoleccion'))
          ..cambiar = (_) => respuesta.future;

        await abrirPanel(tester, api);

        await pulsar(tester, 'Finalizar');

        await tester.enterText(find.byType(TextFormField), '8.5');

        final confirmar = find.text('Confirmar');

        await tester.tap(confirmar);

        await tester.tap(confirmar, warnIfMissed: false);

        await tester.pump();

        try {
          expect(api.cambios, hasLength(1));

          expect(api.cambios.single, {
            'estado': 'finalizada',
            'cantidad_recolectada': 8.5,
          });
        } finally {
          respuesta.complete(
            respuestaPatch(fila(estado: 'finalizada', cantidad: 8.5)),
          );

          await tester.pumpAndSettle();
        }

        expect(api.cambios, hasLength(1));

        expect(find.text('Recolectado: 8.5 kg'), findsOneWidget);
      });
      testWidgets(
        '54. Recuperacion automatica confirma estado sin repetir PATCH',
        (tester) async {
          final api = ApiDePrueba();
          final conectividad = ConectividadService();

          addTearDown(conectividad.dispose);

          api.cambiar = (body) async {
            // El servidor registra el cambio.
            api.solicitud = {...api.solicitud, 'estado': body['estado']};

            // Se pierde la respuesta.
            api.sinConexion = true;

            throw ApiException(
              'Sin conexión con el servidor',
              esErrorDeConexion: true,
              resultadoIncierto: true,
            );
          };

          await abrirPanel(tester, api, conectividad: conectividad);

          await pulsar(tester, 'Aceptar');

          expect(api.cambios, hasLength(1));

          expect(api.solicitud['estado'], 'aceptada');

          expect(conectividad.requiereRecuperacion, isTrue);

          expect(find.text('Consultar estado'), findsOneWidget);

          expect(find.text('Iniciar recolección'), findsNothing);

          final detallesAnteriores = api.detalles;

          // Restablecer la conexion.
          api.sinConexion = false;
          api.cambiar = null;

          conectividad.configurarRecuperacion(() async => true);

          expect(await conectividad.reintentarConexion(), isTrue);

          await tester.pumpAndSettle();

          // El panel consulta automaticamente el estado.
          expect(api.detalles, greaterThan(detallesAnteriores));

          expect(
            api.consultasConMetadatos.any(
              (consulta) =>
                  consulta.endpoint == '/solicitudes/8' &&
                  !consulta.permitirCache,
            ),
            isTrue,
          );

          // No se repite el PATCH.
          expect(api.cambios, hasLength(1));

          expect(find.text('Consultar estado'), findsNothing);

          expect(find.text('Iniciar recolección'), findsOneWidget);

          expect(conectividad.requiereRecuperacion, isFalse);
        },
      );
    });
  }
}
