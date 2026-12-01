import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../widgets/barra_progreso.dart';
import '../../../widgets/indicadores_animados.dart';

import '../../../models/evidencia.dart';
import '../../../models/enums.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/solicitud_provider.dart';

class DetalleScreen extends StatefulWidget {
  const DetalleScreen({super.key});

  @override
  State<DetalleScreen> createState() => _DetalleScreenState();
}

class _DetalleScreenState extends State<DetalleScreen> {
  int? _solicitudId;
  bool _iniciado = false;

  // ISSUE #40: Evitar mostrar información de una
  // solicitud anterior antes de iniciar la consulta.
  bool _consultaIniciada = false;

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

  Future<void> _confirmarCancelacion(
    BuildContext context,
    SolicitudProvider provider,
  ) async {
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

    final solicitud = provider.solicitudSeleccionada;
    final usuario = this.context.read<AuthProvider>().usuario;

    // Comprobar nuevamente que la solicitud y la
    // cuenta siguen siendo válidas.
    if (solicitud == null ||
        solicitud.id != _solicitudId ||
        usuario == null ||
        usuario.rol != RolUsuario.usuario ||
        solicitud.usuarioId != usuario.id ||
        solicitud.estado != EstadoSolicitud.solicitada ||
        solicitud.cancelada ||
        provider.cancelando) {
      return;
    }

    final scaffoldMessenger = ScaffoldMessenger.of(this.context);

    final resultado = await provider.cancelarSolicitud(_solicitudId!);

    if (!mounted) return;

    scaffoldMessenger.showSnackBar(
      SnackBar(
        content: Text(
          resultado
              ? 'Solicitud cancelada correctamente.'
              : provider.errorCancelacion ??
                    'No se pudo cancelar la solicitud.',
        ),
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

              const SizedBox(height: 12),

              OutlinedButton.icon(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.arrow_back),
                label: const Text('Volver al listado'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_solicitudId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Detalle de solicitud')),
        body: const Center(
          child: Text('No se recibió un ID de solicitud válido.'),
        ),
      );
    }

    final usuario = context.watch<AuthProvider>().usuario;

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
        builder: (context, provider, child) {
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

                    if (puedeCancelar)
                      SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          onPressed: provider.cancelando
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

                    const SizedBox(height: 12),

                    OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Volver al listado'),
                    ),

                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}