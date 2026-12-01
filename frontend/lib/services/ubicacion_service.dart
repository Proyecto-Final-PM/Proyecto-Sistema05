import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

// Estados posibles al obtener la ubicación.
enum EstadoUbicacion {
  exitoso,
  permisoDenegado,
  permisoDenegadoPermanentemente,
  servicioDesactivado,
  tiempoAgotado,
  noDisponible,
  error,
}

// Resultado estructurado de la consulta.
class ResultadoUbicacion {
  const ResultadoUbicacion({
    required this.estado,
    required this.mensaje,
    this.latitud,
    this.longitud,
  });

  final EstadoUbicacion estado;
  final String mensaje;
  final double? latitud;
  final double? longitud;

  bool get exitoso => estado == EstadoUbicacion.exitoso;

  bool get tieneCoordenadas => latitud != null && longitud != null;
}

// Servicio para obtener y validar la ubicación geográfica del dispositivo.
class UbicacionService {
  UbicacionService({this.tiempoLimite = const Duration(seconds: 15)});

  final Duration tiempoLimite;

  // Comprobar si la plataforma permite obtener ubicación.
  bool get ubicacionDisponible {
    if (kIsWeb) return true;

    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.windows;
  }

  // Obtener la ubicación actual.
  Future<ResultadoUbicacion> obtenerUbicacion() async {
    // En escritorio se conserva la captura manual.
    if (!ubicacionDisponible) {
      return const ResultadoUbicacion(
        estado: EstadoUbicacion.noDisponible,
        mensaje:
            'La ubicación automática no está disponible '
            'en este dispositivo. Puedes ingresar las '
            'coordenadas manualmente.',
      );
    }

    try {
      // En dispositivos móviles comprobar que el GPS esté activo.
      // En web, el navegador administra la disponibilidad.
      if (!kIsWeb) {
        final servicioActivo = await Geolocator.isLocationServiceEnabled();

        if (!servicioActivo) {
          await _abrirAjustesUbicacion();

          return const ResultadoUbicacion(
            estado: EstadoUbicacion.servicioDesactivado,
            mensaje:
                'El servicio de ubicación está desactivado. '
                'Activa el GPS y vuelve a intentarlo.',
          );
        }
      }

      // Comprobar los permisos actuales.
      LocationPermission permiso = await Geolocator.checkPermission();

      // Solicitar permiso cuando todavía no está concedido.
      if (permiso == LocationPermission.denied ||
          permiso == LocationPermission.unableToDetermine) {
        permiso = await Geolocator.requestPermission();
      }

      if (permiso == LocationPermission.denied) {
        return const ResultadoUbicacion(
          estado: EstadoUbicacion.permisoDenegado,
          mensaje:
              'El permiso de ubicación fue denegado. '
              'Debes permitirlo para obtener tus coordenadas.',
        );
      }

      if (permiso == LocationPermission.deniedForever) {
        // En web el usuario debe cambiar el permiso
        // desde la configuración del navegador.
        if (!kIsWeb) {
          await _abrirAjustesAplicacion();
        }

        return const ResultadoUbicacion(
          estado: EstadoUbicacion.permisoDenegadoPermanentemente,
          mensaje:
              'El permiso de ubicación está denegado '
              'permanentemente. Actívalo desde los ajustes '
              'de la aplicación o del navegador.',
        );
      }

      // Solicitar posición con un tiempo límite.
      final posicion = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: tiempoLimite,
        ),
      );

      final latitud = posicion.latitude;
      final longitud = posicion.longitude;

      // Validar rangos y valores numéricos.
      if (!latitud.isFinite ||
          !longitud.isFinite ||
          latitud < -90 ||
          latitud > 90 ||
          longitud < -180 ||
          longitud > 180) {
        return const ResultadoUbicacion(
          estado: EstadoUbicacion.error,
          mensaje: 'El dispositivo devolvió coordenadas inválidas.',
        );
      }

      return ResultadoUbicacion(
        estado: EstadoUbicacion.exitoso,
        mensaje: 'Ubicación obtenida correctamente.',
        latitud: latitud,
        longitud: longitud,
      );
    } on TimeoutException {
      return const ResultadoUbicacion(
        estado: EstadoUbicacion.tiempoAgotado,
        mensaje:
            'Se agotó el tiempo de espera para obtener '
            'la ubicación. Inténtalo nuevamente.',
      );
    } on LocationServiceDisabledException {
      return const ResultadoUbicacion(
        estado: EstadoUbicacion.servicioDesactivado,
        mensaje: 'El servicio de ubicación está desactivado.',
      );
    } on PermissionDeniedException {
      return const ResultadoUbicacion(
        estado: EstadoUbicacion.permisoDenegado,
        mensaje: 'No se concedió el permiso de ubicación.',
      );
    } catch (error) {
      debugPrint('Error al obtener ubicación: $error');

      return const ResultadoUbicacion(
        estado: EstadoUbicacion.error,
        mensaje:
            'Ocurrió un error al obtener la ubicación. '
            'Puedes intentarlo nuevamente.',
      );
    }
  }

  // Abrir los ajustes de ubicación del dispositivo.
  Future<void> _abrirAjustesUbicacion() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (error) {
      debugPrint('No se pudieron abrir los ajustes de ubicación: $error');
    }
  }

  // Abrir los ajustes de permisos de la aplicación.
  Future<void> _abrirAjustesAplicacion() async {
    try {
      await Geolocator.openAppSettings();
    } catch (error) {
      debugPrint('No se pudieron abrir los ajustes de la aplicación: $error');
    }
  }
}
