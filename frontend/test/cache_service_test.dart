import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/enums.dart';
import 'package:frontend/models/usuario.dart';
import 'package:frontend/providers/auth_provider.dart';
import 'package:frontend/services/api_service.dart';
import 'package:frontend/services/cache_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _list = '/solicitudes';
const _categories = '/categorias';
const _detail = '/solicitudes/15';
const _listKey = 'cache:v1:user:1:usuario:solicitudes:{}';
const _user = Usuario(
  id: 1,
  nombre: 'Cuenta de prueba',
  correo: 'prueba@example.test',
  rol: RolUsuario.usuario,
);
const _otherUser = Usuario(
  id: 11,
  nombre: 'Otra cuenta',
  correo: 'otra@example.test',
  rol: RolUsuario.usuario,
);
const _operator = Usuario(
  id: 1,
  nombre: 'Operador de prueba',
  correo: 'operador@example.test',
  rol: RolUsuario.operador,
);
const _catalog = [
  {'id': 2, 'nombre': 'Papel'},
];

Map<String, dynamic> _solicitud({int id = 15, String descripcion = 'Papel'}) =>
    {
      'id': id,
      'usuario_id': 1,
      'categoria_id': 2,
      'descripcion': descripcion,
      'direccion': 'Dirección de prueba',
      'latitud': '21.9',
      'longitud': -102.3,
      'estado': 'solicitada',
      'cancelada': false,
      'cantidad_recolectada': null,
      'fecha_creacion': '2026-11-20T15:30:00Z',
    };

