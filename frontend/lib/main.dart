import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_routes.dart';
import 'core/app_tema.dart';

import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/solicitud_provider.dart';
import 'providers/shake_provider.dart';

import 'services/conectividad_service.dart';

import 'screens/auth/auth_gate.dart';

void main() {
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (context) => AuthProvider()..inicializarSesion(),
        ),

        ChangeNotifierProvider(
          create: (context) => ThemeProvider()..inicializarTema(),
        ),

        // ISSUE #40: Vincular las solicitudes
        // con la sesión autenticada.
        ChangeNotifierProxyProvider<AuthProvider, SolicitudProvider>(
          create: (context) => SolicitudProviderVinculado(),

          update: (context, authProvider, anterior) {
            final provider =
                anterior as SolicitudProviderVinculado? ??
                SolicitudProviderVinculado();

            provider.sincronizarSesion(authProvider);

            return provider;
          },
        ),

        ChangeNotifierProvider(
          create: (context) => ShakeProvider()..inicializar(),
        ),

        // ISSUE #40: Servicio centralizado
        // de conectividad.
        ChangeNotifierProvider(create: (context) => ConectividadService()),
      ],

      child: const CoordinadorConexion(child: MyApp()),
    ),
  );
}

// ISSUE #40: Vincular las solicitudes
// con la sesión activa.
class SolicitudProviderVinculado extends SolicitudProvider {
  int? _versionSesion;
  int? _usuarioId;
  String? _rolUsuario;

  bool _sesionInicializada = false;

  void sincronizarSesion(AuthProvider authProvider) {
    final usuario = authProvider.usuario;

    final nuevaVersion = authProvider.versionSesion;

    final nuevoUsuarioId = usuario?.id;
    final nuevoRol = usuario?.rol.name;

    if (!_sesionInicializada) {
      _versionSesion = nuevaVersion;
      _usuarioId = nuevoUsuarioId;
      _rolUsuario = nuevoRol;

      _sesionInicializada = true;

      return;
    }

    // No eliminar los datos si continúa
    // siendo exactamente la misma sesión.
    if (_versionSesion == nuevaVersion &&
        _usuarioId == nuevoUsuarioId &&
        _rolUsuario == nuevoRol) {
      return;
    }

    _versionSesion = nuevaVersion;
    _usuarioId = nuevoUsuarioId;
    _rolUsuario = nuevoRol;

    // Invalidar los datos y consultas anteriores.
    limpiarDatosSesion();
  }
}

// ISSUE #40: Coordinar la recuperación
// de conexión y la validación de sesión.
class CoordinadorConexion extends StatefulWidget {
  const CoordinadorConexion({super.key, required this.child});

  final Widget child;

  @override
  State<CoordinadorConexion> createState() => _CoordinadorConexionState();
}

class _CoordinadorConexionState extends State<CoordinadorConexion> {
  late AuthProvider _authProvider;
  late SolicitudProvider _solicitudProvider;
  late ConectividadService _conectividadService;

  bool _inicializado = false;
  bool _revisionProgramada = false;

