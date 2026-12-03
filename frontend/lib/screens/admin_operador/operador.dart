import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/breakpoints.dart';
import '../../models/categoria.dart';
import '../../models/enums.dart';
import '../../models/historial.dart';
import '../../models/solicitud.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/conectividad_service.dart';
import '../../services/operador.dart';
import '../../widgets/animaciones_base.dart';
import '../../widgets/contenedor_adaptable.dart';
import '../../widgets/indicadores_animados.dart';

class AdminOperadorScreen extends StatelessWidget {
  const AdminOperadorScreen({super.key, this.servicio});

  final OperadorService? servicio;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final usuario = auth.usuario;

    if (auth.isInitializing || usuario?.rol != RolUsuario.operador) {
      return Scaffold(
        appBar: AppBar(title: const Text('Administración de Operador')),
        body: Center(
          child: auth.isInitializing
              ? const IndicadorCargaAnimado(mensaje: 'Verificando sesión...')
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    usuario == null
                        ? 'Inicia sesión para acceder al panel.'
                        : 'Esta sección está disponible únicamente '
                              'para cuentas con rol de operador.',
                    textAlign: TextAlign.center,
                  ),
                ),
        ),
      );
    }

    return _PanelOperador(key: ValueKey(usuario!.id), servicio: servicio);
  }
}

class _PanelOperador extends StatefulWidget {
  const _PanelOperador({super.key, required this.servicio});

  final OperadorService? servicio;

  @override
  State<_PanelOperador> createState() => _PanelOperadorState();
}

typedef _ConsultaSolicitudes = ({
  String busqueda,
  EstadoSolicitud? estado,
  int? categoriaId,
  bool? cancelada,
});

// ISSUE #40: Estado independiente de cada consulta.
class _EstadoConsultaOperador {
  bool desdeCache = false;
  bool sinConexion = false;
  bool sinDatosEnCache = false;
  DateTime? fechaActualizacion;

  void actualizar<T>(ResultadoConsulta<T> resultado) {
    desdeCache = resultado.desdeCache;
    sinConexion = resultado.desdeCache;
    sinDatosEnCache = false;
    fechaActualizacion = resultado.fechaActualizacion;
  }

  void registrarError(Object error) {
    desdeCache = false;
    fechaActualizacion = null;

    sinConexion = error is ApiException && error.esErrorDeConexion;

    sinDatosEnCache = error is ApiException && error.sinDatosEnCache;
  }

  void limpiar() {
    desdeCache = false;
    sinConexion = false;
    sinDatosEnCache = false;
    fechaActualizacion = null;
  }
}

class _PanelOperadorState extends State<_PanelOperador> {
  late final _operadorService = widget.servicio ?? OperadorService();

  final TextEditingController _busquedaCtrl = TextEditingController();

  final ValueNotifier<bool> _tieneBusquedaNotifier = ValueNotifier<bool>(false);

  List<Categoria> _categorias = [];
  List<Solicitud> _solicitudes = [];
  List<Historial> _historialSeleccionado = [];

  Solicitud? _solicitudSeleccionada;

  EstadoSolicitud? _filtroEstado;
  int? _filtroCategoria;
  bool? _filtroCancelada;

  bool _cargando = false;
  bool _cargandoCategorias = false;
  bool _guardandoCategoria = false;
  int? _categoriaEditandoId;
  final TextEditingController _nombreCategoriaCtrl = TextEditingController();
  bool _cargandoHistorial = false;
  bool _procesandoAccion = false;

  final _confirmadas = <int, Solicitud>{};
  final _pendientesDeConfirmar = <int>{};
  final _consultandoEstado = <int>{};

  _ConsultaSolicitudes? _consultaMostrada;

  String? _errorMensaje;
  String? _errorHistorial;
  String? _errorCategorias;

  int _peticionSolicitudesSeq = 0;
  int _peticionHistorialSeq = 0;

  // ISSUE #40: Metadatos independientes.
  final _estadoListado = _EstadoConsultaOperador();
  final _estadoCategorias = _EstadoConsultaOperador();
  final _estadoHistorial = _EstadoConsultaOperador();

  // ISSUE #40: Recuperación automática del operador.
  ConectividadService? _conectividadService;

  bool _recuperandoConexion = false;
  int _ultimaRecuperacionConfirmada = 0;

  final _confirmacionesSinConexion = <int>{};
  // ISSUE #41: Conservar las cantidades capturadas
  // cuando una operación de finalización no se completa.
  final _cantidadesPendientes = <int, double>{};

  bool get _modoSinConexion =>
      _estadoListado.sinConexion ||
      _estadoCategorias.sinConexion ||
      _estadoHistorial.sinConexion ||
      _confirmacionesSinConexion.isNotEmpty;

  bool get _consultasPendientes =>
      _cargando ||
      _cargandoCategorias ||
      _cargandoHistorial ||
      _procesandoAccion ||
      _consultandoEstado.isNotEmpty;

