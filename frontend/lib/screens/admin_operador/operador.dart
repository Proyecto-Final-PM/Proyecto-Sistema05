import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/categoria.dart';
import '../../models/enums.dart';
import '../../models/historial.dart';
import '../../models/solicitud.dart';
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/operador.dart';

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
              ? const CircularProgressIndicator()
              : Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    usuario == null ? 'Inicia sesión para acceder al panel.' : 'Esta sección está disponible únicamente para cuentas con rol de operador.',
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
});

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
  bool _cargando = false;
  bool _cargandoCategorias = false;
  bool _cargandoHistorial = false;
  bool _procesandoAccion = false;
  final _confirmadas = <int, Solicitud>{};
  final _pendientesDeConfirmar = <int>{};
  final _consultandoEstado = <int>{};
  _ConsultaSolicitudes? _consultaMostrada;
  String? _errorMensaje;
  String? _errorHistorial;
  int _peticionSolicitudesSeq = 0;
  int _peticionHistorialSeq = 0;

  @override
  void initState() {
    super.initState();
    _busquedaCtrl.addListener(_onBusquedaChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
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
    _busquedaCtrl.removeListener(_onBusquedaChanged);
    _busquedaCtrl.dispose();
    _tieneBusquedaNotifier.dispose();
    super.dispose();
  }

  Future<void> _cargarCategorias() async {
    if (!mounted || _cargandoCategorias) return;
    setState(() => _cargandoCategorias = true);
    try {
      final cats = await _operadorService.listarCategorias();
      if (!mounted) return;
      final categoriaFiltroValida =
          _filtroCategoria == null || cats.any((c) => c.id == _filtroCategoria);
      setState(() {
        _categorias = cats;
        if (!categoriaFiltroValida) {
          _filtroCategoria = null;
        }
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      _mostrarSnack('Error al cargar categorías: ${e.message}');
    } catch (e) {
      if (!mounted) return;
      _mostrarSnack('Error al cargar categorías: $e');
    } finally {
      if (mounted) {
        setState(() => _cargandoCategorias = false);
      }
    }
  }

  void _mostrarSnack(String mensaje) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(content: Text(mensaje)));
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
  );

  bool _coincideConFiltros(
    Solicitud solicitud,
    _ConsultaSolicitudes consulta,
  ) =>
      (consulta.estado == null || solicitud.estado == consulta.estado) &&
      (consulta.categoriaId == null ||
          solicitud.categoriaId == consulta.categoriaId);

  Solicitud _conservarConfirmacion(Solicitud recibida) {
    final confirmada = _confirmadas[recibida.id];
    if (confirmada == null) return recibida;
    // El contrato solo permite avanzar el estado y la cancelación es irreversible.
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
        _solicitudSeleccionada = null;
        _historialSeleccionado = [];
        _errorHistorial = null;
        _cargandoHistorial = false;
        _peticionHistorialSeq++;
      }
    });

    try {
      final lista = await _operadorService.listarSolicitudesOperador(
        busqueda: consulta.busqueda,
        estado: consulta.estado,
        categoriaId: consulta.categoriaId,
      );
      if (!mounted || seq != _peticionSolicitudesSeq) return;

      setState(() {
        _solicitudes = lista
            .map(_conservarConfirmacion)
            .where((item) => _coincideConFiltros(item, consulta))
            .toList();
        _consultaMostrada = consulta;
        for (final item in _solicitudes) {
          if (item.id == _solicitudSeleccionada?.id) {
            _solicitudSeleccionada = item;
            break;
          }
        }
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _peticionSolicitudesSeq) return;
      setState(() => _errorMensaje = e.message);
    } catch (e) {
      if (!mounted || seq != _peticionSolicitudesSeq) return;
      setState(() => _errorMensaje = e.toString());
    } finally {
      if (mounted && seq == _peticionSolicitudesSeq) {
        setState(() => _cargando = false);
      }
    }
  }

  Future<void> _seleccionarSolicitud(Solicitud solicitud) async {
    final int seq = ++_peticionHistorialSeq;

    if (!mounted) return;
    setState(() {
      _solicitudSeleccionada = solicitud;
      _cargandoHistorial = true;
      _errorHistorial = null;
      _historialSeleccionado = [];
    });

    try {
      final items = await _operadorService.obtenerHistorialSolicitud(
        solicitud.id,
      );
      if (!mounted || seq != _peticionHistorialSeq) return;
      setState(() {
        _historialSeleccionado = items;
        _errorHistorial = null;
      });
    } on ApiException catch (e) {
      if (!mounted || seq != _peticionHistorialSeq) return;
      setState(() {
        _historialSeleccionado = [];
        _errorHistorial = e.message;
      });
    } catch (e) {
      if (!mounted || seq != _peticionHistorialSeq) return;
      setState(() {
        _historialSeleccionado = [];
        _errorHistorial = e.toString();
      });
    } finally {
      if (mounted && seq == _peticionHistorialSeq) {
        setState(() => _cargandoHistorial = false);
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

  Future<void> _confirmarEstado(int solicitudId) async {
    if (!mounted || _consultandoEstado.contains(solicitudId)) return;
    setState(() => _consultandoEstado.add(solicitudId));
    try {
      final actualizada = await _operadorService.obtenerSolicitud(solicitudId);
      if (!mounted) return;
      setState(() {
        _aplicarSolicitudConfirmada(actualizada);
        _pendientesDeConfirmar.remove(solicitudId);
      });
      await _actualizarTrasCambio(solicitudId);
    } catch (error) {
      if (!mounted) return;
      _mostrarSnack('No se pudo actualizar el estado de la solicitud: $error');
    } finally {
      if (mounted) setState(() => _consultandoEstado.remove(solicitudId));
    }
  }

  Future<void> _avanzarEstado(Solicitud solicitud) async {
    final siguiente = _siguienteEstado(solicitud);
    if (siguiente == null ||
        _procesandoAccion ||
        _pendientesDeConfirmar.contains(solicitud.id)) {
      return;
    }

    setState(() => _procesandoAccion = true);
    try {
      double? cantidadKg;
      if (siguiente == EstadoSolicitud.finalizada) {
        cantidadKg = await _mostrarDialogoFinalizar(solicitud);
        if (cantidadKg == null || !mounted) return;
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
          setState(() => _pendientesDeConfirmar.add(solicitud.id));
          _mostrarSnack(
            'Error 409: ${error.message}. Consultando el estado actual.',
          );
          await _confirmarEstado(solicitud.id);
        } else {
          _mostrarSnack(
            codigo == null ? error.message : 'Error $codigo: ${error.message}',
          );
        }
        return;
      } catch (error) {
        if (mounted) _mostrarSnack('No se pudo cambiar el estado: $error');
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
      });
      _mostrarSnack('Solicitud #${cambio.id}: ${cambio.mensaje}.');
      await _actualizarTrasCambio(cambio.id);
    } finally {
      if (mounted) setState(() => _procesandoAccion = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final int? valorFiltroCategoria =
        _filtroCategoria == null ||
            _categorias.any((c) => c.id == _filtroCategoria)
        ? _filtroCategoria
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Administración y Seguimiento'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            onPressed: _cargando
                ? null
                : () async {
                    await _cargarCategorias();
                    await _cargarSolicitudes();
                  },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _tieneBusquedaNotifier,
              builder: (context, tieneTexto, _) {
                return TextField(
                  controller: _busquedaCtrl,
                  decoration: InputDecoration(
                    labelText: 'Buscar por descripción o dirección',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: tieneTexto
                        ? IconButton(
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
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<EstadoSolicitud?>(
                    key: const ValueKey('filtro_estado_operador'),
                    initialValue: _filtroEstado,
                    decoration: const InputDecoration(labelText: 'Estado'),
                    items: [
                      const DropdownMenuItem<EstadoSolicitud?>(
                        value: null,
                        child: Text('Todos'),
                      ),
                      ...EstadoSolicitud.values.map(
                        (est) => DropdownMenuItem<EstadoSolicitud?>(
                          value: est,
                          child: Text(_etiquetaEstado(est)),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() => _filtroEstado = val);
                      _cargarSolicitudes();
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey(valorFiltroCategoria),
                    initialValue: valorFiltroCategoria,
                    decoration: InputDecoration(
                      labelText: 'Categoría',
                      suffixIcon: _cargandoCategorias
                          ? const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : null,
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Todas'),
                      ),
                      ..._categorias.map(
                        (cat) => DropdownMenuItem<int?>(
                          value: cat.id,
                          child: Text(cat.nombre),
                        ),
                      ),
                    ],
                    onChanged: (val) {
                      setState(() => _filtroCategoria = val);
                      _cargarSolicitudes();
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_errorMensaje != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    Text(
                      'No se pudo actualizar el listado: $_errorMensaje',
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
            Expanded(
              child: _cargando
                  ? const Center(child: CircularProgressIndicator())
                  : _solicitudes.isEmpty
                  ? (_errorMensaje == null
                        ? const Center(
                            child: Text('No hay solicitudes para mostrar.'),
                          )
                        : const SizedBox.shrink())
                  : ListView.separated(
                      key: const ValueKey('lista_solicitudes_operador'),
                      itemCount: _solicitudes.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final s = _solicitudes[index];
                        final siguiente = _siguienteEstado(s);
                        final categoriaNombre = _nombreCategoria(s.categoriaId);

                        return Card(
                          key: ValueKey('solicitud_${s.id}'),
                          child: ListTile(
                            title: Text(
                              '#${s.id} · $categoriaNombre (${_etiquetaEstado(s.estado)})',
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.descripcion),
                                Text(s.direccion),
                                if (s.cantidadRecolectada != null)
                                  Text(
                                    'Recolectado: ${s.cantidadRecolectada} kg',
                                  ),
                              ],
                            ),
                            isThreeLine: true,
                            onTap: () => _seleccionarSolicitud(s),
                            trailing: _pendientesDeConfirmar.contains(s.id)
                                ? TextButton(
                                    onPressed: _consultandoEstado.contains(s.id)
                                        ? null
                                        : () => _confirmarEstado(s.id),
                                    child: const Text('Consultar estado'),
                                  )
                                : siguiente != null
                                ? FilledButton(
                                    onPressed: _procesandoAccion
                                        ? null
                                        : () => _avanzarEstado(s),
                                    child: Text(_textoAccion(siguiente)),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
            ),
            if (_solicitudSeleccionada != null) ...[
              const Divider(height: 24),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Historial de solicitud #${_solicitudSeleccionada!.id}',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 140,
                child: _cargandoHistorial
                    ? const Center(child: CircularProgressIndicator())
                    : _errorHistorial != null
                    ? Center(
                        child: Column(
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
                              onPressed: () => _seleccionarSolicitud(
                                _solicitudSeleccionada!,
                              ),
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Reintentar'),
                            ),
                          ],
                        ),
                      )
                    : _historialSeleccionado.isEmpty
                    ? const Center(
                        child: Text('Sin registros en el historial.'),
                      )
                    : ListView.builder(
                        key: ValueKey(
                          'historial_${_solicitudSeleccionada!.id}',
                        ),
                        itemCount: _historialSeleccionado.length,
                        itemBuilder: (context, idx) {
                          final h = _historialSeleccionado[idx];
                          return ListTile(
                            dense: true,
                            title: Text(_etiquetaAccionHistorial(h.accion)),
                            subtitle: Text(
                              '${h.estadoAnterior != null ? _etiquetaEstado(h.estadoAnterior!) : '—'} → ${h.estadoNuevo != null ? _etiquetaEstado(h.estadoNuevo!) : '—'}',
                            ),
                          );
                        },
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DialogoCantidadRecolectada extends StatefulWidget {
  final int solicitudId;
  final String? Function(String?) validador;

  const _DialogoCantidadRecolectada({
    required this.solicitudId,
    required this.validador,
  });

  @override
  State<_DialogoCantidadRecolectada> createState() =>
      _DialogoCantidadRecolectadaState();
}

class _DialogoCantidadRecolectadaState
    extends State<_DialogoCantidadRecolectada> {
  final TextEditingController _ctrl = TextEditingController();
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  bool _enviando = false;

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
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Cantidad recolectada (kg)',
            hintText: 'Ej. 12.50',
          ),
          validator: widget.validador,
          onFieldSubmitted: (_) => _confirmar(),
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
