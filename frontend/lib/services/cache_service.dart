import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/enums.dart';
import '../models/usuario.dart';

typedef CacheEntry = ({Object data, DateTime updatedAt});

class CacheSession {
  CacheSession._(this.user);

  final Usuario user;
  final _latestWrites = <String, int>{};
  int _nextRead = 0;
  int _mutation = 0;

  String get _prefix => 'cache:v1:user:${user.id}:${user.rol.name}:';
}

class CacheRead {
  CacheRead._(this._session, this._resource, this._sequence, this._mutation);

  final CacheSession _session;
  final String _resource;
  final int _sequence;
  final int _mutation;

  String get _key => '${_session._prefix}$_resource';
}

class CacheService {
  CacheService({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;
  CacheSession? _session;
  Future<void> _pending = Future.value();

  CacheSession? get session => _session;

  void startSession(Usuario user) {
    _session = user.id > 0 ? CacheSession._(user) : null;
  }

  Future<void> endSession({int? storedUserId}) {
    final userId = _session?.user.id ?? storedUserId;
    _session = null;
    return userId == null
        ? Future.value()
        : _removeMatching('cache:v1:user:$userId:');
  }

  // Accepts the actual API route and query parameters used by Dio.
  CacheRead? beginRead(String path, [Map<String, dynamic>? query]) {
    final current = _session;
    final resource = _resource(path, query);
    if (current == null || resource == null) return null;
    return CacheRead._(
      current,
      resource,
      ++current._nextRead,
      current._mutation,
    );
  }

  Future<void> store(CacheRead request, Object? data) {
    return _enqueue((preferences) async {
      final current = request._session;
      final resource = request._resource;
      if (!identical(current, _session) ||
          (resource != 'categorias' &&
              request._mutation != current._mutation) ||
          request._sequence <= (current._latestWrites[resource] ?? 0) ||
          !_valid(resource, current.user, data)) {
        return;
      }

      final saved = await preferences.setString(
        request._key,
        jsonEncode({
          'updatedAt': _now().toUtc().toIso8601String(),
          'data': data,
        }),
      );
      if (saved) current._latestWrites[resource] = request._sequence;
    });
  }

  Future<CacheEntry?> read(String path, {Map<String, dynamic>? query}) async {
    final current = _session;
    final resource = _resource(path, query);
    if (current == null || resource == null) return null;

    try {
      await _pending;
      final preferences = await SharedPreferences.getInstance();
      if (!identical(current, _session)) return null;

      final raw = preferences.getString('${current._prefix}$resource');
      if (raw == null) return null;
      final envelope = jsonDecode(raw);
      if (envelope is! Map || envelope['updatedAt'] is! String) return null;
      final date = DateTime.tryParse(envelope['updatedAt'] as String);
      final data = envelope['data'];
      if (date == null ||
          !date.isUtc ||
          !_valid(resource, current.user, data)) {
        return null;
      }
      return (data: data as Object, updatedAt: date);
    } catch (_) {
      return null;
    }
  }

  Future<void> remove(String path, {Map<String, dynamic>? query}) {
    final current = _session;
    final resource = _resource(path, query);
    if (current == null || resource == null) return Future.value();
    current._latestWrites[resource] = current._nextRead;
    return _enqueue((preferences) async {
      await preferences.remove('${current._prefix}$resource');
    });
  }

  Future<void> invalidateSolicitudes(CacheSession? session, {int? id}) {
    if (session == null || !identical(session, _session)) {
      return Future.value();
    }

    session._mutation++;

    final extraKeys = id == null
        ? <String>[]
        : [
            '${session._prefix}solicitud:$id',
            '${session._prefix}historial:$id',
            '${session._prefix}evidencias:$id',
          ];

    return _removeMatching(
      '${session._prefix}solicitudes:',
      extraKeys: extraKeys,
    );
  }

  Future<void> _removeMatching(
    String prefix, {
    String? extraKey,
    List<String> extraKeys = const [],
  }) {
    return _enqueue((preferences) async {
      for (final key in preferences.getKeys()) {
        if (key.startsWith(prefix) ||
            key == extraKey ||
            extraKeys.contains(key)) {
          await preferences.remove(key);
        }
      }
    });
  }

  Future<void> _enqueue(Future<void> Function(SharedPreferences) operation) {
    return _pending = _pending.then((_) async {
      try {
        await operation(await SharedPreferences.getInstance());
      } catch (_) {
        debugPrint('No se pudo completar una operación de caché local.');
      }
    });
  }

  static String? _resource(String path, Map<String, dynamic>? query) {
    if (path == '/categorias') return 'categorias';
    if (path == '/solicitudes') {
      final keys = query?.keys.toList() ?? [];
      keys.sort();
      return 'solicitudes:${jsonEncode({for (final key in keys) key: query![key]})}';
    }
    final detail = RegExp(
      r'^/solicitudes/([1-9][0-9]*)(/historial|/evidencias)?$',
    ).firstMatch(path);

    if (detail == null) return null;

    final id = detail[1];
    final recurso = detail[2];

    if (recurso == '/historial') return 'historial:$id';
    if (recurso == '/evidencias') return 'evidencias:$id';

    return 'solicitud:$id';
  }

  static bool _valid(String resource, Usuario user, Object? data) {
    if (resource == 'categorias') {
      return data is List &&
          data.every(
            (item) =>
                item is Map && _id(item['id']) && item['nombre'] is String,
          );
    }

    if (resource.startsWith('solicitudes:')) {
      return data is List && data.every((item) => _solicitud(item, user));
    }

    if (resource.startsWith('evidencias:')) {
      final solicitudId = int.tryParse(resource.split(':').last);

      return solicitudId != null &&
          data is List &&
          data.every(
            (item) =>
                item is Map &&
                _id(item['id']) &&
                item['solicitud_id'] == solicitudId &&
                _id(item['usuario_id']) &&
                item['url'] is String &&
                (item['fecha_subida'] == null ||
                    DateTime.tryParse(item['fecha_subida'].toString()) != null),
          );
    }

    if (resource.startsWith('historial:')) {
      final solicitudId = int.tryParse(resource.split(':').last);

      return solicitudId != null &&
          data is List &&
          data.every(
            (item) =>
                item is Map &&
                _id(item['id']) &&
                item['solicitud_id'] == solicitudId &&
                _id(item['usuario_id']) &&
                AccionHistorial.values.any(
                  (accion) => accion.toJson() == item['accion'],
                ) &&
                (item['estado_anterior'] == null ||
                    EstadoSolicitud.values.any(
                      (estado) => estado.toJson() == item['estado_anterior'],
                    )) &&
                (item['estado_nuevo'] == null ||
                    EstadoSolicitud.values.any(
                      (estado) => estado.toJson() == item['estado_nuevo'],
                    )) &&
                (item['fecha_cambio'] == null ||
                    DateTime.tryParse(item['fecha_cambio'].toString()) != null),
          );
    }

    return data is Map &&
        _solicitud(data, user) &&
        data['id'].toString() == resource.split(':').last;
  }

  static bool _id(Object? value) => value is int && value > 0;

  static bool _number(Object? value) =>
      (double.tryParse(value.toString())?.isFinite ?? false);

  static bool _solicitud(Object? item, Usuario user) {
    return item is Map &&
        _id(item['id']) &&
        _id(item['usuario_id']) &&
        (user.rol == RolUsuario.operador || item['usuario_id'] == user.id) &&
        _id(item['categoria_id']) &&
        item['descripcion'] is String &&
        item['direccion'] is String &&
        _number(item['latitud']) &&
        _number(item['longitud']) &&
        EstadoSolicitud.values.any(
          (estado) => estado.toJson() == item['estado'],
        ) &&
        item['cancelada'] is bool &&
        item.containsKey('cantidad_recolectada') &&
        (item['cantidad_recolectada'] == null ||
            _number(item['cantidad_recolectada'])) &&
        item['fecha_creacion'] is String &&
        DateTime.tryParse(item['fecha_creacion'] as String) != null;
  }
}