  @override
  void initState() {
    super.initState();

    _busquedaCtrl.addListener(_onBusquedaChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      // ISSUE #40: Obtener el servicio centralizado.
      // Es opcional para mantener compatibles las pruebas
      // que construyen el panel de manera independiente.
      _conectividadService = context.read<ConectividadService?>();

      _ultimaRecuperacionConfirmada =
          _conectividadService?.recuperacionesConfirmadas ?? 0;

      _conectividadService?.addListener(_detectarConexionRecuperada);

      _cargarCategorias();
      _cargarSolicitudes();
    });
  }

  void _onBusquedaChanged() {
    final tieneTexto = _busquedaCtrl.text.isNotEmpty;

    if (_tieneBusquedaNotifier.value != tieneTexto) {
      _tieneBusquedaNotifier.value = tieneTexto;
    }
  }

  @override
  void dispose() {
    _peticionSolicitudesSeq++;
    _peticionHistorialSeq++;

    // ISSUE #40: Eliminar el listener al salir del panel.
    _conectividadService?.removeListener(_detectarConexionRecuperada);

    _conectividadService = null;

    _confirmacionesSinConexion.clear();
    _cantidadesPendientes.clear();

    _busquedaCtrl.removeListener(_onBusquedaChanged);
    _busquedaCtrl.dispose();
    _tieneBusquedaNotifier.dispose();

    _nombreCategoriaCtrl.dispose();

    super.dispose();
  }

  // ISSUE #40: Formatear la fecha almacenada
  // utilizando la hora local del dispositivo.
  String _formatearFecha(DateTime fecha) {
    final local = fecha.toLocal();

    String dos(int valor) => valor.toString().padLeft(2, '0');

    return '${dos(local.day)}/${dos(local.month)}/'
        '${local.year} '
        '${dos(local.hour)}:${dos(local.minute)}:'
        '${dos(local.second)}';
  }

  // ISSUE #40: Aviso reutilizable para consultas sin conexión.
  Widget _avisoSinConexion({
    required String recurso,
    required _EstadoConsultaOperador estado,
    required VoidCallback reintentar,
    required bool cargando,
  }) {
    if (!estado.sinConexion) {
      return const SizedBox.shrink();
    }

    final colores = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colores.tertiaryContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.wifi_off,
                color: colores.onTertiaryContainer,
                size: 20,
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
          const SizedBox(height: 4),
          Text(
            estado.desdeCache
                ? 'Estás visualizando información almacenada.'
                : estado.sinDatosEnCache
                ? 'No existe información almacenada '
                      'para esta consulta.'
                : 'No se pudo conectar con el servidor.',
            style: TextStyle(color: colores.onTertiaryContainer),
          ),
          // ISSUE #41: Informar sobre las restricciones sin conexión.
          if (recurso == 'Solicitudes') ...[
            const SizedBox(height: 6),
            Text(
              'No puedes cambiar el estado de las solicitudes '
              'hasta recuperar la conexión con el servidor.',
              style: TextStyle(
                color: colores.onTertiaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (estado.fechaActualizacion != null)
            Text(
              'Última actualización: '
              '${_formatearFecha(estado.fechaActualizacion!)}',
              style: TextStyle(
                color: colores.onTertiaryContainer,
                fontSize: 12,
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: cargando ? null : reintentar,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Reintentar conexión'),
            ),
          ),
        ],
      ),
    );
  }

  // ISSUE #40: Cargar categorías conservando metadatos.
  Future<void> _cargarCategorias() async {
    if (!mounted || _cargandoCategorias) return;

    setState(() {
      _cargandoCategorias = true;
      _errorCategorias = null;
    });

    try {
      final resultado = await _operadorService.listarCategoriasConMetadatos();

      if (!mounted) return;

      final cats = resultado.datos;

      final categoriaFiltroValida =
          _filtroCategoria == null || cats.any((c) => c.id == _filtroCategoria);

      setState(() {
        _categorias = cats;
        _estadoCategorias.actualizar(resultado);

        if (!categoriaFiltroValida) {
          _filtroCategoria = null;
        }
      });

      if (!categoriaFiltroValida) {
        await _cargarSolicitudes();
      }
    } on ApiException catch (e) {
      if (!mounted) return;

      setState(() {
        _categorias = [];
        _errorCategorias = e.message;
        _estadoCategorias.registrarError(e);
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _categorias = [];
        _errorCategorias = e.toString();
        _estadoCategorias.registrarError(e);
      });
    } finally {
      if (mounted) {
        setState(() => _cargandoCategorias = false);

        // ISSUE #40
        _notificarEstadoConexion();
      }
    }
  }

  // Preparar el formulario para crear una categoría.
  void _prepararNuevaCategoria() {
    setState(() {
      _categoriaEditandoId = null;
      _nombreCategoriaCtrl.clear();
    });
  }

  // Preparar el formulario para editar una categoría.
  void _prepararEdicionCategoria(Categoria categoria) {
    setState(() {
      _categoriaEditandoId = categoria.id;
      _nombreCategoriaCtrl.text = categoria.nombre;
    });
  }

  // Guardar una categoría nueva o actualizar una existente.
  Future<void> _guardarCategoria() async {
    if (_guardandoCategoria) return;

    final nombre = _nombreCategoriaCtrl.text.trim();

    if (nombre.isEmpty || nombre.length > 80) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('El nombre debe tener entre 1 y 80 caracteres.'),
        ),
      );
      return;
    }

    setState(() => _guardandoCategoria = true);

    try {
      if (_categoriaEditandoId == null) {
        await _operadorService.crearCategoria(nombre: nombre);
      } else {
        await _operadorService.actualizarCategoria(
          categoriaId: _categoriaEditandoId!,
          nombre: nombre,
        );
      }

      if (!mounted) return;

      _nombreCategoriaCtrl.clear();

      setState(() => _categoriaEditandoId = null);

      await _cargarCategorias();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Categoría guardada correctamente.')),
      );
    } on ApiException catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo guardar la categoría: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _guardandoCategoria = false);
      }
    }
  }

  void _mostrarSnack(String mensaje) {
    if (!mounted) return;

    final messenger = ScaffoldMessenger.maybeOf(context);

    messenger?.showSnackBar(SnackBar(content: Text(mensaje)));
  }

  // Sección para administrar las categorías.
  Widget _construirAdministracionCategorias(BuildContext context) {
    final editando = _categoriaEditandoId != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Administrar categorías',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  tooltip: 'Nueva categoría',
                  onPressed: _guardandoCategoria
                      ? null
                      : _prepararNuevaCategoria,
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),

            TextField(
              controller: _nombreCategoriaCtrl,
              enabled: !_guardandoCategoria,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: editando
                    ? 'Editar nombre de categoría'
                    : 'Nombre de la nueva categoría',
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.category_outlined),
              ),
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _guardandoCategoria ? null : _guardarCategoria,
                    icon: Icon(editando ? Icons.save : Icons.add),
                    label: Text(editando ? 'Actualizar' : 'Crear categoría'),
                  ),
                ),
                if (editando) ...[
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _guardandoCategoria
                        ? null
                        : _prepararNuevaCategoria,
                    child: const Text('Cancelar'),
                  ),
                ],
              ],
            ),

            const Divider(height: 24),

            const Text(
              'Categorías registradas',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),

            if (_categorias.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No hay categorías registradas.'),
              )
            else
              for (final categoria in _categorias)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.label_outline),
                  title: Text(categoria.nombre),
                  trailing: IconButton(
                    tooltip: 'Editar ${categoria.nombre}',
                    onPressed: _guardandoCategoria
                        ? null
                        : () => _prepararEdicionCategoria(categoria),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ),
          ],
        ),
      ),
    );
  }

  String _nombreCategoria(int categoriaId) {
    for (final cat in _categorias) {
      if (cat.id == categoriaId) {
        return cat.nombre;
      }
    }

    return 'Categoría #$categoriaId';
  }

  _ConsultaSolicitudes get _consultaActual => (
    busqueda: _busquedaCtrl.text.trim(),
    estado: _filtroEstado,
    categoriaId: _filtroCategoria,
    cancelada: _filtroCancelada,
  );

  bool _coincideConFiltros(
    Solicitud solicitud,
    _ConsultaSolicitudes consulta,
  ) =>
      (consulta.estado == null || solicitud.estado == consulta.estado) &&
      (consulta.categoriaId == null ||
          solicitud.categoriaId == consulta.categoriaId) &&
      (consulta.cancelada == null || solicitud.cancelada == consulta.cancelada);

  Solicitud _conservarConfirmacion(Solicitud recibida) {
    final confirmada = _confirmadas[recibida.id];

    if (confirmada == null) return recibida;

    // El contrato solo permite avanzar el estado
    // y la cancelación es irreversible.
    if (recibida.estado.index < confirmada.estado.index ||
        (confirmada.cancelada && !recibida.cancelada) ||
        (recibida.estado == confirmada.estado &&
            recibida.cantidadRecolectada != confirmada.cantidadRecolectada)) {
      return confirmada;
    }

    _confirmadas[recibida.id] = recibida;

    return recibida;
  }

  void _aplicarSolicitudConfirmada(Solicitud actualizada) {
    final confirmada = _conservarConfirmacion(actualizada);

    _confirmadas[confirmada.id] = confirmada;

    final consulta = _consultaMostrada;

    _solicitudes = [
      for (final item in _solicitudes)
        if (item.id != confirmada.id)
          item
        else if (consulta != null && _coincideConFiltros(confirmada, consulta))
          confirmada,
    ];

    if (_solicitudSeleccionada?.id == confirmada.id) {
      _solicitudSeleccionada = confirmada;
    }
  }

  void _limpiarHistorial() {
    _solicitudSeleccionada = null;
    _historialSeleccionado = [];
    _errorHistorial = null;
    _cargandoHistorial = false;
    _estadoHistorial.limpiar();
    _peticionHistorialSeq++;
  }

  // ISSUE #40: Consultar listado con metadatos.
  Future<void> _cargarSolicitudes() async {
    if (!mounted) return;

    final seq = ++_peticionSolicitudesSeq;
    final consulta = _consultaActual;

    setState(() {
      _cargando = true;
      _errorMensaje = null;

      if (_consultaMostrada != consulta) {
        _solicitudes = [];
        _consultaMostrada = null;
        _estadoListado.limpiar();
        _limpiarHistorial();
      }
    });

    try {
      final resultado = await _operadorService
          .listarSolicitudesOperadorConMetadatos(
            busqueda: consulta.busqueda,
            estado: consulta.estado,
            categoriaId: consulta.categoriaId,
            cancelada: consulta.cancelada,
          );

      if (!mounted || seq != _peticionSolicitudesSeq) {
        return;
      }

      setState(() {
        _estadoListado.actualizar(resultado);

        // Los datos almacenados no deben modificar
        // las confirmaciones recibidas del servidor.
        _solicitudes = resultado.datos
            .map(
              (item) => resultado.desdeCache
                  ? (_confirmadas[item.id] ?? item)
                  : _conservarConfirmacion(item),
            )
            .where((item) => _coincideConFiltros(item, consulta))
            .toList();

        _consultaMostrada = consulta;

        final idSeleccionado = _solicitudSeleccionada?.id;

        if (idSeleccionado != null) {
          final coincidencias = _solicitudes.where(
            (item) => item.id == idSeleccionado,
          );

          if (coincidencias.isEmpty) {
            _limpiarHistorial();
          } else {
            _solicitudSeleccionada = coincidencias.first;
          }
        }
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _peticionSolicitudesSeq) {
        return;
      }

      setState(() {
        _errorMensaje = e.message;
        _estadoListado.registrarError(e);

        // No presentar un listado anterior como si
        // correspondiera a una consulta fallida.
        // Solo conservar confirmaciones reales del servidor.
        _solicitudes = e.statusCode == 401 || e.statusCode == 403
            ? []
            : _solicitudes
                  .where((item) => _confirmadas.containsKey(item.id))
                  .map((item) => _confirmadas[item.id]!)
                  .where((item) => _coincideConFiltros(item, consulta))
                  .toList();

        if (_solicitudes.isEmpty) {
          _limpiarHistorial();
        }
      });
    } catch (e) {
      if (!mounted || seq != _peticionSolicitudesSeq) {
        return;
      }

      setState(() {
        _errorMensaje = e.toString();
        _estadoListado.registrarError(e);
        _solicitudes = [];
        _limpiarHistorial();
      });
    } finally {
      if (mounted && seq == _peticionSolicitudesSeq) {
        setState(() => _cargando = false);

        // ISSUE #40
        _notificarEstadoConexion();
      }
    }
  }

  // ISSUE #40: Consultar historial con metadatos.
  Future<void> _seleccionarSolicitud(Solicitud solicitud) async {
    if (!mounted) return;

    final seq = ++_peticionHistorialSeq;

    setState(() {
      _solicitudSeleccionada = solicitud;
      _cargandoHistorial = true;
      _errorHistorial = null;
      _historialSeleccionado = [];
      _estadoHistorial.limpiar();
    });

    try {
      final resultado = await _operadorService
          .obtenerHistorialSolicitudConMetadatos(solicitud.id);

      if (!mounted || seq != _peticionHistorialSeq) {
        return;
      }

      setState(() {
        _historialSeleccionado = resultado.datos;
        _errorHistorial = null;
        _estadoHistorial.actualizar(resultado);
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _peticionHistorialSeq) {
        return;
      }

      setState(() {
        _historialSeleccionado = [];
        _errorHistorial = e.message;
        _estadoHistorial.registrarError(e);
      });
    } catch (e) {
      if (!mounted || seq != _peticionHistorialSeq) {
        return;
      }

      setState(() {
        _historialSeleccionado = [];
        _errorHistorial = e.toString();
        _estadoHistorial.registrarError(e);
      });
    } finally {
      if (mounted && seq == _peticionHistorialSeq) {
        setState(() => _cargandoHistorial = false);

        // ISSUE #40
        _notificarEstadoConexion();
      }
    }
  }

  // ISSUE #40: Reintentar las consultas del panel.
  Future<void> _reintentarConexion() async {
    if (!mounted) return;

    await _cargarCategorias();

    if (!mounted) return;

    await _cargarSolicitudes();

    if (!mounted) return;

    final seleccionada = _solicitudSeleccionada;

    if (seleccionada != null) {
      await _seleccionarSolicitud(seleccionada);
    }
  }

  // ISSUE #40: Notificar al servicio centralizado
  // cuando alguna consulta falle por conectividad.
  void _notificarEstadoConexion() {
    if (!mounted) return;

    if (_modoSinConexion) {
      _conectividadService?.marcarSinConexion();
    }
  }

  // ISSUE #40: Detectar cuando el coordinador
  // haya validado la sesión y recuperado la conexión.
  void _detectarConexionRecuperada() {
    if (!mounted) return;

    final servicio = _conectividadService;

    if (servicio == null) return;

    final recuperaciones = servicio.recuperacionesConfirmadas;

    // Ignorar notificaciones que no correspondan
    // a una recuperación confirmada.
    if (recuperaciones == _ultimaRecuperacionConfirmada) {
      return;
    }

    _ultimaRecuperacionConfirmada = recuperaciones;

    if (!_modoSinConexion) return;

    if (_recuperandoConexion ||
        servicio.requiereRecuperacion ||
        servicio.recuperandoConexion) {
      _notificarEstadoConexion();
      return;
    }

    unawaited(_recuperarConexionOperador());
  }

  // ISSUE #40: Recuperar los recursos afectados
  // sin repetir operaciones de escritura.
  Future<void> _recuperarConexionOperador() async {
    if (!mounted || _recuperandoConexion) return;

    if (_consultasPendientes) {
      _notificarEstadoConexion();
      return;
    }

    setState(() => _recuperandoConexion = true);

    try {
      // Recuperar categorías.
      if (_estadoCategorias.sinConexion) {
        await _cargarCategorias();
      }

      if (!mounted) return;

      // Recuperar listado conservando los filtros.
      if (_estadoListado.sinConexion) {
        await _cargarSolicitudes();
      }

      if (!mounted) return;

      // Recuperar el historial seleccionado.
      final seleccionada = _solicitudSeleccionada;

      if (_estadoHistorial.sinConexion && seleccionada != null) {
        await _seleccionarSolicitud(seleccionada);
      }

      if (!mounted) return;

      // Confirmar cambios cuyo resultado quedó
      // indeterminado por una interrupción de red.
      final pendientes = _confirmacionesSinConexion.toList();

      for (final id in pendientes) {
        if (!mounted) return;

        await _confirmarEstado(id);
      }
    } finally {
      if (mounted) {
        setState(() => _recuperandoConexion = false);

        // Si todavía existen fallos de red,
        // solicitar una nueva comprobación.
        _notificarEstadoConexion();
      }
    }
  }

  EstadoSolicitud? _siguienteEstado(Solicitud s) {
    if (s.cancelada) return null;

    switch (s.estado) {
      case EstadoSolicitud.solicitada:
        return EstadoSolicitud.aceptada;

      case EstadoSolicitud.aceptada:
        return EstadoSolicitud.enRecoleccion;

      case EstadoSolicitud.enRecoleccion:
        return EstadoSolicitud.finalizada;

      case EstadoSolicitud.finalizada:
        return null;
    }
  }

  String _textoAccion(EstadoSolicitud siguiente) {
    switch (siguiente) {
      case EstadoSolicitud.aceptada:
        return 'Aceptar';

      case EstadoSolicitud.enRecoleccion:
        return 'Iniciar recolección';

      case EstadoSolicitud.finalizada:
        return 'Finalizar';

      case EstadoSolicitud.solicitada:
        return 'Solicitada';
    }
  }

  String _etiquetaEstado(EstadoSolicitud estado) {
    switch (estado) {
      case EstadoSolicitud.solicitada:
        return 'Solicitada';

      case EstadoSolicitud.aceptada:
        return 'Aceptada';

      case EstadoSolicitud.enRecoleccion:
        return 'En recolección';

      case EstadoSolicitud.finalizada:
        return 'Finalizada';
    }
  }

  String _etiquetaEstadoSolicitud(Solicitud solicitud) {
    if (solicitud.cancelada) {
      return 'Cancelada';
    }

    return _etiquetaEstado(solicitud.estado);
  }

  String _etiquetaAccionHistorial(AccionHistorial accion) {
    switch (accion) {
      case AccionHistorial.creacion:
        return 'Creación';

      case AccionHistorial.modificacion:
        return 'Modificación';

      case AccionHistorial.cancelacion:
        return 'Cancelación';

      case AccionHistorial.cambioEstado:
        return 'Cambio de estado';
    }
  }

  String? _validarCantidad(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return 'Ingresa la cantidad recolectada en kg.';
    }

    final limpio = raw.trim().replaceAll(',', '.');

    final regexDosDecimales = RegExp(r'^\d+(\.\d{1,2})?$');

    if (!regexDosDecimales.hasMatch(limpio)) {
      return 'Usa un número válido con máximo 2 decimales.';
    }

    final valor = double.tryParse(limpio);

    if (valor == null || !valor.isFinite || valor <= 0) {
      return 'La cantidad debe ser mayor a 0.';
    }

    if (valor > 99999999.99) {
      return 'La cantidad no puede superar 99,999,999.99 kg.';
    }

    return null;
  }

  Future<double?> _mostrarDialogoFinalizar(Solicitud solicitud) {
    return showDialog<double>(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (_) => _DialogoCantidadRecolectada(
        solicitudId: solicitud.id,
        validador: _validarCantidad,
        cantidadInicial: _cantidadesPendientes[solicitud.id],
      ),
    );
  }

  Future<void> _actualizarTrasCambio(int solicitudId) async {
    await _cargarSolicitudes();

    if (!mounted) return;

    final seleccionada = _solicitudSeleccionada;

    if (seleccionada?.id == solicitudId) {
      await _seleccionarSolicitud(seleccionada!);
    }
  }

  // ISSUE #40: Confirmar el estado exclusivamente
  // mediante una respuesta real del servidor.
  Future<void> _confirmarEstado(int solicitudId) async {
    if (!mounted || _consultandoEstado.contains(solicitudId)) {
      return;
    }

    setState(() => _consultandoEstado.add(solicitudId));

    try {
      final actualizada = await _operadorService.obtenerSolicitud(solicitudId);

      if (!mounted) return;

      setState(() {
        _aplicarSolicitudConfirmada(actualizada);

        _pendientesDeConfirmar.remove(solicitudId);

        _confirmacionesSinConexion.remove(solicitudId);

        // ISSUE #41: Eliminar la cantidad pendiente solamente
        // cuando la solicitud ya no pueda finalizarse.
        if (actualizada.estado == EstadoSolicitud.finalizada ||
            actualizada.cancelada) {
          _cantidadesPendientes.remove(solicitudId);
        }
      });

      await _actualizarTrasCambio(solicitudId);
    } on ApiException catch (error) {
      if (!mounted) return;

      setState(() {
        if (error.esErrorDeConexion) {
          _confirmacionesSinConexion.add(solicitudId);
        } else {
          // Los errores HTTP no deben provocar
          // reintentos automáticos indefinidos.
          _confirmacionesSinConexion.remove(solicitudId);
        }
      });

      _mostrarSnack(
        'No se pudo actualizar el estado '
        'de la solicitud: ${error.message}',
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _confirmacionesSinConexion.remove(solicitudId);
      });

      _mostrarSnack(
        'No se pudo actualizar el estado '
        'de la solicitud: $error',
      );
    } finally {
      if (mounted) {
        setState(() {
          _consultandoEstado.remove(solicitudId);
        });

        _notificarEstadoConexion();
      }
    }
  }

  // ISSUE #41: Verificar la conexión antes de realizar escrituras.
  bool _verificarConexionEscritura() {
    final aviso = _conectividadService?.avisoEscritura;

    if (aviso != null) {
      _mostrarSnack(aviso);
      return false;
    }

    return true;
  }

  // ISSUE #41: Proteger los cambios de estado y conservar
  // la cantidad recolectada cuando falle el envío.
  Future<void> _avanzarEstado(Solicitud solicitud) async {
    final siguiente = _siguienteEstado(solicitud);

    if (siguiente == null ||
        _procesandoAccion ||
        _recuperandoConexion ||
        _pendientesDeConfirmar.contains(solicitud.id) ||
        _consultandoEstado.contains(solicitud.id)) {
      return;
    }

    // Verificar la conexión antes de iniciar la operación.
    if (!_verificarConexionEscritura()) {
      return;
    }

    // No permitir cambios sobre información desactualizada.
    if (_estadoListado.sinConexion ||
        _estadoListado.desdeCache ||
        _errorMensaje != null ||
        _cargando) {
      _mostrarSnack(
        'Se requiere actualizar la información '
        'antes de cambiar el estado.',
      );

      return;
    }

    setState(() => _procesandoAccion = true);

    try {
      double? cantidadKg;

      if (siguiente == EstadoSolicitud.finalizada) {
        cantidadKg = await _mostrarDialogoFinalizar(solicitud);

        if (cantidadKg == null || !mounted) return;

        // Conservar la cantidad antes de intentar enviarla.
        _cantidadesPendientes[solicitud.id] = cantidadKg;
      }

      // La conexión pudo perderse durante el diálogo.
      if (!_verificarConexionEscritura()) {
        return;
      }

      if (_estadoListado.sinConexion ||
          _estadoListado.desdeCache ||
          _errorMensaje != null ||
          _cargando) {
        _mostrarSnack('Actualiza la información antes de continuar.');

        return;
      }

      // Comprobar que la solicitud siga disponible.
      Solicitud? solicitudActual;

      for (final item in _solicitudes) {
        if (item.id == solicitud.id) {
          solicitudActual = item;
          break;
        }
      }

      if (solicitudActual == null ||
          solicitudActual.cancelada ||
          _siguienteEstado(solicitudActual) != siguiente) {
        _mostrarSnack(
          'El estado de la solicitud cambió. '
          'Actualiza la información antes de continuar.',
        );

        return;
      }

      final CambioEstadoOperador cambio;

      try {
        cambio = await _operadorService.cambiarEstadoSolicitud(
          solicitudId: solicitud.id,
          nuevoEstado: siguiente,
          cantidadRecolectada: cantidadKg,
        );
      } on ApiException catch (error) {
        if (!mounted) return;

        final codigo = error.statusCode;

        if (codigo == 409) {
          setState(() {
            _pendientesDeConfirmar.add(solicitud.id);
          });

          _mostrarSnack(
            'Error 409: ${error.message}. '
            'Consultando el estado actual.',
          );

          await _confirmarEstado(solicitud.id);
        } else if (error.esErrorDeConexion || error.resultadoIncierto) {
          // No repetir un cambio cuyo resultado
          // todavía no ha sido confirmado.
          setState(() {
            _pendientesDeConfirmar.add(solicitud.id);

            if (error.esErrorDeConexion) {
              _confirmacionesSinConexion.add(solicitud.id);
            }
          });

          _conectividadService?.registrarErrorEscritura(error);

          if (error.esErrorDeConexion) {
            _mostrarSnack(
              'No se pudo confirmar el cambio. '
              'Consulta el estado antes de volver a intentarlo.',
            );
          } else {
            _mostrarSnack(
              '${codigo == null ? '' : 'Error $codigo: '}'
              '${error.message} '
              'Consulta el estado antes de volver a intentarlo.',
            );
          }
        } else {
          _mostrarSnack(
            codigo == null ? error.message : 'Error $codigo: ${error.message}',
          );
        }

        return;
      } catch (error) {
        if (mounted) {
          setState(() {
            _pendientesDeConfirmar.add(solicitud.id);
          });

          _mostrarSnack(
            'No se pudo confirmar el cambio de estado. '
            'Consulta el estado antes de volver a intentarlo.',
          );
        }

        return;
      }

      if (!mounted) return;

      final fila = _solicitudes.firstWhere(
        (item) => item.id == cambio.id,
        orElse: () => _confirmadas[cambio.id] ?? solicitud,
      );

      final datos = fila.toJson()
        ..['estado'] = cambio.estado.toJson()
        ..['cancelada'] = cambio.cancelada
        ..['cantidad_recolectada'] = cambio.cantidadRecolectada;

      setState(() {
        _aplicarSolicitudConfirmada(Solicitud.fromJson(datos));

        // El servidor confirmó la operación.
        _cantidadesPendientes.remove(cambio.id);
      });

      _mostrarSnack('Solicitud #${cambio.id}: ${cambio.mensaje}.');

      await _actualizarTrasCambio(cambio.id);
    } finally {
      if (mounted) {
        setState(() => _procesandoAccion = false);

        _notificarEstadoConexion();
      }
    }
  }

  Widget _construirFiltros(
    BuildContext context,
    int? valorFiltroCategoria,
    bool esCelular,
  ) {
    final dropdownEstado = DropdownButtonFormField<String>(
      key: const ValueKey('filtro_estado_operador'),
      initialValue: _filtroCancelada == true
          ? 'cancelada'
          : _filtroEstado?.toJson() ?? 'todos',
      isExpanded: true,
      decoration: const InputDecoration(
        labelText: 'Estado',
        border: OutlineInputBorder(),
      ),
      items: [
        const DropdownMenuItem(value: 'todos', child: Text('Todos')),
        ...EstadoSolicitud.values.map(
          (est) => DropdownMenuItem(
            value: est.toJson(),
            child: Text(_etiquetaEstado(est)),
          ),
        ),
        const DropdownMenuItem(value: 'cancelada', child: Text('Cancelada')),
      ],
      onChanged: (val) {
        setState(() {
          _filtroEstado = val == null || val == 'todos' || val == 'cancelada'
              ? null
              : EstadoSolicitud.values.firstWhere((est) => est.toJson() == val);

          _filtroCancelada = val == 'cancelada'
              ? true
              : val == 'todos'
              ? null
              : false;
        });

        _cargarSolicitudes();
      },
    );

    final dropdownCategoria = DropdownButtonFormField<int?>(
      key: ValueKey(valorFiltroCategoria),
      initialValue: valorFiltroCategoria,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Categoría',
        border: const OutlineInputBorder(),
        suffixIcon: _cargandoCategorias
            ? const Padding(
                padding: EdgeInsets.all(10),
                child: IndicadorCargaAnimado(compacto: true),
              )
            : null,
      ),
      items: [
        const DropdownMenuItem<int?>(value: null, child: Text('Todas')),
        ..._categorias.map(
          (cat) => DropdownMenuItem<int?>(
            value: cat.id,
            child: Text(cat.nombre, overflow: TextOverflow.ellipsis),
          ),
        ),
      ],
      onChanged: (val) {
        setState(() => _filtroCategoria = val);
        _cargarSolicitudes();
      },
    );

    if (esCelular) {
      return Column(
        children: [
          dropdownEstado,
          const SizedBox(height: 12),
          dropdownCategoria,
        ],
      );
    }

    return Column(
      children: [
        Row(
          children: [
            Expanded(child: dropdownEstado),
            const SizedBox(width: 12),
            Expanded(child: dropdownCategoria),
          ],
        ),
      ],
    );
  }

  Widget _construirAccionSolicitud(Solicitud s, EstadoSolicitud? siguiente) {
    if (_pendientesDeConfirmar.contains(s.id)) {
      return TextButton(
        onPressed: _consultandoEstado.contains(s.id)
            ? null
            : () => _confirmarEstado(s.id),
        child: const Text('Consultar estado'),
      );
    }

    if (siguiente == null) {
      return const SizedBox.shrink();
    }

    return FilledButton(
      onPressed:
          _procesandoAccion ||
              _recuperandoConexion ||
              _estadoListado.sinConexion ||
              _errorMensaje != null
          ? null
          : () => _avanzarEstado(s),
      child: Text(_textoAccion(siguiente)),
    );
  }

  Widget _construirListaSolicitudes(BuildContext context, bool esCelular) {
    if (_cargando) {
      return const IndicadorCargaAnimado(mensaje: 'Cargando solicitudes...');
    }

    if (_solicitudes.isEmpty) {
      return _errorMensaje == null
          ? const Center(child: Text('No hay solicitudes para mostrar.'))
          : const SizedBox.shrink();
    }

    return ListView.separated(
      key: const ValueKey('lista_solicitudes_operador'),
      itemCount: _solicitudes.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final s = _solicitudes[index];
        final siguiente = _siguienteEstado(s);
        final categoriaNombre = _nombreCategoria(s.categoriaId);
        final seleccionada = _solicitudSeleccionada?.id == s.id;
        final accionWidget = _construirAccionSolicitud(s, siguiente);

        return AparicionEscalonada(
          index: index,
          child: Card(
            key: ValueKey('solicitud_${s.id}'),
            color: seleccionada
                ? Theme.of(context).colorScheme.secondaryContainer
                      .withValues(alpha: 0.35)
                : null,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _seleccionarSolicitud(s),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: esCelular
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '#${s.id} · $categoriaNombre '
                            '(${_etiquetaEstadoSolicitud(s)})',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(s.descripcion),
                          Text(s.direccion),
                          if (s.cantidadRecolectada != null)
                            Text('Recolectado: ${s.cantidadRecolectada} kg'),
                          if (accionWidget is! SizedBox) ...[
                            const SizedBox(height: 10),
                            Align(
                              alignment: Alignment.centerRight,
                              child: accionWidget,
                            ),
                          ],
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '#${s.id} · $categoriaNombre '
                                  '(${_etiquetaEstadoSolicitud(s)})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.descripcion,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  s.direccion,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (s.cantidadRecolectada != null)
                                  Text(
                                    'Recolectado: ${s.cantidadRecolectada} kg',
                                  ),
                              ],
                            ),
                          ),
                          if (accionWidget is! SizedBox) ...[
                            const SizedBox(width: 12),
                            accionWidget,
                          ],
                        ],
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _construirPanelHistorial(BuildContext context) {
    final seleccionada = _solicitudSeleccionada;

    if (seleccionada == null) {
      return const SizedBox.shrink();
    }

    // Mantener todo el historial desplazable para evitar
    // desbordamientos en pantallas con poca altura.
    return SingleChildScrollView(
      key: ValueKey('historial_${seleccionada.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Historial de solicitud #${seleccionada.id}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),

          const SizedBox(height: 8),

          // Mostrar el aviso independiente del historial.
          if (_estadoHistorial.sinConexion)
            _avisoSinConexion(
              recurso: 'Historial',
              estado: _estadoHistorial,
              reintentar: () => _seleccionarSolicitud(seleccionada),
              cargando: _cargandoHistorial,
            ),

          // Indicador de carga.
          if (_cargandoHistorial)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: IndicadorCargaAnimado(
                mensaje: 'Cargando historial...',
                compacto: true,
              ),
            )
          // Mostrar errores de consulta.
          else if (_errorHistorial != null) ...[
            if (!_estadoHistorial.sinConexion)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _errorHistorial!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),

                  const SizedBox(height: 6),

                  TextButton.icon(
                    onPressed: () => _seleccionarSolicitud(seleccionada),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Reintentar'),
                  ),
                ],
              ),
          ]
          // Historial sin registros.
          else if (_historialSeleccionado.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: Text('Sin registros en el historial.')),
            )
          // Mostrar los movimientos registrados.
          else
            ..._historialSeleccionado.asMap().entries.map((entry) {
              final idx = entry.key;
              final h = entry.value;

              return AparicionEscalonada(
                index: idx,
                child: ListTile(
                  dense: true,
                  title: Text(_etiquetaAccionHistorial(h.accion)),
                  subtitle: Text(
                    '${h.estadoAnterior != null ? _etiquetaEstado(h.estadoAnterior!) : '—'}'
                    ' → '
                    '${h.estadoNuevo != null ? _etiquetaEstado(h.estadoNuevo!) : '—'}',
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final int? valorFiltroCategoria =
        _filtroCategoria == null ||
            _categorias.any((c) => c.id == _filtroCategoria)
        ? _filtroCategoria
        : null;

    final size = MediaQuery.sizeOf(context);
    final esCelular = Breakpoints.esCelular(size.width);
    final esEscritorio = Breakpoints.esEscritorio(size.width);
    final mostrarLadoALado =
        (esEscritorio || size.width >= 900) && _solicitudSeleccionada != null;

    return ContenedorAdaptable(
      mostrarNavegacionPrincipal: true,
      indiceSeleccionado: 4,
      anchoMaximo: Breakpoints.anchoMaximoContenido,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text(
          'Administración y Seguimiento',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 40, height: 40),
            onPressed: _cargando || _cargandoCategorias
                ? null
                : _reintentarConexion,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(esCelular ? 12 : 16),
        child: Column(
          children: [
            // ISSUE #40: Mantener los avisos y filtros
            // desplazables para evitar que ocupen
            // todo el espacio disponible.
            Flexible(
              flex: 0,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      size.height * (size.width > size.height ? 0.36 : 0.42),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      _avisoSinConexion(
                        recurso: 'Solicitudes',
                        estado: _estadoListado,
                        reintentar: _reintentarConexion,
                        cargando: _cargando,
                      ),

                      _avisoSinConexion(
                        recurso: 'Categorías',
                        estado: _estadoCategorias,
                        reintentar: _cargarCategorias,
                        cargando: _cargandoCategorias,
                      ),

                      const SizedBox(height: 12),
                      _construirAdministracionCategorias(context),
                      const SizedBox(height: 12),

                      if (_errorCategorias != null &&
                          !_estadoCategorias.sinConexion)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(
                            children: [
                              Text(
                                'Error al cargar categorías: '
                                '$_errorCategorias',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              TextButton(
                                onPressed: _cargarCategorias,
                                child: const Text('Reintentar categorías'),
                              ),
                            ],
                          ),
                        ),

                      ValueListenableBuilder<bool>(
                        valueListenable: _tieneBusquedaNotifier,
                        builder: (context, tieneTexto, _) {
                          return TextField(
                            controller: _busquedaCtrl,
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              labelText: 'Buscar por descripción o dirección',
                              border: const OutlineInputBorder(),
                              prefixIcon: const Icon(Icons.search),
                              suffixIcon: tieneTexto
                                  ? IconButton(
                                      tooltip: 'Limpiar búsqueda',
                                      icon: const Icon(Icons.clear),
                                      onPressed: () {
                                        _busquedaCtrl.clear();
                                        _cargarSolicitudes();
                                      },
                                    )
                                  : null,
                            ),
                            onChanged: (_) => _cargarSolicitudes(),
                            onSubmitted: (_) => _cargarSolicitudes(),
                          );
                        },
                      ),

                      const SizedBox(height: 12),

                      _construirFiltros(
                        context,
                        valorFiltroCategoria,
                        esCelular,
                      ),

                      if (_errorMensaje != null &&
                          !_estadoListado.sinConexion) ...[
                        const SizedBox(height: 12),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Column(
                            children: [
                              Text(
                                'No se pudo actualizar el listado: '
                                '$_errorMensaje',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              TextButton(
                                onPressed: _cargarSolicitudes,
                                child: const Text('Reintentar listado'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            const SizedBox(height: 12),

            Expanded(
              child: mostrarLadoALado
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 3,
                          child: _construirListaSolicitudes(context, false),
                        ),
                        const VerticalDivider(width: 24, thickness: 1),
                        Expanded(
                          flex: 2,
                          child: _construirPanelHistorial(context),
                        ),
                      ],
                    )
                  : Column(
                      children: [
                        Expanded(
                          flex: _solicitudSeleccionada != null ? 2 : 1,
                          child: _construirListaSolicitudes(context, esCelular),
                        ),
                        if (_solicitudSeleccionada != null) ...[
                          const Divider(height: 20),
                          Expanded(
                            flex: 1,
                            child: _construirPanelHistorial(context),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DialogoCantidadRecolectada extends StatefulWidget {
  final int solicitudId;
  final String? Function(String?) validador;

  // ISSUE #41: Recuperar la cantidad capturada anteriormente.
  final double? cantidadInicial;

  const _DialogoCantidadRecolectada({
    required this.solicitudId,
    required this.validador,
    this.cantidadInicial,
  });

  @override
  State<_DialogoCantidadRecolectada> createState() =>
      _DialogoCantidadRecolectadaState();
}

class _DialogoCantidadRecolectadaState
    extends State<_DialogoCantidadRecolectada> {
  late final TextEditingController _ctrl;

  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  bool _enviando = false;

  @override
  void initState() {
    super.initState();

    _ctrl = TextEditingController(
      text: widget.cantidadInicial?.toString() ?? '',
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _confirmar() {
    if (_enviando) return;

    final form = _formKey.currentState;

    if (form != null && form.validate()) {
      final limpio = _ctrl.text.trim().replaceAll(',', '.');

      final parsed = double.tryParse(limpio);

      if (parsed == null) return;

      _enviando = true;

      FocusScope.of(context).unfocus();

      Navigator.of(context, rootNavigator: true).pop(parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Finalizar solicitud #${widget.solicitudId}'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: TextFormField(
            controller: _ctrl,
            autofocus: true,
            textInputAction: TextInputAction.done,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Cantidad recolectada (kg)',
              hintText: 'Ej. 12.50',
            ),
            validator: widget.validador,
            onFieldSubmitted: (_) => _confirmar(),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            if (_enviando) return;

            _enviando = true;

            FocusScope.of(context).unfocus();

            Navigator.of(context, rootNavigator: true).pop();
          },
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _confirmar, child: const Text('Confirmar')),
      ],
    );
  }
}
