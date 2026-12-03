import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../widgets/barra_progreso.dart';
import '../../../widgets/indicadores_animados.dart';

import '../../../models/evidencia.dart';
import '../../../models/enums.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/solicitud_provider.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../services/conectividad_service.dart';
import '../../services/api_service.dart';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

import '../../services/imagen_service.dart';

class DetalleScreen extends StatefulWidget {
  const DetalleScreen({
    super.key,
    this.solicitudIdInicial,
    this.embebidoEnVistaDividida = false,
  });

  final int? solicitudIdInicial;
  final bool embebidoEnVistaDividida;

  @override
  State<DetalleScreen> createState() => _DetalleScreenState();
}

class _DetalleScreenState extends State<DetalleScreen> {
  int? _solicitudId;
  bool _iniciado = false;

  // ISSUE #40: Evitar mostrar información de una
  // solicitud anterior antes de iniciar la consulta.
  bool _consultaIniciada = false;
  // ISSUE #41: Evitar comprobaciones simultáneas.
  bool _revisandoCancelacion = false;

  // Control de carga de evidencias del operador.
  final ImagenService _imagenService = ImagenService();
  bool _procesandoEvidencia = false;

  @override
  void initState() {
    super.initState();

    if (widget.solicitudIdInicial != null && widget.solicitudIdInicial! > 0) {
      _solicitudId = widget.solicitudIdInicial;
      _iniciado = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        final provider = context.read<SolicitudProvider>();
        _actualizarDetalle(provider);
      });
    }
  }

  @override
  void didUpdateWidget(covariant DetalleScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.solicitudIdInicial != widget.solicitudIdInicial &&
        widget.solicitudIdInicial != null &&
        widget.solicitudIdInicial! > 0) {
      setState(() {
        _solicitudId = widget.solicitudIdInicial;
        _consultaIniciada = false;
      });

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        final provider = context.read<SolicitudProvider>();
        _actualizarDetalle(provider);
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_iniciado) return;

    _iniciado = true;

    final argumento = ModalRoute.of(context)?.settings.arguments;

    if (argumento is int && argumento > 0) {
      _solicitudId = argumento;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        final provider = context.read<SolicitudProvider>();

        _actualizarDetalle(provider);
      });
    }
  }

  // ISSUE #40: Consultar nuevamente todos los recursos.
  Future<void> _actualizarDetalle(SolicitudProvider provider) async {
    final id = _solicitudId;

    if (!mounted || id == null) return;

    setState(() {
      _consultaIniciada = true;
    });

    await Future.wait([
      provider.reintentarDetalle(id),
      provider.cargarCategorias(),
    ]);
  }

  // ISSUE #40: Reintentar únicamente las evidencias.
  Future<void> _actualizarEvidencias(SolicitudProvider provider) async {
    final id = _solicitudId;

    if (!mounted || id == null) return;

    await provider.cargarEvidencias(id);
  }

  String _nombreCategoria(SolicitudProvider provider, int categoriaId) {
    for (final categoria in provider.categorias) {
      if (categoria.id == categoriaId) {
        return categoria.nombre;
      }
    }

    return 'Categoría #$categoriaId';
  }

  String _formatearFecha(DateTime? fecha) {
    if (fecha == null) return 'No disponible';

    // ISSUE #40: Mostrar las fechas en hora local.
    final local = fecha.toLocal();

    final dia = local.day.toString().padLeft(2, '0');

    final mes = local.month.toString().padLeft(2, '0');

    final anio = local.year;

    final hora = local.hour.toString().padLeft(2, '0');

    final minuto = local.minute.toString().padLeft(2, '0');

    return '$dia/$mes/$anio $hora:$minuto';
  }

  double _progresoEstado(EstadoSolicitud estado) {
    switch (estado) {
      case EstadoSolicitud.solicitada:
        return 0.25;
      case EstadoSolicitud.aceptada:
        return 0.50;
      case EstadoSolicitud.enRecoleccion:
        return 0.75;
      case EstadoSolicitud.finalizada:
        return 1.0;
    }
  }

  Future<void> _abrirMapa(double latitud, double longitud) async {
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '$latitud,$longitud',
    });

    try {
      final abierto = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!abierto && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir Google Maps.')),
        );
      }
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ocurrió un error al abrir el mapa.')),
      );
    }
  }

  Color _colorEstado(EstadoSolicitud estado) {
    switch (estado) {
      case EstadoSolicitud.solicitada:
        return Colors.orange;

      case EstadoSolicitud.aceptada:
        return Colors.blue;

      case EstadoSolicitud.enRecoleccion:
        return Colors.deepPurple;

      case EstadoSolicitud.finalizada:
        return Colors.green;
    }
  }

  String _etiquetaAccion(AccionHistorial accion) {
    switch (accion) {
      case AccionHistorial.creacion:
        return 'Solicitud creada';

      case AccionHistorial.modificacion:
        return 'Solicitud modificada';

      case AccionHistorial.cambioEstado:
        return 'Cambio de estado';

      case AccionHistorial.cancelacion:
        return 'Solicitud cancelada';
    }
  }

  // ISSUE #40: Aviso reutilizable de modo sin conexión.
  Widget _construirAvisoSinConexion({
    required String recurso,
    required EstadoConsulta estado,
    required VoidCallback reintentar,
    required bool cargando,
  }) {
    if (!estado.sinConexion) {
      return const SizedBox.shrink();
    }

    final colores = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colores.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.wifi_off,
                size: 22,
                color: colores.onTertiaryContainer,
              ),

              const SizedBox(width: 8),

              Expanded(
                child: Text(
                  'Modo sin conexión: $recurso',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colores.onTertiaryContainer,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            estado.desdeCache
                ? 'Estás visualizando información almacenada '
                      'en este dispositivo.'
                : estado.sinDatosEnCache
                ? 'No existe información almacenada '
                      'para esta consulta.'
                : 'No se pudo conectar con el servidor.',
            style: TextStyle(color: colores.onTertiaryContainer),
          ),

          if (estado.fechaActualizacion != null) ...[
            const SizedBox(height: 6),

            Text(
              'Última actualización: '
              '${_formatearFecha(estado.fechaActualizacion)}',
              style: TextStyle(
                fontSize: 12,
                color: colores.onTertiaryContainer,
              ),
            ),
          ],

          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: cargando ? null : reintentar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar conexión'),
            ),
          ),
        ],
      ),
    );
  }

  // ISSUE #40: Mostrar errores HTTP de forma
  // independiente a los errores de conexión.
  Widget _construirError({
    required String mensaje,
    required VoidCallback reintentar,
    bool cargando = false,
  }) {
    final colores = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline, color: colores.error),

            const SizedBox(width: 8),

            Expanded(
              child: Text(mensaje, style: TextStyle(color: colores.error)),
            ),
          ],
        ),

        const SizedBox(height: 8),

        TextButton.icon(
          onPressed: cargando ? null : reintentar,
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar'),
        ),
      ],
    );
  }

  // ISSUE #41: Mostrar avisos de las operaciones de escritura.
  void _mostrarAvisoEscritura(String mensaje) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  // ISSUE #41: Verificar la conexión antes de cancelar.
  bool _verificarConexionEscritura() {
    final conectividad = context.read<ConectividadService?>();
    final aviso = conectividad?.avisoEscritura;

    if (aviso != null) {
      _mostrarAvisoEscritura(aviso);
      return false;
    }

    return true;
  }

  // ISSUE #41: Resolver cancelaciones sin confirmar
  // mediante consultas directas al servidor.
  Future<void> _revisarCancelacionIncierta(SolicitudProvider provider) async {
    final id = _solicitudId;

    if (!mounted ||
        id == null ||
        _revisandoCancelacion ||
        provider.cancelando ||
        provider.escribiendo ||
        !provider.cancelacionIncierta(id)) {
      return;
    }

    if (!_verificarConexionEscritura()) {
      return;
    }

    final auth = context.read<AuthProvider>();
    final versionSesion = auth.versionSesion;

    setState(() => _revisandoCancelacion = true);

    try {
      final solicitud = await provider.consultarCancelacionIncierta(id);

      if (!mounted ||
          _solicitudId != id ||
          auth.versionSesion != versionSesion) {
        return;
      }

      final usuario = auth.usuario;

      if (usuario == null ||
          usuario.rol != RolUsuario.usuario ||
          solicitud.usuarioId != usuario.id) {
        _mostrarAvisoEscritura(
          'No tienes permiso para realizar esta operación.',
        );

        return;
      }

      // CASO 1: El servidor confirma la cancelación.
      if (solicitud.cancelada) {
        final resuelta = provider.resolverCancelacionIncierta(
          id,
          confirmadoPorUsuario: true,
        );

        if (!resuelta) {
          _mostrarAvisoEscritura(
            'No se pudo completar la comprobación. '
            'Intenta nuevamente.',
          );

          return;
        }

        await _actualizarDetalle(provider);

        if (!mounted || auth.versionSesion != versionSesion) {
          return;
        }

        _mostrarAvisoEscritura(
          'El servidor confirmó que la solicitud está '
          'cancelada. No se realizó otro envío.',
        );

        return;
      }

      // CASO 2: La solicitud cambió de estado.
      if (solicitud.estado != EstadoSolicitud.solicitada) {
        final resuelta = provider.resolverCancelacionIncierta(
          id,
          confirmadoPorUsuario: true,
        );

        if (!resuelta) {
          _mostrarAvisoEscritura('No se pudo completar la comprobación.');

          return;
        }

        await _actualizarDetalle(provider);

        if (!mounted || auth.versionSesion != versionSesion) {
          return;
        }

        _mostrarAvisoEscritura(
          'La solicitud cambió de estado y ya no '
          'puede cancelarse.',
        );

        return;
      }

      // CASO 3: La solicitud continúa activa.
      final autorizado = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Comprobar cancelación'),
          content: Text(
            'La solicitud #$id continúa activa '
            'según la consulta al servidor.\n\n'
            'Esto no garantiza que el envío anterior '
            'haya terminado.\n\n'
            '¿Deseas autorizar un nuevo intento '
            'de cancelación?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Volver'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Autorizar reintento'),
            ),
          ],
        ),
      );

      if (!mounted ||
          autorizado != true ||
          _solicitudId != id ||
          auth.versionSesion != versionSesion) {
        return;
      }

      if (!_verificarConexionEscritura()) {
        return;
      }

      final usuarioActual = auth.usuario;

      if (usuarioActual == null ||
          usuarioActual.id != solicitud.usuarioId ||
          usuarioActual.rol != RolUsuario.usuario) {
        return;
      }

      final resuelta = provider.resolverCancelacionIncierta(
        id,
        confirmadoPorUsuario: true,
      );

      if (!resuelta) {
        _mostrarAvisoEscritura(
          'No se pudo autorizar el reintento. '
          'Comprueba nuevamente la conexión.',
        );

        return;
      }

      await _actualizarDetalle(provider);

      if (!mounted || auth.versionSesion != versionSesion) {
        return;
      }

      _mostrarAvisoEscritura(
        'Se autorizó un nuevo intento. '
        'Presiona nuevamente Cancelar solicitud '
        'para realizar la operación.',
      );

      // No repetir automáticamente el PATCH.
    } on ApiException catch (error) {
      if (!mounted) return;

      _mostrarAvisoEscritura(error.message);
    } catch (_) {
      if (!mounted) return;

      _mostrarAvisoEscritura(
        'No se pudo comprobar la cancelación '
        'con el servidor.',
      );
    } finally {
      if (mounted) {
        setState(() => _revisandoCancelacion = false);
      }
    }
  }

  // ISSUE #41: Cancelar únicamente cuando exista conexión
  // y evitar repetir operaciones sin confirmar.
  Future<void> _confirmarCancelacion(
    BuildContext context,
    SolicitudProvider provider,
  ) async {
    final id = _solicitudId;

    if (id == null ||
        _revisandoCancelacion ||
        provider.cancelando ||
        provider.escribiendo) {
      return;
    }

    // Verificar la conexión antes de mostrar el diálogo.
    if (!_verificarConexionEscritura()) {
      return;
    }

    // ISSUE #41: Comprobar la operación anterior
    // antes de permitir otra cancelación.
    if (provider.cancelacionIncierta(id)) {
      await _revisarCancelacionIncierta(provider);
      return;
    }

    // Mostrar el diálogo de confirmación.
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar solicitud'),
        content: const Text(
          '¿Estás seguro de que deseas cancelar esta solicitud?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Volver'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Cancelar solicitud'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    // La conexión pudo perderse mientras el diálogo
    // permanecía abierto.
    if (!_verificarConexionEscritura()) {
      return;
    }

    final solicitud = provider.solicitudSeleccionada;
    final usuario = this.context.read<AuthProvider>().usuario;

    // Comprobar nuevamente las reglas de autorización.
    if (solicitud == null ||
        solicitud.id != id ||
        _solicitudId != id ||
        usuario == null ||
        usuario.rol != RolUsuario.usuario ||
        solicitud.usuarioId != usuario.id ||
        solicitud.estado != EstadoSolicitud.solicitada ||
        solicitud.cancelada ||
        provider.cancelando ||
        provider.escribiendo) {
      return;
    }

    // Evitar operar sobre información almacenada
    // que podría estar desactualizada.
    if (provider.detalleDesdeCache ||
        provider.cargandoDetalle ||
        provider.errorDetalle != null) {
      _mostrarAvisoEscritura(
        'Actualiza la información de la solicitud '
        'antes de cancelarla.',
      );

      return;
    }

    final resultado = await provider.cancelarSolicitud(id);

    if (!mounted) return;

    if (resultado) {
      _mostrarAvisoEscritura('Solicitud cancelada correctamente.');

      return;
    }

    final error = provider.errorEscritura;

    _mostrarAvisoEscritura(
      error?.message ??
          provider.errorCancelacion ??
          'No se pudo cancelar la solicitud.',
    );
  }

  // ISSUE #41: Aviso visible de cancelación sin confirmar.
  Widget _construirAvisoCancelacionIncierta(SolicitudProvider provider) {
    final id = _solicitudId;

    if (id == null || !provider.cancelacionIncierta(id)) {
      return const SizedBox.shrink();
    }

    final conectividad = context.watch<ConectividadService?>();

    final colores = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colores.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: colores.onErrorContainer,
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  'Cancelación sin confirmar',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colores.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          Text(
            'No se pudo confirmar la cancelación anterior. '
            'Comprueba la información del servidor '
            'antes de volver a intentarlo.',
            style: TextStyle(color: colores.onErrorContainer),
          ),

          const SizedBox(height: 10),

          OutlinedButton.icon(
            onPressed:
                _revisandoCancelacion ||
                    provider.cancelando ||
                    provider.escribiendo ||
                    conectividad?.avisoEscritura != null
                ? null
                : () => _revisarCancelacionIncierta(provider),
            icon: const Icon(Icons.fact_check_outlined),
            label: Text(
              _revisandoCancelacion
                  ? 'Comprobando...'
                  : 'Comprobar cancelación',
            ),
          ),
        ],
      ),
    );
  }

  Widget _dato(String titulo, String valor, {IconData? icono}) {
    final colores = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icono != null) ...[
            Icon(icono, size: 21, color: colores.onSurfaceVariant),

            const SizedBox(width: 12),
          ],

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  titulo,
                  style: TextStyle(
                    fontSize: 13,
                    color: colores.onSurfaceVariant,
                  ),
                ),

                const SizedBox(height: 4),

                Text(
                  valor.isEmpty ? 'No disponible' : valor,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ISSUE #40: Marcador de fotografía no disponible.
  Widget _imagenNoDisponible({required bool sinConexion}) {
    final colores = Theme.of(context).colorScheme;

    return Container(
      width: 220,
      height: 160,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colores.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            sinConexion
                ? Icons.cloud_off_outlined
                : Icons.broken_image_outlined,
            size: 36,
            color: colores.onSurfaceVariant,
          ),

          const SizedBox(height: 8),

          Text(
            sinConexion
                ? 'Imagen no disponible sin conexión'
                : 'No se pudo cargar la imagen',
            textAlign: TextAlign.center,
            style: TextStyle(color: colores.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _abrirEvidenciaAmpliada({
    required Evidencia evidencia,
    required String url,
    required Map<String, String> headers,
  }) {
    final heroTag = 'evidencia_${evidencia.id}';

    Navigator.of(context).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black87,
        pageBuilder: (context, animation, secondaryAnimation) {
          return Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.black54,
              foregroundColor: Colors.white,
              title: Text('Evidencia #${evidencia.id}'),
            ),
            body: GestureDetector(
              onTap: () => Navigator.of(context).pop(),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Hero(
                    tag: heroTag,
                    child: InteractiveViewer(
                      minScale: 1.0,
                      maxScale: 4.0,
                      child: Image.network(
                        url,
                        headers: headers,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return _imagenNoDisponible(sinConexion: false);
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ISSUE #40: Mostrar metadatos de una evidencia
  // independientemente de su archivo de imagen.
  Widget _construirTarjetaEvidencia(Evidencia evidencia, Widget imagen) {
    return SizedBox(
      width: 220,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: imagen),

          const SizedBox(height: 6),

          Text(
            'Evidencia #${evidencia.id}',
            style: const TextStyle(fontWeight: FontWeight.w500),
          ),

          Text(
            _formatearFecha(evidencia.fechaSubida),
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  // Verificar que el operador pueda adjuntar evidencias.
  bool _puedeAdjuntarEvidencia(SolicitudProvider provider, int id) {
    final usuario = context.read<AuthProvider>().usuario;
    final solicitud = provider.solicitudSeleccionada;

    return usuario != null &&
        usuario.rol == RolUsuario.operador &&
        solicitud != null &&
        solicitud.id == id &&
        _solicitudId == id &&
        !solicitud.cancelada &&
        !provider.detalleDesdeCache &&
        !provider.cargandoDetalle &&
        provider.errorDetalle == null &&
        !provider.escribiendo;
  }

  // Seleccionar y adjuntar una evidencia como operador.
  Future<void> _adjuntarEvidencia(SolicitudProvider provider) async {
    final id = _solicitudId;

    if (id == null ||
        _procesandoEvidencia ||
        !_puedeAdjuntarEvidencia(provider, id)) {
      return;
    }

    if (!_verificarConexionEscritura()) return;

    final auth = context.read<AuthProvider>();
    final versionSesion = auth.versionSesion;

    bool contextoVigente() =>
        mounted && _solicitudId == id && auth.versionSesion == versionSesion;

    setState(() => _procesandoEvidencia = true);

    try {
      // Revisar una carga anterior cuyo resultado sea incierto.
      if (provider.evidenciaIncierta(id)) {
        final evidencias = await provider.consultarEvidenciasConfirmadas(id);

        if (!mounted || !contextoVigente()) return;

        final registros = evidencias.isEmpty
            ? 'No hay evidencias registradas.'
            : evidencias.map((e) => 'Evidencia #${e.id}').join('\n');

        final autorizado = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Comprobar evidencias'),
            content: SingleChildScrollView(
              child: Text(
                'No se pudo confirmar la carga anterior.\n\n'
                '$registros\n\n'
                'Revisa las evidencias antes de autorizar '
                'otro intento. Repetir la carga podría '
                'generar fotografías duplicadas.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cerrar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Autorizar reintento'),
              ),
            ],
          ),
        );

        if (!mounted || !contextoVigente() || autorizado != true) return;

        if (!_verificarConexionEscritura() ||
            !_puedeAdjuntarEvidencia(provider, id)) {
          return;
        }

        final resuelta = provider.resolverEvidenciaIncierta(
          id,
          confirmadoPorUsuario: true,
        );

        if (resuelta) {
          await provider.cargarEvidencias(id);

          if (!mounted || !contextoVigente()) return;

          _mostrarAvisoEscritura(
            'Reintento autorizado. Puedes seleccionar '
            'una fotografía nuevamente.',
          );
        } else {
          _mostrarAvisoEscritura('No se pudo autorizar el reintento.');
        }

        // No reenviar automáticamente la fotografía.
        return;
      }

      // La cámara nativa no está habilitada en Windows.
      final permiteCamara =
          kIsWeb ||
          defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS;

      final origen = await showDialog<ImageSource>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Adjuntar evidencia'),
          children: [
            if (permiteCamara)
              SimpleDialogOption(
                onPressed: () =>
                    Navigator.pop(dialogContext, ImageSource.camera),
                child: const ListTile(
                  leading: Icon(Icons.camera_alt_outlined),
                  title: Text('Tomar fotografía'),
                ),
              ),
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.pop(dialogContext, ImageSource.gallery),
              child: const ListTile(
                leading: Icon(Icons.photo_library_outlined),
                title: Text('Seleccionar imagen'),
              ),
            ),
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancelar'),
            ),
          ],
        ),
      );

      if (!mounted || !contextoVigente() || origen == null) return;

      final imagen = origen == ImageSource.camera
          ? await _imagenService.tomarFotografia()
          : await _imagenService.seleccionarGaleria();

      if (!mounted || !contextoVigente() || imagen == null) return;

      // Confirmar la fotografía antes de enviarla.
      final bytes = await imagen.readAsBytes();

      if (!mounted || !contextoVigente()) return;

      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) {
        _mostrarAvisoEscritura('Selecciona una imagen válida de máximo 5 MB.');
        return;
      }

      final confirmar = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Confirmar evidencia'),
          content: SizedBox(
            width: 350,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.memory(
                    bytes,
                    height: 220,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) =>
                        const Text('No se pudo mostrar la vista previa.'),
                  ),
                  const SizedBox(height: 12),
                  Text(imagen.name),
                  const SizedBox(height: 8),
                  Text('Solicitud #$id'),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Subir evidencia'),
            ),
          ],
        ),
      );

      if (!contextoVigente() || confirmar != true) return;

      // Comprobar nuevamente permisos y conexión.
      if (!_verificarConexionEscritura() ||
          !_puedeAdjuntarEvidencia(provider, id)) {
        return;
      }

      final resultado = await provider.subirEvidencia(
        solicitudId: id,
        imagen: imagen,
      );

      if (!contextoVigente()) return;

      if (resultado) {
        _mostrarAvisoEscritura('Evidencia registrada correctamente.');
      } else {
        _mostrarAvisoEscritura(
          provider.errorEscritura?.message ?? 'No se pudo subir la evidencia.',
        );
      }
    } on ApiException catch (error) {
      if (contextoVigente()) {
        _mostrarAvisoEscritura(error.message);
      }
    } catch (_) {
      if (contextoVigente()) {
        _mostrarAvisoEscritura('No se pudo seleccionar o subir la fotografía.');
      }
    } finally {
      if (mounted) {
        setState(() => _procesandoEvidencia = false);
      }
    }
  }

  Widget _construirEvidencias(SolicitudProvider provider) {
    if (provider.cargandoEvidencias) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: IndicadorCargaAnimado(mensaje: 'Cargando evidencias...'),
      );
    }

    final estado = provider.estadoEvidencias;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ISSUE #40: Aviso independiente de evidencias.
        _construirAvisoSinConexion(
          recurso: 'Evidencias',
          estado: estado,
          cargando: provider.cargandoEvidencias,
          reintentar: () => _actualizarEvidencias(provider),
        ),

        if (provider.errorEvidencias != null) ...[
          if (!estado.sinConexion)
            _construirError(
              mensaje:
                  'No se pudieron cargar las evidencias: '
                  '${provider.errorEvidencias}',
              reintentar: () => _actualizarEvidencias(provider),
            ),
        ] else if (provider.evidencias.isEmpty)
          const Text('Esta solicitud no tiene evidencias adjuntas.')
        else if (estado.desdeCache) ...[
          // ISSUE #40: La caché contiene metadatos,
          // no archivos de imagen.
          const Text(
            'La información de las evidencias está almacenada, '
            'pero las fotografías requieren conexión con el servidor.',
          ),

          const SizedBox(height: 12),

          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: provider.evidencias.map((evidencia) {
              return _construirTarjetaEvidencia(
                evidencia,
                _imagenNoDisponible(sinConexion: true),
              );
            }).toList(),
          ),
        ] else
          _construirImagenesEnLinea(provider),
      ],
    );
  }

  Widget _construirImagenesEnLinea(SolicitudProvider provider) {
    return FutureBuilder(
      future: provider.obtenerHeadersEvidencia(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: IndicadorCargaAnimado(compacto: true),
          );
        }

        if (snapshot.hasError || !snapshot.hasData) {
          return _construirError(
            mensaje:
                'No se pudieron obtener las credenciales '
                'para mostrar las imágenes.',
            reintentar: () => _actualizarEvidencias(provider),
          );
        }

        final headers = snapshot.data!;

        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: provider.evidencias.map((Evidencia evidencia) {
            final url = provider.obtenerUrlEvidencia(evidencia);
            final heroTag = 'evidencia_${evidencia.id}';

            return _construirTarjetaEvidencia(
              evidencia,
              GestureDetector(
                onTap: () => _abrirEvidenciaAmpliada(
                  evidencia: evidencia,
                  url: url,
                  headers: headers,
                ),
                child: Hero(
                  tag: heroTag,
                  child: Image.network(
                    url,
                    headers: headers,
                    width: 220,
                    height: 160,
                    fit: BoxFit.cover,
                    errorBuilder: (context, error, stackTrace) {
                      return _imagenNoDisponible(sinConexion: false);
                    },
                  ),
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _construirHistorial(SolicitudProvider provider) {
    if (provider.cargandoHistorial) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: IndicadorCargaAnimado(mensaje: 'Cargando historial...'),
      );
    }

    final estado = provider.estadoHistorial;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ISSUE #40: Aviso independiente del historial.
        _construirAvisoSinConexion(
          recurso: 'Historial',
          estado: estado,
          cargando: provider.cargandoHistorial,
          reintentar: () => provider.cargarHistorial(_solicitudId!),
        ),

        if (provider.errorHistorial != null) ...[
          if (!estado.sinConexion)
            _construirError(
              mensaje:
                  'No se pudo cargar el historial: '
                  '${provider.errorHistorial}',
              reintentar: () => provider.cargarHistorial(_solicitudId!),
            ),
        ] else if (provider.historial.isEmpty)
          const Text('Esta solicitud todavía no tiene movimientos registrados.')
        else
          ...provider.historial.map((movimiento) {
            final estadoAnterior = movimiento.estadoAnterior;

            final estadoNuevo = movimiento.estadoNuevo;

            final hayCambioEstado =
                estadoAnterior != null &&
                estadoNuevo != null &&
                estadoAnterior != estadoNuevo;

            return Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 3),
                    child: Icon(Icons.history, color: Colors.blue, size: 22),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _etiquetaAccion(movimiento.accion),
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),

                        if (hayCambioEstado) ...[
                          const SizedBox(height: 5),

                          Text(
                            '${estadoAnterior.etiquetaVisible} → '
                            '${estadoNuevo.etiquetaVisible}',
                            style: TextStyle(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                          ),
                        ],

                        const SizedBox(height: 5),

                        Text(
                          _formatearFecha(movimiento.fechaCambio),
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  // ISSUE #40: Mostrar un error de detalle sin
  // confundir la ausencia de caché con un error HTTP.
  Widget _construirErrorDetalle(SolicitudProvider provider) {
    final estado = provider.estadoDetalle;
    final colores = Theme.of(context).colorScheme;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (estado.sinConexion) ...[
                Icon(
                  Icons.cloud_off_outlined,
                  size: 56,
                  color: colores.primary,
                ),

                const SizedBox(height: 16),

                _construirAvisoSinConexion(
                  recurso: 'Detalle de solicitud',
                  estado: estado,
                  cargando: provider.cargandoDetalle,
                  reintentar: () => _actualizarDetalle(provider),
                ),
              ] else ...[
                Icon(Icons.error_outline, size: 48, color: colores.error),

                const SizedBox(height: 12),

                Text(
                  'No se pudo cargar la solicitud:\n'
                  '${provider.errorDetalle}',
                  textAlign: TextAlign.center,
                ),

                const SizedBox(height: 16),

                ElevatedButton.icon(
                  onPressed: () => _actualizarDetalle(provider),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ],

              if (!widget.embebidoEnVistaDividida) ...[
                const SizedBox(height: 12),

                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Volver al listado'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirCuerpoDetalle(SolicitudProvider provider) {
    final usuario = context.watch<AuthProvider>().usuario;

    if (usuario == null) {
      return const Center(
        child: Text('Inicia sesión para consultar la solicitud.'),
      );
    }

    if (!_consultaIniciada || provider.cargandoDetalle) {
      return const IndicadorCargaAnimado(mensaje: 'Cargando detalle...');
    }

    if (provider.errorDetalle != null) {
      return _construirErrorDetalle(provider);
    }

    final solicitud = provider.solicitudSeleccionada;

    if (solicitud == null || solicitud.id != _solicitudId) {
      return const Center(child: Text('No se encontró la solicitud.'));
    }

    // Mantener las restricciones de propiedad
    // y estado para cancelar una solicitud.
    final puedeCancelar =
        usuario.rol == RolUsuario.usuario &&
        solicitud.usuarioId == usuario.id &&
        solicitud.estado == EstadoSolicitud.solicitada &&
        !solicitud.cancelada;

    final colorEstado = _colorEstado(solicitud.estado);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 850),
        child: RefreshIndicator(
          // ISSUE #40: Actualizar mediante
          // desplazamiento hacia abajo.
          onRefresh: () => _actualizarDetalle(provider),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              // ISSUE #41: Mostrar operaciones sin confirmar.
              if (usuario.rol == RolUsuario.usuario &&
                  solicitud.usuarioId == usuario.id)
                _construirAvisoCancelacionIncierta(provider),

              // ISSUE #40: Aviso del detalle.
              _construirAvisoSinConexion(
                recurso: 'Detalle de solicitud',
                estado: provider.estadoDetalle,
                cargando: provider.cargandoDetalle,
                reintentar: () => _actualizarDetalle(provider),
              ),

              // ISSUE #40: Aviso de categorías.
              _construirAvisoSinConexion(
                recurso: 'Categorías',
                estado: provider.estadoCategorias,
                cargando: provider.cargandoCategorias,
                reintentar: provider.cargarCategorias,
              ),

              if (provider.errorCategorias != null &&
                  !provider.estadoCategorias.sinConexion)
                _construirError(
                  mensaje:
                      'No se pudieron cargar las categorías: '
                      '${provider.errorCategorias}',
                  reintentar: provider.cargarCategorias,
                  cargando: provider.cargandoCategorias,
                ),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Text(
                            'Información general',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),

                          Chip(
                            label: Text(
                              solicitud.cancelada
                                  ? 'Cancelada'
                                  : solicitud.estado.etiquetaVisible,
                              style: const TextStyle(color: Colors.white),
                            ),
                            backgroundColor: solicitud.cancelada
                                ? Colors.red
                                : colorEstado,
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      BarraProgresoFlujo(
                        progreso: _progresoEstado(solicitud.estado),
                        etiquetaEstado: solicitud.cancelada
                            ? 'Flujo cancelado (${solicitud.estado.etiquetaVisible})'
                            : 'Flujo: ${solicitud.estado.etiquetaVisible}',
                        cancelada: solicitud.cancelada,
                      ),

                      const Divider(height: 28),

                      _dato(
                        'Número de solicitud',
                        '#${solicitud.id}',
                        icono: Icons.confirmation_number_outlined,
                      ),

                      _dato(
                        'Categoría',
                        _nombreCategoria(provider, solicitud.categoriaId),
                        icono: Icons.category_outlined,
                      ),

                      _dato(
                        'Descripción',
                        solicitud.descripcion,
                        icono: Icons.description_outlined,
                      ),

                      _dato(
                        'Dirección',
                        solicitud.direccion,
                        icono: Icons.location_on_outlined,
                      ),

                      _dato(
                        'Coordenadas',
                        '${solicitud.latitud}, ${solicitud.longitud}',
                        icono: Icons.my_location,
                      ),

                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () =>
                              _abrirMapa(solicitud.latitud, solicitud.longitud),
                          icon: const Icon(Icons.map_outlined),
                          label: const Text('Ver en el mapa'),
                        ),
                      ),

                      _dato(
                        'Fecha de creación',
                        _formatearFecha(solicitud.fechaCreacion),
                        icono: Icons.calendar_today_outlined,
                      ),

                      _dato(
                        'Cantidad recolectada',
                        solicitud.cantidadRecolectada == null
                            ? 'Sin registrar'
                            : '${solicitud.cantidadRecolectada} kg',
                        icono: Icons.scale_outlined,
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Evidencias',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const Divider(height: 28),

                      _construirEvidencias(provider),
                      // Permitir al operador adjuntar evidencias.
                      if (usuario.rol == RolUsuario.operador &&
                          !solicitud.cancelada) ...[
                        const SizedBox(height: 16),

                        if (provider.evidenciaIncierta(solicitud.id))
                          const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Existe una carga de evidencia sin confirmar. '
                              'Comprueba los registros antes de reintentar.',
                            ),
                          ),

                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed:
                                _procesandoEvidencia ||
                                    provider.cargandoEvidencias ||
                                    context
                                            .watch<ConectividadService?>()
                                            ?.avisoEscritura !=
                                        null ||
                                    !_puedeAdjuntarEvidencia(
                                      provider,
                                      solicitud.id,
                                    )
                                ? null
                                : () => _adjuntarEvidencia(provider),

                            icon: _procesandoEvidencia
                                ? const IndicadorCargaAnimado(compacto: true)
                                : Icon(
                                    provider.evidenciaIncierta(solicitud.id)
                                        ? Icons.fact_check_outlined
                                        : Icons.add_a_photo_outlined,
                                  ),

                            label: Text(
                              _procesandoEvidencia
                                  ? 'Procesando evidencia...'
                                  : provider.evidenciaIncierta(solicitud.id)
                                  ? 'Comprobar evidencias'
                                  : 'Adjuntar evidencia',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Historial de movimientos',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),

                      const Divider(height: 28),

                      _construirHistorial(provider),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 20),

              if (puedeCancelar && !provider.cancelacionIncierta(solicitud.id))
                SizedBox(
                  height: 48,
                  child: ElevatedButton.icon(
                    onPressed:
                        provider.cancelando ||
                            provider.escribiendo ||
                            _revisandoCancelacion
                        ? null
                        : () => _confirmarCancelacion(context, provider),
                    icon: provider.cancelando
                        ? const IndicadorCargaAnimado(compacto: true)
                        : const Icon(Icons.cancel_outlined),
                    label: Text(
                      provider.cancelando
                          ? 'Cancelando...'
                          : 'Cancelar solicitud',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ),

              if (!widget.embebidoEnVistaDividida) ...[
                const SizedBox(height: 12),

                OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Volver al listado'),
                ),
              ],

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_solicitudId == null) {
      if (widget.embebidoEnVistaDividida) {
        return const Center(
          child: Text('No se recibió un ID de solicitud válido.'),
        );
      }

      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de solicitud')),
        body: const Center(
          child: Text('No se recibió un ID de solicitud válido.'),
        ),
      );
    }

    if (widget.embebidoEnVistaDividida) {
      return Consumer<SolicitudProvider>(
        builder: (context, provider, child) {
          return Column(
            children: [
              Material(
                elevation: 1,
                color: Theme.of(context).colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Solicitud #$_solicitudId',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Actualizar',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints.tightFor(
                          width: 40,
                          height: 40,
                        ),
                        visualDensity: VisualDensity.compact,
                        onPressed:
                            provider.cargandoDetalle ||
                                provider.cargandoEvidencias ||
                                provider.cargandoHistorial ||
                                provider.cargandoCategorias
                            ? null
                            : () => _actualizarDetalle(provider),
                        icon: const Icon(Icons.refresh, size: 22),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(child: _construirCuerpoDetalle(provider)),
            ],
          );
        },
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Solicitud #$_solicitudId',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          // ISSUE #40: Actualización manual del detalle.
          Consumer<SolicitudProvider>(
            builder: (context, provider, child) {
              final cargando =
                  provider.cargandoDetalle ||
                  provider.cargandoEvidencias ||
                  provider.cargandoHistorial ||
                  provider.cargandoCategorias;

              return IconButton(
                tooltip: 'Actualizar',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 40,
                  height: 40,
                ),
                onPressed: cargando ? null : () => _actualizarDetalle(provider),
                icon: const Icon(Icons.refresh, size: 22),
              );
            },
          ),
        ],
      ),
      body: Consumer<SolicitudProvider>(
        builder: (context, provider, child) =>
            _construirCuerpoDetalle(provider),
      ),
    );
  }
}
