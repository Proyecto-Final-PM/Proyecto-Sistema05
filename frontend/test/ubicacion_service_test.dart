import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:frontend/services/ubicacion_service.dart';

void main() {
  group('ISSUE #61 - UbicacionService', () {
    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });

    test(
      '01. Escritorio informa que la ubicación no está disponible',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;

        final servicio = UbicacionService();

        final resultado = await servicio.obtenerUbicacion();

        expect(resultado.estado, EstadoUbicacion.noDisponible);
        expect(resultado.exitoso, isFalse);
        expect(resultado.tieneCoordenadas, isFalse);
        expect(resultado.latitud, isNull);
        expect(resultado.longitud, isNull);
        expect(resultado.mensaje, contains('manualmente'));
      },
    );

    test('02. Resultado exitoso conserva las coordenadas', () {
      const resultado = ResultadoUbicacion(
        estado: EstadoUbicacion.exitoso,
        mensaje: 'Ubicación obtenida correctamente.',
        latitud: 21.8853,
        longitud: -102.2916,
      );

      expect(resultado.exitoso, isTrue);
      expect(resultado.tieneCoordenadas, isTrue);
      expect(resultado.latitud, 21.8853);
      expect(resultado.longitud, -102.2916);
    });

    test('03. Resultado de error no contiene coordenadas', () {
      const resultado = ResultadoUbicacion(
        estado: EstadoUbicacion.permisoDenegado,
        mensaje: 'El permiso fue denegado.',
      );

      expect(resultado.exitoso, isFalse);
      expect(resultado.tieneCoordenadas, isFalse);
      expect(resultado.latitud, isNull);
      expect(resultado.longitud, isNull);
    });

    test('04. El tiempo límite tiene un valor configurable', () {
      final servicio = UbicacionService(
        tiempoLimite: const Duration(seconds: 20),
      );

      expect(servicio.tiempoLimite, const Duration(seconds: 20));
    });

    test('05. Los estados de ubicación están definidos', () {
      expect(
        EstadoUbicacion.values,
        containsAll([
          EstadoUbicacion.exitoso,
          EstadoUbicacion.permisoDenegado,
          EstadoUbicacion.permisoDenegadoPermanentemente,
          EstadoUbicacion.servicioDesactivado,
          EstadoUbicacion.tiempoAgotado,
          EstadoUbicacion.noDisponible,
          EstadoUbicacion.error,
        ]),
      );
    });
  });
}
