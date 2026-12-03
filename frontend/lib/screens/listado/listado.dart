import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:provider/provider.dart';
import '../../widgets/indicadores_animados.dart';
import '../../widgets/animaciones_base.dart';

import '../../core/app_routes.dart';
import '../../core/breakpoints.dart';
import '../../models/solicitud.dart';
import '../../models/enums.dart';
import '../../models/usuario.dart';
import '../../providers/auth_provider.dart';
import '../../providers/solicitud_provider.dart';
import '../detalle/detalle.dart';
import '../formulario/formulario.dart';
import '../../providers/shake_provider.dart';
import '../../services/shake_detector.dart';
import '../../widgets/contenedor_adaptable.dart';
import '../../services/conectividad_service.dart';
import '../../services/api_service.dart';

class ListadoScreen extends StatefulWidget {
  const ListadoScreen({super.key});

  @override
  State<ListadoScreen> createState() => _ListadoScreenState();
}

class _ListadoScreenState extends State<ListadoScreen> {
  static const double _umbralPantallaAncha = 900.0;

  final TextEditingController _busquedaController = TextEditingController();

  late final ShakeDetector _shakeDetector;
  ShakeProvider? _shakeProvider;
  int? _solicitudSeleccionadaId;

  @override
  void initState() {
    super.initState();

    _shakeDetector = ShakeDetector(
      onShake: _actualizarPorSacudida,
      threshold: 15.0,
      cooldown: const Duration(seconds: 2),
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;

      final solicitudProvider = context.read<SolicitudProvider>();
      final argumentos = ModalRoute.of(context)?.settings.arguments;
      final shakeProvider = context.read<ShakeProvider>();

      if (argumentos is Map<String, dynamic>) {
        final estado = argumentos['estado'] as String?;
        final cancelada = argumentos['cancelada'] as bool?;

        await solicitudProvider.aplicarFiltrosDashboard(
          estado: estado,
          cancelada: cancelada,
        );

        await solicitudProvider.cargarCategorias();
      } else {
        await solicitudProvider.reintentarListado();
      }

      if (!mounted) return;

      if (solicitudProvider.solicitudes.isNotEmpty) {
        setState(() {
          _solicitudSeleccionadaId ??= solicitudProvider.solicitudes.first.id;
        });
      }

      _shakeProvider = shakeProvider;
      _shakeProvider!.addListener(_sincronizarDetector);

      _sincronizarDetector();
    });
  }

  @override
  void dispose() {
    _shakeProvider?.removeListener(_sincronizarDetector);
    _shakeDetector.dispose();
    _busquedaController.dispose();

    super.dispose();
  }

  void _actualizarPorSacudida() {
    if (!mounted) return;

    final provider = context.read<SolicitudProvider>();

    // Evitar actualizaciones simultáneas.
    if (provider.cargandoSolicitudes) return;

    ScaffoldMessenger.of(context).hideCurrentSnackBar();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.vibration, color: Colors.white),
            SizedBox(width: 12),
            Expanded(
              child: Text('Sacudida detectada. Actualizando solicitudes...'),
            ),
          ],
        ),
        duration: Duration(seconds: 2),
      ),
    );

    // ISSUE #40: Intentar recuperar la conexión y
    // actualizar solicitudes y categorías.
    provider.reintentarListado();
  }

  void _sincronizarDetector() {
    if (!mounted || _shakeProvider == null) return;

    if (_shakeProvider!.activado) {
      _shakeDetector.iniciar();
    } else {
      _shakeDetector.detener();
    }
  }

  void _abrirDetalle(int solicitudId, {required bool esPantallaAncha}) {
    if (esPantallaAncha) {
      setState(() {
        _solicitudSeleccionadaId = solicitudId;
      });
      return;
    }

    Navigator.pushNamed(
      context,
      AppRoutes.detalle,
      arguments: solicitudId,
    );
  }

  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<AuthProvider>().usuario;

    return ContenedorAdaptable(
      mostrarNavegacionPrincipal: true,
      indiceSeleccionado: 1,
      anchoMaximo: Breakpoints.anchoMaximoContenido,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        centerTitle: false,
        title: Row(
          children: [
            const Expanded(
              child: Text(
                'Solicitudes',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Consumer<SolicitudProvider>(
              builder: (context, provider, child) {
                return IconButton(
                  tooltip: 'Actualizar',
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  iconSize: 20,
                  onPressed: provider.cargandoSolicitudes
                      ? null
                      : provider.reintentarListado,
                  icon: const Icon(Icons.refresh),
                );
              },
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormulario(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva solicitud'),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final esPantallaAncha = constraints.maxWidth >= _umbralPantallaAncha;

          return Consumer<SolicitudProvider>(
            builder: (context, provider, child) {
              final panelListado = _construirPanelListado(
                provider: provider,
                usuario: usuario,
                esPantallaAncha: esPantallaAncha,
              );

              if (!esPantallaAncha) {
                return panelListado;
              }

              final existeSeleccionada =
                  _solicitudSeleccionadaId != null &&
                  provider.solicitudes.any(
                    (s) => s.id == _solicitudSeleccionadaId,
                  );

              final idActivo = existeSeleccionada
                  ? _solicitudSeleccionadaId
                  : (provider.solicitudes.isNotEmpty
                        ? provider.solicitudes.first.id
                        : null);

              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 420,
                    child: panelListado,
                  ),
                  const VerticalDivider(width: 1, thickness: 1),
                  Expanded(
                    child: _construirPanelDetalleLateral(idActivo),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _construirPanelListado({
    required SolicitudProvider provider,
    required Usuario? usuario,
    required bool esPantallaAncha,
  }) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // ISSUE #40: Permitir desplazamiento
          // de los filtros y avisos.
          Flexible(
            flex: 2,
            child: SingleChildScrollView(
              child: Column(
                children: [
                  _construirAvisos(provider),
                  _construirBusqueda(provider),
                  const SizedBox(height: 12),
                  _construirFiltros(provider),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),

          Expanded(
            flex: 3,
            child: _construirContenido(
              provider,
              usuario,
              esPantallaAncha: esPantallaAncha,
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirPanelDetalleLateral(int? solicitudId) {
    if (solicitudId == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.article_outlined,
                size: 56,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              const Text(
                'Selecciona una solicitud',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              const Text(
                'Elige un elemento del listado para consultar su detalle, evidencias e historial.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return KeyedSubtree(
      key: ValueKey('detalle-lateral-$solicitudId'),
      child: DetalleScreen(
        solicitudIdInicial: solicitudId,
        embebidoEnVistaDividida: true,
      ),
    );
  }

  // ISSUE #40: Mostrar avisos independientes para
  // solicitudes y categorías.
  Widget _construirAvisos(SolicitudProvider provider) {
    return Column(
      children: [
        if (provider.estadoListado.sinConexion)
          _construirAvisoSinConexion(
            recurso: 'Solicitudes',
            estado: provider.estadoListado,
            cargando: provider.cargandoSolicitudes,
            reintentar: provider.reintentarListado,
          ),

        if (provider.estadoCategorias.sinConexion)
          _construirAvisoSinConexion(
            recurso: 'Categorías',
            estado: provider.estadoCategorias,
            cargando: provider.cargandoCategorias,
            reintentar: provider.cargarCategorias,
          ),

        // Los errores del servidor y autorización
        // deben mostrarse como errores, no como caché.
        if (provider.errorCategorias != null &&
            !provider.estadoCategorias.sinConexion)
          _construirAvisoErrorCategorias(provider),
      ],
    );
  }

  // ISSUE #40: Aviso de modo sin conexión.
  Widget _construirAvisoSinConexion({
    required String recurso,
    required EstadoConsulta estado,
    required bool cargando,
    required VoidCallback reintentar,
  }) {
    final colores = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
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
                color: colores.onTertiaryContainer,
                size: 22,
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
              '${_formatearFecha(estado.fechaActualizacion!)}',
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

  // ISSUE #40: Mostrar errores de categorías que
  // no corresponden a problemas de conectividad.
  Widget _construirAvisoErrorCategorias(SolicitudProvider provider) {
    final colores = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colores.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.error_outline, color: colores.onErrorContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No se pudieron cargar las categorías.',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colores.onErrorContainer,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 6),

          Text(
            provider.errorCategorias!,
            style: TextStyle(color: colores.onErrorContainer),
          ),

          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: provider.cargandoCategorias
                  ? null
                  : provider.cargarCategorias,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar categorías'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirFormulario([Solicitud? solicitud]) async {
    final guardada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FormularioScreen(
          solicitudInicial: solicitud,
          volverAlListado: true,
        ),
      ),
    );

    if (!mounted || guardada != true) return;

    // El formulario guarda mediante el mismo provider
    // que observa este listado.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          solicitud == null
              ? 'Solicitud registrada correctamente.'
              : 'Solicitud actualizada correctamente.',
        ),
      ),
    );
  }

  Widget _construirBusqueda(SolicitudProvider provider) {
    return TextField(
      controller: _busquedaController,
      onChanged: provider.cambiarBusqueda,
      decoration: InputDecoration(
        hintText: 'Buscar solicitudes...',
        prefixIcon: const Icon(Icons.search),
        suffixIcon: _busquedaController.text.isNotEmpty
            ? IconButton(
                icon: const Icon(Icons.clear),
                onPressed: () {
                  _busquedaController.clear();
                  provider.cambiarBusqueda('');
                },
              )
            : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _construirFiltros(SolicitudProvider provider) {
    // ISSUE #40: Evitar que el filtro seleccionado
    // produzca un error cuando las categorías no
    // estén disponibles en la API ni en la caché.
    final categoriaSeleccionada =
        provider.categorias.any(
          (categoria) => categoria.id == provider.categoriaFiltro,
        )
        ? provider.categoriaFiltro
        : null;

    return Column(
      children: [
        DropdownButtonFormField<String?>(
          key: ValueKey(
            'estado_${provider.estadoFiltro}_${provider.canceladaFiltro}',
          ),
          initialValue: provider.canceladaFiltro == true
              ? 'cancelada'
              : provider.estadoFiltro,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Estado',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          items: const [
            DropdownMenuItem<String?>(
              value: null,
              child: Text('Todos los estados'),
            ),
            DropdownMenuItem<String?>(
              value: 'solicitada',
              child: Text('Solicitada'),
            ),
            DropdownMenuItem<String?>(
              value: 'aceptada',
              child: Text('Aceptada'),
            ),
            DropdownMenuItem<String?>(
              value: 'en_recoleccion',
              child: Text('En recolección'),
            ),
            DropdownMenuItem<String?>(
              value: 'finalizada',
              child: Text('Finalizada'),
            ),
            DropdownMenuItem<String?>(
              value: 'cancelada',
              child: Text('Cancelada'),
            ),
          ],
          onChanged: provider.cambiarEstadoFiltro,
        ),

        const SizedBox(height: 10),

        DropdownButtonFormField<int?>(
          key: ValueKey('categoria_$categoriaSeleccionada'),
          initialValue: categoriaSeleccionada,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: 'Categoría',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          items: [
            const DropdownMenuItem<int?>(
              value: null,
              child: Text('Todas las categorías'),
            ),

            ...provider.categorias.map(
              (categoria) => DropdownMenuItem<int?>(
                value: categoria.id,
                child: Text(categoria.nombre, overflow: TextOverflow.ellipsis),
              ),
            ),
          ],
          onChanged: provider.cambiarCategoriaFiltro,
        ),

        // Informar si el filtro sigue activo pero
        // su categoría no está disponible.
        if (provider.categoriaFiltro != null && categoriaSeleccionada == null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'La categoría seleccionada no está disponible. '
              'Puedes limpiar los filtros.',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),

        const SizedBox(height: 8),

        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () {
              _busquedaController.clear();
              provider.limpiarFiltros();
            },
            icon: const Icon(Icons.filter_alt_off),
            label: const Text('Limpiar filtros'),
          ),
        ),
      ],
    );
  }

  Widget _construirContenido(
    SolicitudProvider provider,
    Usuario? usuario, {
    required bool esPantallaAncha,
  }) {
    if (provider.cargandoSolicitudes && provider.solicitudes.isEmpty) {
      return const IndicadorCargaAnimado(mensaje: 'Cargando solicitudes...');
    }

    // ISSUE #40: No confundir una consulta fallida
    // sin caché con un listado vacío válido.
    if (provider.estadoListado.sinDatosEnCache) {
      return _construirSinDatosEnCache(provider);
    }

    // ISSUE #40: Mostrar errores de consulta cuando no
    // existen solicitudes disponibles.
    //
    // Un error al crear o editar una solicitud no debe
    // ocultar el listado previamente consultado.
    if (provider.errorSolicitudes != null && provider.solicitudes.isEmpty) {
      return _construirError(provider);
    }

    if (provider.solicitudes.isEmpty) {
      return RefreshIndicator(
        onRefresh: provider.reintentarListado,
        child: LayoutBuilder(
          builder: (context, constraints) {
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: _construirVacio(),
                ),
              ],
            );
          },
        ),
      );
    }

    return RefreshIndicator(
      // ISSUE #40: Actualizar ambos recursos al
      // deslizar hacia abajo.
      onRefresh: provider.reintentarListado,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: provider.solicitudes.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final solicitud = provider.solicitudes[index];

          return AparicionEscalonada(
            index: index,
            child: _construirTarjeta(
              solicitud,
              provider,
              usuario,
              esPantallaAncha: esPantallaAncha,
            ),
          );
        },
      ),
    );
  }

  // ISSUE #40: Estado específico cuando no existe
  // información previamente almacenada.
  Widget _construirSinDatosEnCache(SolicitudProvider provider) {
    final colores = Theme.of(context).colorScheme;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_outlined, size: 56, color: colores.primary),

            const SizedBox(height: 12),

            const Text(
              'Sin información almacenada',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 8),

            const Text(
              'No hay conexión con el servidor y no existen '
              'solicitudes almacenadas para los filtros actuales.',
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 16),

            ElevatedButton.icon(
              onPressed: provider.cargandoSolicitudes
                  ? null
                  : provider.reintentarListado,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirError(SolicitudProvider provider) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 48),

            const SizedBox(height: 12),

            const Text(
              'No se pudieron cargar las solicitudes.',
              textAlign: TextAlign.center,
            ),

            const SizedBox(height: 8),

            Text(provider.errorSolicitudes!, textAlign: TextAlign.center),

            const SizedBox(height: 16),

            ElevatedButton.icon(
              onPressed: provider.cargandoSolicitudes
                  ? null
                  : provider.reintentarListado,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirVacio() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inbox_outlined,
            size: 64,
            color: Theme.of(context).colorScheme.primary,
          ),

          const SizedBox(height: 16),

          const Text(
            'No hay solicitudes',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),

          const SizedBox(height: 8),

          const Text(
            'No se encontraron solicitudes con los filtros actuales.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  bool _puedeCancelarSolicitud(
    Solicitud solicitud,
    Usuario? usuario,
    SolicitudProvider provider,
  ) {
    return usuario != null &&
        usuario.rol == RolUsuario.usuario &&
        solicitud.usuarioId == usuario.id &&
        solicitud.estado == EstadoSolicitud.solicitada &&
        !solicitud.cancelada &&
        !provider.cancelando &&
        !provider.escribiendo;
  }

  // ISSUE #41: Mostrar avisos de escritura desde el listado.
  void _mostrarAvisoEscritura(String mensaje) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  // ISSUE #41: Comprobar la conexión antes de cancelar.
  bool _verificarConexionEscritura() {
    final conectividad = context.read<ConectividadService?>();

    final aviso = conectividad?.avisoEscritura;

    if (aviso != null) {
      _mostrarAvisoEscritura(aviso);
      return false;
    }

    return true;
  }

  // ISSUE #41: Comprobar una cancelación incierta
  // sin repetir automáticamente la operación.
  Future<bool> _revisarCancelacionIncierta(
    int solicitudId,
    SolicitudProvider provider,
  ) async {
    if (!mounted || provider.escribiendo) {
      return false;
    }

    if (!_verificarConexionEscritura()) {
      return false;
    }

    try {
      final solicitud = await provider.consultarCancelacionIncierta(
        solicitudId,
      );

      if (!mounted) return false;

      final usuario = context.read<AuthProvider>().usuario;

      if (usuario == null ||
          usuario.rol != RolUsuario.usuario ||
          solicitud.usuarioId != usuario.id) {
        _mostrarAvisoEscritura(
          'No tienes permiso para realizar esta operación.',
        );

        return false;
      }

      // CASO 1: La cancelación ya está registrada.
      if (solicitud.cancelada) {
        final resuelta = provider.resolverCancelacionIncierta(
          solicitudId,
          confirmadoPorUsuario: true,
        );

        if (!resuelta) {
          _mostrarAvisoEscritura(
            'No se pudo completar la comprobación. '
            'Intenta nuevamente.',
          );

          return false;
        }

        await provider.reintentarListado();

        if (!mounted) return false;

        _mostrarAvisoEscritura(
          'El servidor confirmó que la solicitud está '
          'cancelada. No se realizó otro envío.',
        );

        return true;
      }

      // CASO 2: La solicitud cambió de estado.
      if (solicitud.estado != EstadoSolicitud.solicitada) {
        provider.resolverCancelacionIncierta(
          solicitudId,
          confirmadoPorUsuario: true,
        );

        await provider.reintentarListado();

        if (!mounted) return false;

        _mostrarAvisoEscritura(
          'La solicitud cambió de estado y ya no '
          'puede cancelarse.',
        );

        return false;
      }

      // CASO 3: La solicitud continúa activa.
      final autorizado = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Comprobar cancelación'),
          content: Text(
            'La solicitud #$solicitudId continúa activa '
            'según la consulta al servidor.\n\n'
            'Esto no garantiza que el envío anterior '
            'haya terminado.\n\n'
            '¿Deseas autorizar un nuevo intento de '
            'cancelación?',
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

      if (!mounted || autorizado != true) {
        return false;
      }

      if (!_verificarConexionEscritura()) {
        return false;
      }

      final usuarioActual = context.read<AuthProvider>().usuario;

      if (usuarioActual == null ||
          usuarioActual.id != solicitud.usuarioId ||
          usuarioActual.rol != RolUsuario.usuario) {
        return false;
      }

      final resuelta = provider.resolverCancelacionIncierta(
        solicitudId,
        confirmadoPorUsuario: true,
      );

      if (!resuelta) {
        _mostrarAvisoEscritura(
          'No se pudo autorizar el reintento. '
          'Comprueba nuevamente la conexión.',
        );

        return false;
      }

      await provider.reintentarListado();

      if (!mounted) return false;

      _mostrarAvisoEscritura(
        'Se autorizó un nuevo intento. '
        'Selecciona nuevamente Cancelar solicitud '
        'para realizar la operación.',
      );

      // No ejecutar otro PATCH automáticamente.
      return false;
    } on ApiException catch (error) {
      if (!mounted) return false;

      _mostrarAvisoEscritura(error.message);

      return false;
    } catch (_) {
      if (!mounted) return false;

      _mostrarAvisoEscritura(
        'No se pudo comprobar la cancelación '
        'con el servidor.',
      );

      return false;
    }
  }

  // ISSUE #41: Proteger la cancelación desde las tarjetas.
  Future<bool> _confirmarCancelacionTarjeta(
    Solicitud solicitud,
    SolicitudProvider provider,
  ) async {
    if (!mounted) return false;

    final usuario = context.read<AuthProvider>().usuario;

    if (!_puedeCancelarSolicitud(solicitud, usuario, provider)) {
      return false;
    }

    // Verificar la conexión antes de mostrar el diálogo.
    if (!_verificarConexionEscritura()) {
      return false;
    }

    // ISSUE #41: Resolver una cancelación anterior
    // antes de permitir un nuevo envío.
    if (provider.cancelacionIncierta(solicitud.id)) {
      return await _revisarCancelacionIncierta(
        solicitud.id,
        provider,
      );
    }

    // Evitar cancelar utilizando información desactualizada.
    if (provider.listadoDesdeCache) {
      _mostrarAvisoEscritura(
        'Actualiza el listado antes de cancelar la solicitud.',
      );

      return false;
    }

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

    if (confirmar != true || !mounted) return false;

    // La conexión pudo perderse durante la confirmación.
    if (!_verificarConexionEscritura()) {
      return false;
    }

    final usuarioActual = context.read<AuthProvider>().usuario;

    // Buscar la versión actual de la solicitud en el provider.
    Solicitud? solicitudActual;

    for (final item in provider.solicitudes) {
      if (item.id == solicitud.id) {
        solicitudActual = item;
        break;
      }
    }

    // Comprobar nuevamente las condiciones de cancelación.
    if (solicitudActual == null ||
        !_puedeCancelarSolicitud(solicitudActual, usuarioActual, provider)) {
      _mostrarAvisoEscritura(
        'La solicitud ya no se encuentra disponible '
        'para cancelación.',
      );

      return false;
    }

    if (provider.listadoDesdeCache ||
        provider.cargandoSolicitudes ||
        provider.errorSolicitudes != null) {
      _mostrarAvisoEscritura(
        'Actualiza el listado antes de cancelar la solicitud.',
      );

      return false;
    }

    // Ejecutar la operación una sola vez.
    final resultado = await provider.cancelarSolicitud(solicitudActual.id);

    if (!mounted) return false;

    // Mostrar éxito únicamente cuando la operación fue confirmada.
    _mostrarAvisoEscritura(
      resultado
          ? 'Solicitud cancelada correctamente.'
          : provider.errorEscritura?.message ??
                provider.errorCancelacion ??
                'No se pudo cancelar la solicitud.',
    );

    return resultado;
  }

  Future<void> _mostrarAccionesSolicitud(
    Solicitud solicitud,
    SolicitudProvider provider,
    Usuario? usuario, {
    required bool esPantallaAncha,
  }) async {
    final puedeCancelar = _puedeCancelarSolicitud(solicitud, usuario, provider);

    final accion = await showModalBottomSheet<String>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('Ver detalle'),
              onTap: () => Navigator.pop(sheetContext, 'detalle'),
            ),
            if (puedeEditarSolicitud(solicitud, usuario))
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Editar'),
                onTap: () => Navigator.pop(sheetContext, 'editar'),
              ),
            if (puedeCancelar)
              ListTile(
                leading: const Icon(Icons.cancel_outlined, color: Colors.red),
                title: const Text(
                  'Cancelar solicitud',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: () => Navigator.pop(sheetContext, 'cancelar'),
              ),
          ],
        ),
      ),
    );

    if (!mounted) return;

    switch (accion) {
      case 'detalle':
        _abrirDetalle(solicitud.id, esPantallaAncha: esPantallaAncha);
        break;
      case 'editar':
        _abrirFormulario(solicitud);
        break;
      case 'cancelar':
        await _confirmarCancelacionTarjeta(solicitud, provider);
        break;
    }
  }

  bool puedeEditarSolicitud(Solicitud solicitud, Usuario? usuario) {
    return usuario != null &&
        usuario.rol == RolUsuario.usuario &&
        solicitud.usuarioId == usuario.id &&
        solicitud.estado == EstadoSolicitud.solicitada &&
        !solicitud.cancelada;
  }

  Widget _construirTarjeta(
    Solicitud solicitud,
    SolicitudProvider provider,
    Usuario? usuario, {
    required bool esPantallaAncha,
  }) {
    final puedeEditar = puedeEditarSolicitud(solicitud, usuario);
    final puedeCancelar = _puedeCancelarSolicitud(solicitud, usuario, provider);
    final estaSeleccionada =
        esPantallaAncha && _solicitudSeleccionadaId == solicitud.id;

    final cancelacionIncierta = provider.cancelacionIncierta(solicitud.id);

    final conectividad = context.watch<ConectividadService?>();

    final esWebOEscritorio =
        kIsWeb ||
        Theme.of(context).platform == TargetPlatform.windows ||
        Theme.of(context).platform == TargetPlatform.linux ||
        Theme.of(context).platform == TargetPlatform.macOS;

    final categoria = provider.categorias.where(
      (c) => c.id == solicitud.categoriaId,
    );

    final nombreCategoria = categoria.isNotEmpty
        ? categoria.first.nombre
        : 'Categoría #${solicitud.categoriaId}';

    final colores = Theme.of(context).colorScheme;

    return Dismissible(
      key: ValueKey('solicitud-${solicitud.id}'),
      direction: puedeCancelar
          ? DismissDirection.endToStart
          : DismissDirection.none,
      confirmDismiss: (_) async {
        await _confirmarCancelacionTarjeta(
          solicitud,
          provider,
        );

        // El provider se encarga de actualizar el listado.
        // No eliminar la tarjeta mediante el gesto.
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(12),
        ),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.delete_outline, color: Colors.white, size: 30),
            SizedBox(height: 4),
            Text(
              'Cancelar',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
      child: Card(
        elevation: estaSeleccionada ? 2 : 1,
        clipBehavior: Clip.antiAlias,
        color: estaSeleccionada ? colores.primaryContainer.withAlpha(65) : null,
        shape: estaSeleccionada
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colores.primary, width: 1.5),
              )
            : null,
        child: InkWell(
          onLongPress: () => _mostrarAccionesSolicitud(
            solicitud,
            provider,
            usuario,
            esPantallaAncha: esPantallaAncha,
          ),
          onTap: () => _abrirDetalle(solicitud.id, esPantallaAncha: esPantallaAncha),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Solicitud #${solicitud.id}',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                    ),
                    _construirEstado(solicitud),
                  ],
                ),

                // ISSUE #41: Mostrar cancelaciones sin confirmar.
                if (cancelacionIncierta) ...[
                  const SizedBox(height: 10),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Cancelación sin confirmar',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Theme.of(context)
                                .colorScheme
                                .onErrorContainer,
                          ),
                        ),

                        const SizedBox(height: 6),

                        const Text(
                          'Comprueba el estado de la solicitud '
                          'antes de intentar cancelarla nuevamente.',
                        ),

                        const SizedBox(height: 8),

                        TextButton.icon(
                          onPressed: provider.escribiendo ||
                                  provider.cancelando ||
                                  conectividad?.avisoEscritura != null
                              ? null
                              : () async {
                                  await _revisarCancelacionIncierta(
                                    solicitud.id,
                                    provider,
                                  );
                                },
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('Comprobar cancelación'),
                        ),
                      ],
                    ),
                  ),
                ],

                // ISSUE #40: Identificar también en
                // cada tarjeta los datos almacenados.
                if (provider.estadoListado.desdeCache) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.storage_outlined,
                        size: 16,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Información almacenada',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 12),

                Text(
                  nombreCategoria,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 6),

                Text(
                  solicitud.descripcion,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),

                const SizedBox(height: 12),

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on_outlined, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        solicitud.direccion,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (solicitud.fechaCreacion != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.calendar_today, size: 16),
                      const SizedBox(width: 6),
                      Text(_formatearFecha(solicitud.fechaCreacion!)),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      if (puedeEditar)
                        TextButton.icon(
                          onPressed: () => _abrirFormulario(solicitud),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Editar'),
                        ),
                      TextButton.icon(
                        onPressed: () => _abrirDetalle(
                          solicitud.id,
                          esPantallaAncha: esPantallaAncha,
                        ),
                        icon: const Icon(Icons.visibility_outlined),
                        label: const Text('Ver detalle'),
                      ),

                      if (esWebOEscritorio)
                        PopupMenuButton<String>(
                          tooltip: 'Más acciones',
                          icon: const Icon(Icons.more_vert),
                          onSelected: (accion) async {
                            switch (accion) {
                              case 'detalle':
                                _abrirDetalle(
                                  solicitud.id,
                                  esPantallaAncha: esPantallaAncha,
                                );
                                break;

                              case 'editar':
                                _abrirFormulario(solicitud);
                                break;

                              case 'cancelar':
                                await _confirmarCancelacionTarjeta(
                                  solicitud,
                                  provider,
                                );
                                break;
                            }
                          },
                          itemBuilder: (context) => [
                            const PopupMenuItem(
                              value: 'detalle',
                              child: Text('Ver detalle'),
                            ),
                            if (puedeEditar)
                              const PopupMenuItem(
                                value: 'editar',
                                child: Text('Editar'),
                              ),
                            if (puedeCancelar)
                              const PopupMenuItem(
                                value: 'cancelar',
                                child: Text(
                                  'Cancelar solicitud',
                                  style: TextStyle(color: Colors.red),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirEstado(Solicitud solicitud) {
    final color = _colorEstado(solicitud);

    final texto = solicitud.cancelada
        ? 'Cancelada'
        : solicitud.estado.etiquetaVisible;

    return EtiquetaEstadoAnimada(
      texto: texto,
      color: color,
    );
  }

  Color _colorEstado(Solicitud solicitud) {
    if (solicitud.cancelada) {
      return Colors.red;
    }

    switch (solicitud.estado) {
      case EstadoSolicitud.solicitada:
        return Colors.orange;

      case EstadoSolicitud.aceptada:
        return Colors.blue;

      case EstadoSolicitud.enRecoleccion:
        return Colors.purple;

      case EstadoSolicitud.finalizada:
        return Colors.green;
    }
  }

  String _formatearFecha(DateTime fecha) {
    final fechaLocal = fecha.toLocal();

    final dia = fechaLocal.day.toString().padLeft(2, '0');

    final mes = fechaLocal.month.toString().padLeft(2, '0');

    final anio = fechaLocal.year;

    final hora = fechaLocal.hour.toString().padLeft(2, '0');

    final minuto = fechaLocal.minute.toString().padLeft(2, '0');

    return '$dia/$mes/$anio $hora:$minuto';
  }
}