  int? _versionSesion;
  int? _usuarioId;
  String? _rolUsuario;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      _inicializarCoordinador();
    });
  }

  // Registrar los servicios y sus listeners.
  void _inicializarCoordinador() {
    if (_inicializado || !mounted) return;

    _authProvider = context.read<AuthProvider>();

    _solicitudProvider = context.read<SolicitudProvider>();

    _conectividadService = context.read<ConectividadService>();

    // ISSUE #41: Centralizar las restricciones de escritura
    // en el provider de solicitudes.
    _solicitudProvider.vincularConectividad(_conectividadService);

    _inicializado = true;

    _authProvider.addListener(_programarRevision);

    _solicitudProvider.addListener(_programarRevision);

    _conectividadService.configurarRecuperacion(_recuperarConexion);

    _revisarEstado();

    unawaited(_conectividadService.inicializar());
  }

  // Evitar modificaciones durante
  // la construcción de los widgets.
  void _programarRevision() {
    if (!mounted || !_inicializado || _revisionProgramada) {
      return;
    }

    _revisionProgramada = true;

    scheduleMicrotask(() {
      _revisionProgramada = false;

      if (!mounted || !_inicializado) {
        return;
      }

      _revisarEstado();
    });
  }

  // ISSUE #40: Detectar cambios de sesión
  // y consultas pendientes de recuperación.
  void _revisarEstado() {
    if (!mounted || !_inicializado) return;

    final usuario = _authProvider.usuario;

    final nuevaVersion = _authProvider.versionSesion;

    final nuevoUsuarioId = usuario?.id;
    final nuevoRol = usuario?.rol.name;

    final cambioSesion =
        _versionSesion != nuevaVersion ||
        _usuarioId != nuevoUsuarioId ||
        _rolUsuario != nuevoRol;

    if (cambioSesion) {
      _versionSesion = nuevaVersion;
      _usuarioId = nuevoUsuarioId;
      _rolUsuario = nuevoRol;

      // Invalidar las recuperaciones
      // correspondientes a la sesión anterior.
      _conectividadService.limpiarEstado();

      final provider = _solicitudProvider;

      if (provider is SolicitudProviderVinculado) {
        provider.sincronizarSesion(_authProvider);
      }
    }

    // No recuperar información cuando
    // no exista una sesión autenticada.
    if (!_authProvider.isAuthenticated) {
      if (_conectividadService.requiereRecuperacion ||
          _conectividadService.recuperandoConexion) {
        _conectividadService.limpiarEstado();
      }

      return;
    }

    if (_authProvider.isInitializing || _authProvider.isLoading) {
      return;
    }

    // ISSUE #40 y #41: Detectar errores de conexión
    // durante consultas y operaciones de escritura.
    final errorEscritura = _solicitudProvider.errorEscritura;

    if (_authProvider.sesionSinConexion ||
        _solicitudProvider.modoSinConexion ||
        (errorEscritura?.esErrorDeConexion == true &&
            _solicitudProvider.escribiendo)) {
      _conectividadService.marcarSinConexion();
    }
  }

  // ISSUE #40: Comprobar que la sesión
  // continúe siendo la misma.
  bool _sesionVigente(int version) {
    if (!mounted || !_inicializado) {
      return false;
    }

    final usuario = _authProvider.usuario;

    return _authProvider.versionSesion == version &&
        _versionSesion == version &&
        _authProvider.isAuthenticated &&
        usuario?.id == _usuarioId &&
        usuario?.rol.name == _rolUsuario;
  }

  // ISSUE #40: Validar la sesión antes
  // de recuperar los recursos almacenados.
  Future<bool> _recuperarConexion() async {
    if (!mounted || !_inicializado) {
      return false;
    }

    if (!_authProvider.isAuthenticated) {
      return false;
    }

    final versionSesion = _authProvider.versionSesion;

    if (!_sesionVigente(versionSesion)) {
      return false;
    }

    try {
      // Evitar validaciones simultáneas
      // o durante el inicio de sesión.
      if (_authProvider.isInitializing ||
          _authProvider.isLoading ||
          _authProvider.validandoSesion) {
        return false;
      }

      // ISSUE #40 y #41: Evitar recuperaciones simultáneas
      // mientras existan consultas u operaciones de escritura.
      if (_solicitudProvider.consultasPendientes ||
          _solicitudProvider.recuperandoConexion ||
          _solicitudProvider.cancelando ||
          _solicitudProvider.escribiendo) {
        return false;
      }

      // Comprobar que el servidor responda
      // y que la sesión continúe autorizada.
      final sesionValida = await _authProvider.validarSesion();

      if (!_sesionVigente(versionSesion)) {
        return false;
      }

      if (!sesionValida) {
        return false;
      }

      // Actualizar los recursos afectados.
      final recuperada = await _solicitudProvider.recuperarConexion();

      if (!_sesionVigente(versionSesion)) {
        return false;
      }

      // Solo considerar exitosa la recuperación
      // cuando las consultas ya no dependan
      // de información almacenada.
      return recuperada &&
          !_authProvider.sesionSinConexion &&
          !_solicitudProvider.modoSinConexion;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    if (_inicializado) {
      _authProvider.removeListener(_programarRevision);

      _solicitudProvider.removeListener(_programarRevision);

      // ISSUE #40: Desvincular el coordinador
      // e invalidar las recuperaciones pendientes.
      _conectividadService.eliminarRecuperacion();
    }

    _inicializado = false;

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}

// Aplicación principal.
class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<ThemeProvider, AuthProvider>(
      builder: (context, themeProvider, authProvider, child) {
        // ISSUE #40: Reconstruir la navegación
        // cuando cambie la sesión autenticada.
        //
        // Esto elimina las rutas protegidas
        // cuando el usuario cierra sesión
        // o su token expira.
        final claveSesion = authProvider.isAuthenticated
            ? 'sesion_${authProvider.versionSesion}'
            : 'sin_sesion';

        return MaterialApp(
          key: ValueKey(claveSesion),

          title: 'Recolección de Reciclables',

          debugShowCheckedModeBanner: false,

          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,

          themeMode: themeProvider.themeMode,

          home: const AuthGate(),

          routes: AppRoutes.routes,
        );
      },
    );
  }
}
