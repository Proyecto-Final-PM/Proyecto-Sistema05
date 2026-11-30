import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/services/conectividad_service.dart';

void main() {
  late ConectividadService servicio;

  setUp(() {
    servicio = ConectividadService();
  });

  tearDown(() {
    servicio.dispose();
  });

  group('ISSUE #40 - ConectividadService', () {
    test('01. Estado inicial sin recuperación pendiente', () {
      expect(servicio.hayRed, isTrue);
      expect(servicio.estadoConocido, isFalse);
      expect(servicio.requiereRecuperacion, isFalse);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('02. Registrar un fallo de conexión', () {
      servicio.marcarSinConexion();

      expect(servicio.requiereRecuperacion, isTrue);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('03. No recuperar si no existe un fallo pendiente', () async {
      var llamadas = 0;

      servicio.configurarRecuperacion(() async {
        llamadas++;
        return true;
      });

      final resultado = await servicio.reintentarConexion();

      expect(resultado, isFalse);
      expect(llamadas, 0);
    });

    test('04. Recuperación exitosa de la conexión', () async {
      servicio.configurarRecuperacion(() async => true);

      servicio.marcarSinConexion();

      final resultado = await servicio.reintentarConexion();

      expect(resultado, isTrue);
      expect(servicio.requiereRecuperacion, isFalse);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('05. Conservar el fallo si no se recupera la conexión', () async {
      servicio.configurarRecuperacion(() async => false);

      servicio.marcarSinConexion();

      final resultado = await servicio.reintentarConexion();

      expect(resultado, isFalse);
      expect(servicio.requiereRecuperacion, isTrue);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('06. Controlar excepciones durante la recuperación', () async {
      servicio.configurarRecuperacion(() async {
        throw Exception('Servidor no disponible');
      });

      servicio.marcarSinConexion();

      final resultado = await servicio.reintentarConexion();

      expect(resultado, isFalse);
      expect(servicio.requiereRecuperacion, isTrue);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('07. Impedir recuperaciones simultáneas', () async {
      final completer = Completer<bool>();

      var llamadas = 0;

      servicio.configurarRecuperacion(() {
        llamadas++;
        return completer.future;
      });

      servicio.marcarSinConexion();

      final primera = servicio.reintentarConexion();

      expect(servicio.recuperandoConexion, isTrue);

      final segunda = await servicio.reintentarConexion();

      expect(segunda, isFalse);
      expect(llamadas, 1);

      completer.complete(true);

      expect(await primera, isTrue);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('08. Limpiar el estado al cerrar sesión', () {
      servicio.marcarSinConexion();

      servicio.limpiarEstado();

      expect(servicio.requiereRecuperacion, isFalse);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('09. Descartar una recuperación de una sesión anterior', () async {
      final completer = Completer<bool>();

      servicio.configurarRecuperacion(() => completer.future);

      servicio.marcarSinConexion();

      final recuperacionAnterior = servicio.reintentarConexion();

      servicio.limpiarEstado();

      servicio.marcarSinConexion();

      completer.complete(true);

      expect(await recuperacionAnterior, isFalse);

      expect(servicio.requiereRecuperacion, isTrue);
      expect(servicio.recuperandoConexion, isFalse);
    });

    test('10. Recuperar después de un intento fallido', () async {
      var intentos = 0;

      servicio.configurarRecuperacion(() async {
        intentos++;

        return intentos == 2;
      });

      servicio.marcarSinConexion();

      expect(await servicio.reintentarConexion(), isFalse);

      expect(servicio.requiereRecuperacion, isTrue);

      expect(await servicio.reintentarConexion(), isTrue);

      expect(servicio.requiereRecuperacion, isFalse);
      expect(intentos, 2);
    });

    test('11. No recuperar sin un callback registrado', () async {
      servicio.marcarSinConexion();

      final resultado = await servicio.reintentarConexion();

      expect(resultado, isFalse);
      expect(servicio.requiereRecuperacion, isTrue);
    });

    test('12. Eliminar el callback de recuperación', () async {
      var llamadas = 0;

      servicio.configurarRecuperacion(() async {
        llamadas++;
        return true;
      });

      servicio.marcarSinConexion();

      servicio.eliminarRecuperacion();

      expect(servicio.requiereRecuperacion, isFalse);

      servicio.marcarSinConexion();

      expect(await servicio.reintentarConexion(), isFalse);
      expect(llamadas, 0);
    });

    test('13. Notificar cambios en el estado de conexión', () async {
      var notificaciones = 0;

      servicio.addListener(() {
        notificaciones++;
      });

      servicio.configurarRecuperacion(() async => true);

      servicio.marcarSinConexion();

      expect(notificaciones, 1);

      await servicio.reintentarConexion();

      expect(notificaciones, 3);
    });

    test('14. No duplicar avisos de pérdida de conexión', () {
      var notificaciones = 0;

      servicio.addListener(() {
        notificaciones++;
      });

      servicio.marcarSinConexion();
      servicio.marcarSinConexion();
      servicio.marcarSinConexion();

      expect(notificaciones, 1);
      expect(servicio.requiereRecuperacion, isTrue);
    });

    test('15. Registrar una recuperación confirmada', () async {
      servicio.configurarRecuperacion(() async => true);

      expect(servicio.recuperacionesConfirmadas, 0);

      servicio.marcarSinConexion();

      expect(await servicio.reintentarConexion(), isTrue);

      expect(servicio.recuperacionesConfirmadas, 1);
    });

    test('16. Limpiar estado no confirma una recuperación', () {
      servicio.marcarSinConexion();

      servicio.limpiarEstado();

      expect(servicio.recuperacionesConfirmadas, 0);
      expect(servicio.requiereRecuperacion, isFalse);
    });

    test('17. Una recuperación fallida no incrementa el contador', () async {
      servicio.configurarRecuperacion(() async => false);

      servicio.marcarSinConexion();

      expect(await servicio.reintentarConexion(), isFalse);

      expect(servicio.recuperacionesConfirmadas, 0);
      expect(servicio.requiereRecuperacion, isTrue);
    });

    test('18. Una recuperación invalidada no incrementa el contador', () async {
      final completer = Completer<bool>();

      servicio.configurarRecuperacion(() => completer.future);

      servicio.marcarSinConexion();

      final recuperacion = servicio.reintentarConexion();

      servicio.limpiarEstado();

      completer.complete(true);

      expect(await recuperacion, isFalse);
      expect(servicio.recuperacionesConfirmadas, 0);
    });
  });
}