ApiService _api(
  CacheService cache,
  FutureOr<({int status, Object? data})> Function(RequestOptions) respond,
) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final result = await respond(options);
        final response = Response(
          data: result.data,
          statusCode: result.status,
          requestOptions: options,
        );
        if (result.status >= 400) {
          handler.reject(
            DioException.badResponse(
              statusCode: result.status,
              requestOptions: options,
              response: response,
            ),
          );
        } else {
          handler.resolve(response);
        }
      },
    ),
  );
  return ApiService.withClient(dio, cache: cache);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late CacheService cache;
  late DateTime now;

  setUp(() {
    SharedPreferences.setMockInitialValues({'modo_oscuro': true});
    now = DateTime.utc(2026, 11, 22, 12);
    cache = CacheService(now: () => now)..startSession(_user);
  });

  Future<void> save(String path, Object data, {Map<String, dynamic>? query}) =>
      cache.store(cache.beginRead(path, query)!, data);

  test('guarda el listado JSON con todos los campos de la respuesta', () async {
    final data = [_solicitud()];
    await save(_list, data);
    final preferences = await SharedPreferences.getInstance();
    expect(jsonDecode(preferences.getString(_listKey)!)['data'], data);
  });

  test('recupera el listado guardado', () async {
    final data = [_solicitud()];
    await save(_list, data);
    expect((await cache.read(_list))?.data, data);
  });

  test('actualiza un listado existente', () async {
    await save(_list, [_solicitud()]);
    final data = [_solicitud(id: 16)];
    await save(_list, data);
    expect((await cache.read(_list))?.data, data);
  });

  test('guarda y recupera el detalle completo', () async {
    final data = {..._solicitud(), 'campo_api': true};
    await save(_detail, data);
    expect((await cache.read(_detail))?.data, data);
  });

  test('separa detalles por ID y rechaza un ID incorrecto', () async {
    await save(_detail, _solicitud());
    await save('/solicitudes/16', _solicitud(id: 16));
    await save(_detail, _solicitud(id: 16));
    expect((await cache.read(_detail))?.data, _solicitud());
    expect((await cache.read('/solicitudes/16'))?.data, _solicitud(id: 16));
  });

  test('guarda y recupera categorías de la API', () async {
    await save(_categories, _catalog);
    expect((await cache.read(_categories))?.data, _catalog);
  });

  test('registra la hora en ISO 8601 UTC', () async {
    await save(_list, []);
    final preferences = await SharedPreferences.getInstance();
    expect(
      jsonDecode(preferences.getString(_listKey)!)['updatedAt'],
      '2026-11-22T12:00:00.000Z',
    );
    expect((await cache.read(_list))?.updatedAt, now);
  });

  test('actualiza la hora al guardar datos nuevos', () async {
    await save(_list, []);
    final first = (await cache.read(_list))!.updatedAt;
    now = now.add(const Duration(minutes: 1));
    await save(_list, [_solicitud()]);
    expect((await cache.read(_list))!.updatedAt.isAfter(first), isTrue);
  });

  test('devuelve null si la entrada está ausente', () async {
    expect(await cache.read(_list), isNull);
  });

  test('trata JSON corrupto y sobres incompletos como ausencias', () async {
    final preferences = await SharedPreferences.getInstance();
    for (final raw in [
      '{',
      '{"data":[]}',
      '{"updatedAt":"2026-11-22T12:00:00.000Z","data":[{"id":15}]}',
    ]) {
      await preferences.setString(_listKey, raw);
      expect(await cache.read(_list), isNull);
    }
  });

  test('distingue una lista vacía de una entrada ausente', () async {
    await save(_list, []);
    expect((await cache.read(_list))?.data, isEmpty);
  });

  test('separa usuarios y roles y rechaza solicitudes ajenas', () async {
    await save(_list, [_solicitud()]);
    cache.startSession(_otherUser);
    expect(await cache.read(_list), isNull);
    await save(_list, [_solicitud()]);
    expect(await cache.read(_list), isNull);
    cache.startSession(_operator);
    expect(await cache.read(_list), isNull);
    cache.startSession(_user);
    expect((await cache.read(_list))?.data, [_solicitud()]);
  });

  test(
    'separa consultas filtradas y normaliza el orden de los filtros',
    () async {
      await save(_list, [_solicitud()]);
      await save(
        _list,
        [],
        query: {'estado': 'solicitada', 'cancelada': false},
      );
      expect(
        (await cache.read(
          _list,
          query: {'cancelada': false, 'estado': 'solicitada'},
        ))?.data,
        isEmpty,
      );
      expect(await cache.read(_list, query: {'cancelada': true}), isNull);
      expect((await cache.read(_list))?.data, [_solicitud()]);
    },
  );

  test('logout de AuthProvider elimina las entradas del usuario', () async {
    final api = _api(cache, (_) => (status: 200, data: _user.toJson()));
    final auth = AuthProvider(apiService: api);
    addTearDown(auth.dispose);
    await api.guardarToken('token-de-prueba');
    await auth.inicializarSesion();
    await save(_list, []);
    await save(_categories, _catalog);
    await save(_detail, _solicitud());
    await auth.logout();
    expect(auth.isAuthenticated, isFalse);
    expect(await api.obtenerToken(), isNull);
    expect(await cache.read(_list), isNull);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().where((key) => key.startsWith('cache:')), isEmpty);
  });

  test(
    'limpia todos los roles de un ID y conserva preferencias generales',
    () async {
      cache.startSession(_otherUser);
      await save(_categories, _catalog);
      cache.startSession(_operator);
      await save(_categories, _catalog);
      cache.startSession(_user);
      await save(_categories, _catalog);
      await cache.endSession();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('modo_oscuro'), isTrue);
      expect(prefs.getKeys().where((key) => key.startsWith('cache:')), [
        'cache:v1:user:11:usuario:categorias',
      ]);
    },
  );

  test(
    'conserva los datos y su hora ante errores HTTP o datos inválidos',
    () async {
      await save(_list, [_solicitud()]);
      final previous = await cache.read(_list);
      final failed = _api(cache, (_) => (status: 500, data: null));
      await expectLater(failed.get(_list), throwsA(isA<ApiException>()));
      final invalid = _api(cache, (_) => (status: 200, data: [{}]));
      await invalid.get(_list);
      final current = await cache.read(_list);
      expect(current?.data, previous?.data);
      expect(current?.updatedAt, previous?.updatedAt);
    },
  );

  test('almacena automáticamente las tres consultas HTTP exitosas', () async {
    final api = _api(cache, (request) {
      final data = switch (request.path) {
        _categories => _catalog,
        _detail => _solicitud(),
        _ => [],
      };
      return (status: 200, data: data);
    });
    await api.get(_list, queryParameters: {'cancelada': false});
    await api.get(_detail);
    await api.get(_categories);
    expect(
      (await cache.read(_list, query: {'cancelada': false}))?.data,
      isEmpty,
    );
    expect((await cache.read(_detail))?.data, _solicitud());
    expect((await cache.read(_categories))?.data, _catalog);
  });

  test('una instancia nueva recupera el catálogo del almacenamiento', () async {
    await save(_categories, _catalog);
    final restored = CacheService()..startSession(_user);
    expect((await restored.read(_categories))?.data, _catalog);
  });

  test('una respuesta pendiente no escribe después de cerrar sesión', () async {
    final response = Completer<({int status, Object? data})>();
    final api = _api(cache, (_) => response.future);

    final oldRequest = api.get(_list);

    // ISSUE #40: La consulta anterior debe rechazarse
    // cuando la sesión cambia durante su ejecución.
    final comprobacion = expectLater(
      oldRequest,
      throwsA(
        isA<ApiException>().having(
          (error) => error.message,
          'message',
          'La sesión cambió durante la consulta.',
        ),
      ),
    );

    await cache.endSession();
    cache.startSession(_user);

    response.complete((status: 200, data: [_solicitud()]));

    await comprobacion;
    // Comprobar que la respuesta anterior no recreó la caché.
    expect(await cache.read(_list), isNull);
  });

  test('una respuesta HTTP antigua no sobrescribe la más reciente', () async {
    final response = Completer<({int status, Object? data})>();
    final started = Completer<void>();
    var requests = 0;
    final api = _api(cache, (_) {
      if (++requests == 1) {
        started.complete();
        return response.future;
      }
      return (status: 200, data: []);
    });
    final oldRequest = api.get(_list);
    await started.future;
    await api.get(_list);
    response.complete((status: 200, data: [_solicitud()]));
    await oldRequest;
    expect((await cache.read(_list))?.data, isEmpty);
  });

  test(
    'invalida listas y el detalle afectado después de una mutación',
    () async {
      await save(_list, []);
      await save(_list, [], query: {'cancelada': true});
      await save(_detail, _solicitud());
      await save('/solicitudes/16', _solicitud(id: 16));
      await save(_categories, _catalog);
      final beforeMutation = cache.beginRead(_detail)!;
      final api = _api(cache, (_) => (status: 200, data: {}));
      await api.patch('$_detail/cancelar');
      await cache.store(beforeMutation, _solicitud());
      expect(await cache.read(_list), isNull);
      expect(await cache.read(_list, query: {'cancelada': true}), isNull);
      expect(await cache.read(_detail), isNull);
      expect((await cache.read('/solicitudes/16'))?.data, _solicitud(id: 16));
      expect((await cache.read(_categories))?.data, _catalog);
    },
  );

  test('limpia la caché al recibir 401 durante una sesión activa', () async {
    final api = _api(
      cache,
      (request) => request.path == '/auth/me'
          ? (status: 200, data: _user.toJson())
          : (status: 401, data: null),
    );
    final auth = AuthProvider(apiService: api);
    addTearDown(auth.dispose);
    await api.guardarToken('token-de-prueba');
    await auth.inicializarSesion();
    await save(_categories, _catalog);
    await expectLater(api.get(_list), throwsA(isA<ApiException>()));
    expect(auth.isAuthenticated, isFalse);
    cache.startSession(_user);
    expect(await cache.read(_categories), isNull);
  });

  test(
    'limpia la caché de una sesión expirada antes de reabrir la app',
    () async {
      await save(_categories, _catalog);
      final restored = CacheService();
      final api = _api(restored, (_) => (status: 401, data: null));
      final auth = AuthProvider(apiService: api);
      addTearDown(auth.dispose);
      await api.guardarToken('token-vencido-de-prueba');
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('usuario', jsonEncode(_user.toJson()));
      await auth.inicializarSesion();
      expect(auth.isAuthenticated, isFalse);
      expect(await api.obtenerToken(), isNull);
      restored.startSession(_user);
      expect(await restored.read(_categories), isNull);
    },
  );

  test(
    'elimina una entrada sin permitir que una petición anterior la recree',
    () async {
      await save(_detail, _solicitud());
      await save(_list, []);
      final request = cache.beginRead(_detail)!;
      await cache.remove(_detail);
      await cache.store(request, _solicitud());
      expect(await cache.read(_detail), isNull);
      expect((await cache.read(_list))?.data, isEmpty);
    },
  );
}
