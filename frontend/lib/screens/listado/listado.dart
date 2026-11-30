import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/app_routes.dart';
import '../../models/solicitud.dart';
import '../../models/enums.dart';
import '../../models/usuario.dart';
import '../../providers/auth_provider.dart';
import '../../providers/solicitud_provider.dart';
import '../formulario/formulario.dart';
import '../../providers/shake_provider.dart';
import '../../services/shake_detector.dart';

class ListadoScreen extends StatefulWidget {
  const ListadoScreen({super.key});

  @override
  State<ListadoScreen> createState() => _ListadoScreenState();
}

class _ListadoScreenState extends State<ListadoScreen> {
  final TextEditingController _busquedaController = TextEditingController();

  late final ShakeDetector _shakeDetector;
  ShakeProvider? _shakeProvider;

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
      } else {
        await solicitudProvider.cargarSolicitudes();
      }

      solicitudProvider.cargarCategorias();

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

    provider.cargarSolicitudes();
  }

  void _sincronizarDetector() {
    if (!mounted || _shakeProvider == null) return;

    if (_shakeProvider!.activado) {
      _shakeDetector.iniciar();
    } else {
      _shakeDetector.detener();
    }
  }
  @override
  Widget build(BuildContext context) {
    final usuario = context.watch<AuthProvider>().usuario;
    return Scaffold(
      appBar: AppBar(title: const Text('Solicitudes'), centerTitle: false),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirFormulario(),
        icon: const Icon(Icons.add),
        label: const Text('Nueva solicitud'),
      ),
      body: Consumer<SolicitudProvider>(
        builder: (context, provider, child) {
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _construirBusqueda(provider),
                    const SizedBox(height: 12),
                    _construirFiltros(provider),
                    const SizedBox(height: 16),
                    Expanded(child: _construirContenido(provider, usuario)),
                  ],
                ),
              ),
            ),
          );
        },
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

    // El formulario guarda mediante el mismo provider que observa este listado.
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
    return Column(
      children: [
        DropdownButtonFormField<String?>(
          initialValue: provider.estadoFiltro,
          decoration: InputDecoration(
            labelText: 'Estado',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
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
          ],
          onChanged: provider.cambiarEstadoFiltro,
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<int?>(
          initialValue: provider.categoriaFiltro,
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
                child: Text(categoria.nombre),
              ),
            ),
          ],
          onChanged: provider.cambiarCategoriaFiltro,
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

  Widget _construirContenido(SolicitudProvider provider, Usuario? usuario) {
    if (provider.cargandoSolicitudes && provider.solicitudes.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (provider.errorSolicitudes != null && provider.solicitudes.isEmpty) {
      return _construirError(provider);
    }

    if (provider.solicitudes.isEmpty) {
      return _construirVacio();
    }

    return RefreshIndicator(
      onRefresh: provider.cargarSolicitudes,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: provider.solicitudes.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final solicitud = provider.solicitudes[index];

          return _construirTarjeta(solicitud, provider, usuario);
        },
      ),
    );
  }

  Widget _construirError(SolicitudProvider provider) {
    return Center(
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
            onPressed: provider.cargarSolicitudes,
            icon: const Icon(Icons.refresh),
            label: const Text('Reintentar'),
          ),
        ],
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

  Widget _construirTarjeta(
    Solicitud solicitud,
    SolicitudProvider provider,
    Usuario? usuario,
  ) {
    final puedeEditar =
        usuario != null &&
        usuario.rol == RolUsuario.usuario &&
        solicitud.usuarioId == usuario.id &&
        solicitud.estado == EstadoSolicitud.solicitada &&
        !solicitud.cancelada;
    final categoria = provider.categorias.where(
      (c) => c.id == solicitud.categoriaId,
    );

    final nombreCategoria = categoria.isNotEmpty
        ? categoria.first.nombre
        : 'Categoría';

    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.pushNamed(
            context,
            AppRoutes.detalle,
            arguments: solicitud.id,
          );
        },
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
                      onPressed: () {
                        Navigator.pushNamed(
                          context,
                          AppRoutes.detalle,
                          arguments: solicitud.id,
                        );
                      },
                      icon: const Icon(Icons.visibility_outlined),
                      label: const Text('Ver detalle'),
                    ),
                  ],
                ),
              ),
            ],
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        texto,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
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
