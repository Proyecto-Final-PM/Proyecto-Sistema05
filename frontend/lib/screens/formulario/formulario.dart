import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../core/app_routes.dart';
import '../../core/breakpoints.dart';
import '../../models/categoria.dart';
import '../../models/solicitud.dart';
import '../../providers/solicitud_provider.dart';
import '../../services/api_service.dart';
import '../../services/conectividad_service.dart';
import '../../services/imagen_service.dart';
import '../../services/ubicacion_service.dart';
//import '../../widgets/boton_formulario.dart';
import '../../widgets/campo_formulario.dart';
import '../../widgets/contenedor_adaptable.dart';
import '../../widgets/indicadores_animados.dart';

class FormularioScreen extends StatefulWidget {
  final Solicitud? solicitudInicial;
  final bool volverAlListado;

  // ISSUE #41: Permitir simular la selección de imágenes.
  final ImagenService? imagenService;

  const FormularioScreen({
    super.key,
    this.solicitudInicial,
    this.volverAlListado = false,
    this.imagenService,
  });

  @override
  State<FormularioScreen> createState() => _FormularioScreenState();
}

class _FormularioScreenState extends State<FormularioScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _descripcionCtrl;
  late final TextEditingController _direccionCtrl;
  late final TextEditingController _latitudCtrl;
  late final TextEditingController _longitudCtrl;

  final List<String> _sugerenciasDescripcion = [
    'Botellas PET limpias y aplastadas en bolsa',
    'Cajas de cartón dobladas y secos de papel',
    'Latas de aluminio y envases metálicos limpios',
  ];

  int? _categoriaSeleccionadaId;
  bool _enviando = false;
  bool _hayErrorValidacion = false;
  final UbicacionService _ubicacionService = UbicacionService();
  bool _obteniendoUbicacion = false;

  late final ImagenService _imagenService =
      widget.imagenService ?? ImagenService();

  XFile? _imagenSeleccionada;
  bool _seleccionandoImagen = false;
  int? _solicitudCreadaId;
  String? _errorEvidencia;
  bool _subiendoEvidencia = false;

  // ISSUE #41: Controlar la revisión de operaciones inciertas.
  bool _revisandoOperacion = false;

  // Bloquear modificaciones mientras se confirma una operación.
  bool get _camposBloqueados =>
      _enviando ||
      _subiendoEvidencia ||
      _revisandoOperacion ||
      _solicitudCreadaId != null ||
      _tieneOperacionIncierta(context.read<SolicitudProvider>());

  bool get _fotografiaBloqueada =>
      _enviando ||
      _subiendoEvidencia ||
      _revisandoOperacion ||
      _seleccionandoImagen ||
      _tieneOperacionIncierta(context.read<SolicitudProvider>());

  bool get _esEdicion => widget.solicitudInicial != null;
  bool get _regresarAlListado => _esEdicion || widget.volverAlListado;

  // ISSUE #41: Mostrar mensajes sin eliminar los datos capturados.
  void _mostrarAvisoEscritura(String mensaje) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(mensaje)));
  }

  // ISSUE #41: Comprobar la conexión antes de enviar.
  bool _verificarConexionEscritura() {
    final conectividad = context.read<ConectividadService?>();

    final aviso = conectividad?.avisoEscritura;

    if (aviso != null) {
      _mostrarAvisoEscritura('$aviso Los datos capturados se conservarán.');

      return false;
    }

    return true;
  }

  // ISSUE #41: Identificar operaciones anteriores sin confirmar.
  bool _tieneOperacionIncierta(SolicitudProvider provider) {
    final solicitudCreadaId = _solicitudCreadaId;

    if (solicitudCreadaId != null) {
      return provider.evidenciaIncierta(solicitudCreadaId);
    }

    if (_esEdicion) {
      return provider.edicionIncierta(widget.solicitudInicial!.id);
    }

    return provider.creacionIncierta;
  }

  // ISSUE #41: Mostrar los datos registrados en el servidor.
  Future<String?> _mostrarDialogoRevision({
    required String titulo,
    required String mensaje,
    required List<String> registros,
    bool permitirConfirmar = false,
  }) async {
    if (!mounted) return null;

    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        final maxDialogWidth = MediaQuery.sizeOf(dialogContext).width * 0.9;
        final anchoContenido = maxDialogWidth < 480 ? maxDialogWidth : 480.0;

        return AlertDialog(
          title: Text(titulo),
          content: SizedBox(
            width: anchoContenido,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(mensaje),
                  const SizedBox(height: 16),

                  if (registros.isEmpty)
                    const Text('No se encontraron registros coincidentes.'),

                  ...registros.map(
                    (registro) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(registro),
                    ),
                  ),

                  const Divider(),

                  const Text(
                    'La consulta muestra los datos actuales del '
                    'servidor, pero no garantiza que el envío '
                    'anterior haya terminado. Reintentar podría '
                    'generar registros duplicados.',
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cerrar'),
            ),

            if (permitirConfirmar)
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'confirmar'),
                child: const Text('Reconocer registro'),
              ),

            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, 'reintentar'),
              child: const Text('Autorizar reintento'),
            ),
          ],
        );
      },
    );
  }

  // ISSUE #41: Solicitar una confirmación adicional
  // antes de desbloquear un nuevo envío.
  Future<bool> _confirmarNuevoIntento() async {
    if (!mounted) return false;

    final resultado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Autorizar nuevo intento'),
          content: const Text(
            'Confirma que revisaste los registros del servidor '
            'y deseas permitir un nuevo intento.\n\n'
            'La operación no se enviará automáticamente.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Autorizar'),
            ),
          ],
        );
      },
    );

    return resultado == true;
  }

  // Comparar los datos del formulario con una solicitud.
  bool _coincideConFormulario(Solicitud solicitud) {
    final latitud = double.tryParse(
      _latitudCtrl.text.trim().replaceAll(',', '.'),
    );

    final longitud = double.tryParse(
      _longitudCtrl.text.trim().replaceAll(',', '.'),
    );

    if (latitud == null || longitud == null) {
      return false;
    }

    return solicitud.categoriaId == _categoriaSeleccionadaId &&
        solicitud.descripcion.trim() == _descripcionCtrl.text.trim() &&
        solicitud.direccion.trim() == _direccionCtrl.text.trim() &&
        (solicitud.latitud - latitud).abs() < 0.000001 &&
        (solicitud.longitud - longitud).abs() < 0.000001;
  }

  // ISSUE #41: Reconocer un registro existente sin
  // mostrar una confirmación de un nuevo envío.
  void _finalizarRegistroReconocido() {
    if (!mounted) return;

    final provider = context.read<SolicitudProvider>();

    _mostrarAvisoEscritura(
      'Se reconoció un registro existente. '
      'No se realizó un nuevo envío.',
    );

    if (_regresarAlListado) {
      provider.reintentarListado();

      Navigator.of(context).pop(false);
    } else {
      Navigator.of(context).pushReplacementNamed(AppRoutes.listado);
    }
  }

  // ISSUE #41: Resolver operaciones inciertas mediante
  // consultas directas al servidor, sin reenvíos automáticos.
  Future<void> _revisarOperacionIncierta() async {
    if (_enviando ||
        _subiendoEvidencia ||
        _revisandoOperacion ||
        _seleccionandoImagen) {
      return;
    }

    final provider = context.read<SolicitudProvider>();

    if (provider.escribiendo || !_tieneOperacionIncierta(provider)) {
      return;
    }

    if (!_verificarConexionEscritura()) {
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() => _revisandoOperacion = true);

    try {
      final solicitudCreadaId = _solicitudCreadaId;

      // CASO 1: Evidencia fotográfica incierta.
      if (solicitudCreadaId != null) {
        final evidencias = await provider.consultarEvidenciasConfirmadas(
          solicitudCreadaId,
        );

        if (!mounted) return;

        final decision = await _mostrarDialogoRevision(
          titulo: 'Revisar evidencias registradas',
          mensaje:
              'La solicitud #$solicitudCreadaId ya existe. '
              'Revisa las evidencias registradas antes de '
              'volver a subir la fotografía.',
          registros: evidencias.map((e) => 'Evidencia #${e.id}').toList(),
        );

        if (!mounted || decision != 'reintentar') {
          return;
        }

        final confirmado = await _confirmarNuevoIntento();

        if (!mounted || !confirmado) return;

        final resuelta = provider.resolverEvidenciaIncierta(
          solicitudCreadaId,
          confirmadoPorUsuario: true,
        );

        if (resuelta) {
          setState(() => _errorEvidencia = null);

          _mostrarAvisoEscritura(
            'Puedes reintentar la subida de la fotografía. '
            'No se creará otra solicitud.',
          );
        } else {
          _mostrarAvisoEscritura(
            'No se pudo autorizar el reintento. '
            'Comprueba nuevamente la conexión.',
          );
        }

        return;
      }

      // CASO 2: Edición incierta.
      if (_esEdicion) {
        final id = widget.solicitudInicial!.id;

        final solicitud = await provider.consultarSolicitudConfirmada(id);

        if (!mounted) return;

        final coincide = _coincideConFormulario(solicitud);

        final decision = await _mostrarDialogoRevision(
          titulo: 'Comprobar cambios registrados',
          mensaje: coincide
              ? 'Los datos actuales coinciden con el formulario.'
              : 'Los datos actuales son diferentes a los '
                    'capturados en el formulario.',
          registros: [
            'Solicitud #${solicitud.id}',
            'Categoría: ${solicitud.categoriaId}',
            'Descripción: ${solicitud.descripcion}',
            'Dirección: ${solicitud.direccion}',
            'Latitud: ${solicitud.latitud}',
            'Longitud: ${solicitud.longitud}',
            'Estado: ${solicitud.estado.name}',
            'Cancelada: ${solicitud.cancelada ? "Sí" : "No"}',
          ],
          permitirConfirmar: coincide,
        );

        if (!mounted || decision == null) return;

        if (decision == 'reintentar') {
          final confirmado = await _confirmarNuevoIntento();

          if (!mounted || !confirmado) return;
        }

        final resuelta = provider.resolverEdicionIncierta(
          id,
          confirmadoPorUsuario: true,
        );

        if (!resuelta) {
          _mostrarAvisoEscritura(
            'No se pudo resolver la operación. '
            'Comprueba nuevamente la conexión.',
          );

          return;
        }

        if (decision == 'confirmar') {
          if (_imagenSeleccionada != null) {
            setState(() {
              _solicitudCreadaId = id;
            });

            _mostrarAvisoEscritura(
              'Los cambios de la solicitud fueron confirmados. '
              'La fotografía permanece pendiente de envío.',
            );
          } else {
            _finalizarRegistroReconocido();
          }
        } else {
          _mostrarAvisoEscritura(
            'Puedes revisar los campos y guardar nuevamente.',
          );
        }

        return;
      }

      // CASO 3: Creación incierta.
      final solicitudes = await provider.consultarCreacionIncierta();

      if (!mounted) return;

      final coincidencias = solicitudes.where(_coincideConFormulario).toList();

      final decision = await _mostrarDialogoRevision(
        titulo: 'Comprobar solicitudes registradas',
        mensaje:
            'Se encontraron ${coincidencias.length} '
            'solicitudes con datos coincidentes. '
            'Comprueba si alguna corresponde al envío anterior.',
        registros: coincidencias
            .map(
              (s) =>
                  'Solicitud #${s.id}\n'
                  'Descripción: ${s.descripcion}\n'
                  'Dirección: ${s.direccion}\n'
                  'Estado: ${s.estado.name}\n'
                  'Cancelada: ${s.cancelada ? "Sí" : "No"}',
            )
            .toList(),
        permitirConfirmar: coincidencias.length == 1,
      );

      if (!mounted || decision == null) return;

      if (decision == 'reintentar') {
        final confirmado = await _confirmarNuevoIntento();

        if (!mounted || !confirmado) return;
      }

      final resuelta = provider.resolverCreacionIncierta(
        confirmadoPorUsuario: true,
      );

      if (!resuelta) {
        _mostrarAvisoEscritura(
          'No se pudo resolver la operación. '
          'Comprueba nuevamente la conexión.',
        );

        return;
      }

      if (decision == 'confirmar' && coincidencias.length == 1) {
        final existente = coincidencias.single;

        if (_imagenSeleccionada != null) {
          setState(() {
            _solicitudCreadaId = existente.id;
          });

          _mostrarAvisoEscritura(
            'Se reconoció la solicitud #${existente.id}. '
            'La fotografía permanece pendiente de envío.',
          );
        } else {
          _finalizarRegistroReconocido();
        }
      } else {
        _mostrarAvisoEscritura(
          'Se autorizó un nuevo intento. '
          'Los datos capturados se conservaron.',
        );
      }
    } on ApiException catch (error) {
      if (!mounted) return;

      _mostrarAvisoEscritura(error.message);
    } catch (_) {
      if (!mounted) return;

      _mostrarAvisoEscritura(
        'No se pudo comprobar la operación con el servidor.',
      );
    } finally {
      if (mounted) {
        setState(() => _revisandoOperacion = false);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    final inicial = widget.solicitudInicial;
    _descripcionCtrl = TextEditingController(text: inicial?.descripcion ?? '');
    _direccionCtrl = TextEditingController(text: inicial?.direccion ?? '');
    _latitudCtrl = TextEditingController(
      text: inicial != null ? inicial.latitud.toString() : '',
    );
    _longitudCtrl = TextEditingController(
      text: inicial != null ? inicial.longitud.toString() : '',
    );
    _categoriaSeleccionadaId = inicial?.categoriaId;

    _descripcionCtrl.addListener(_refrescarContador);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _cargarCategoriasIniciales();
    });
  }

  Future<void> _cargarCategoriasIniciales() async {
    if (!mounted) return;
    await context.read<SolicitudProvider>().cargarCategorias();
  }

  Categoria? _categoriaValida(SolicitudProvider provider) {
    if (provider.cargandoCategorias || provider.errorCategorias != null) {
      return null;
    }
    for (final categoria in provider.categorias) {
      if (categoria.id == _categoriaSeleccionadaId) return categoria;
    }
    return null;
  }

  void _refrescarContador() {
    if (mounted) setState(() {});
  }

  Future<void> _seleccionarImagen({required bool usarCamara}) async {
    if (_seleccionandoImagen ||
        _enviando ||
        _subiendoEvidencia ||
        _revisandoOperacion ||
        _tieneOperacionIncierta(context.read<SolicitudProvider>())) {
      return;
    }

    setState(() => _seleccionandoImagen = true);

    try {
      final imagen = usarCamara
          ? await _imagenService.tomarFotografia()
          : await _imagenService.seleccionarGaleria();

      if (!mounted) return;

      if (imagen != null) {
        setState(() {
          _imagenSeleccionada = imagen;
          _errorEvidencia = null;
        });
      }
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No se pudo seleccionar la imagen: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _seleccionandoImagen = false);
      }
    }
  }

  void _quitarImagen() {
    if (_enviando ||
        _subiendoEvidencia ||
        _revisandoOperacion ||
        _seleccionandoImagen ||
        _tieneOperacionIncierta(context.read<SolicitudProvider>())) {
      return;
    }

    setState(() {
      _imagenSeleccionada = null;
      _errorEvidencia = null;
    });
  }

  // Subir la fotografía de una solicitud ya creada.
  Future<bool> _subirEvidenciaPendiente() async {
    final solicitudId = _solicitudCreadaId;
    final imagen = _imagenSeleccionada;

    if (solicitudId == null || imagen == null) {
      setState(() {
        _errorEvidencia = 'Selecciona una fotografía para continuar.';
      });
      return false;
    }

    setState(() {
      _subiendoEvidencia = true;
      _errorEvidencia = null;
    });

    try {
      final provider = context.read<SolicitudProvider>();

      final subidaCorrecta = await provider.subirEvidencia(
        solicitudId: solicitudId,
        imagen: imagen,
      );

      if (!mounted) return false;

      if (!subidaCorrecta) {
        setState(() {
          // ISSUE #41: Utilizar el error específico de escritura.
          _errorEvidencia =
              provider.errorEscritura?.message ??
              'No se pudo subir la fotografía.';
        });
        return false;
      }

      return true;
    } catch (e) {
      if (!mounted) return false;

      setState(() {
        _errorEvidencia = e.toString();
      });

      return false;
    } finally {
      if (mounted) {
        setState(() => _subiendoEvidencia = false);
      }
    }
  }

  @override
  void dispose() {
    _descripcionCtrl.removeListener(_refrescarContador);
    _descripcionCtrl.dispose();
    _direccionCtrl.dispose();
    _latitudCtrl.dispose();
    _longitudCtrl.dispose();
    super.dispose();
  }

  IconData _iconoPorNombreCategoria(String nombre) {
    final normalizado = nombre.toLowerCase();
    if (normalizado.contains('plástico') ||
        normalizado.contains('plastico') ||
        normalizado.contains('pet')) {
      return Icons.water_drop_outlined;
    }
    if (normalizado.contains('papel') ||
        normalizado.contains('cartón') ||
        normalizado.contains('carton')) {
      return Icons.inventory_2_outlined;
    }
    if (normalizado.contains('metal') || normalizado.contains('aluminio')) {
      return Icons.construction_outlined;
    }
    if (normalizado.contains('vidrio')) {
      return Icons.wine_bar_outlined;
    }
    return Icons.recycling;
  }

  String? _validarRequerido(String? valor, String campo) {
    if (valor == null || valor.trim().isEmpty) {
      return 'Revisa este campo: falta $campo';
    }
    return null;
  }

  String? _validarLatitud(String? valor) {
    if (valor == null || valor.trim().isEmpty) {
      return 'Revisa este campo: falta la latitud';
    }
    final numero = double.tryParse(valor.trim().replaceAll(',', '.'));
    if (numero == null) {
      return 'Valor inválido: escribe solo números (ej. 21.8818)';
    }
    if (!numero.isFinite) {
      return 'Valor inválido: la latitud debe ser un número finito';
    }
    if (numero < -90 || numero > 90) {
      return 'Número fuera de rango: debe ir de -90 a 90';
    }
    return null;
  }

  String? _validarLongitud(String? valor) {
    if (valor == null || valor.trim().isEmpty) {
      return 'Revisa este campo: falta la longitud';
    }
    final numero = double.tryParse(valor.trim().replaceAll(',', '.'));
    if (numero == null) {
      return 'Valor inválido: escribe solo números (ej. -102.2916)';
    }
    if (!numero.isFinite) {
      return 'Valor inválido: la longitud debe ser un número finito';
    }
    if (numero < -180 || numero > 180) {
      return 'Número fuera de rango: debe ir de -180 a 180';
    }
    return null;
  }

  Future<void> _usarMiUbicacion() async {
    if (_obteniendoUbicacion || _enviando) return;

    setState(() {
      _obteniendoUbicacion = true;
    });

    try {
      final resultado = await _ubicacionService.obtenerUbicacion();

      if (!mounted) return;

      if (resultado.exitoso && resultado.tieneCoordenadas) {
        setState(() {
          _latitudCtrl.text = resultado.latitud!.toString();
          _longitudCtrl.text = resultado.longitud!.toString();
          _hayErrorValidacion = false;
        });
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(resultado.mensaje),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo obtener la ubicación. Inténtalo nuevamente.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _obteniendoUbicacion = false;
        });
      }
    }
  }

  void _limpiarFormulario() {
    // ISSUE #41: No eliminar datos durante un envío
    // o cuando la solicitud ya fue creada.
    if (_enviando || _subiendoEvidencia || _solicitudCreadaId != null) {
      return;
    }

    final provider = context.read<SolicitudProvider>();

    if (_tieneOperacionIncierta(provider)) {
      _mostrarAvisoEscritura(
        'Primero debes comprobar el resultado '
        'de la operación anterior.',
      );

      return;
    }

    setState(() {
      _descripcionCtrl.clear();
      _direccionCtrl.clear();
      _latitudCtrl.clear();
      _longitudCtrl.clear();
      _categoriaSeleccionadaId = null;
      _imagenSeleccionada = null;
      _hayErrorValidacion = false;
    });
    _formKey.currentState?.reset();
  }

  // ISSUE #41: Guardar sin perder los datos capturados
  // y sin reenviar operaciones con resultado incierto.
  Future<void> _guardarSolicitud() async {
    if (_enviando ||
        _subiendoEvidencia ||
        _seleccionandoImagen ||
        _revisandoOperacion) {
      return;
    }

    final provider = context.read<SolicitudProvider>();

    if (provider.escribiendo) {
      _mostrarAvisoEscritura(
        'Existe una operación en proceso. Espera un momento.',
      );

      return;
    }

    // Comprobar la conexión antes de enviar información.
    if (!_verificarConexionEscritura()) {
      return;
    }

    // No reenviar operaciones cuyo resultado se desconoce.
    if (_tieneOperacionIncierta(provider)) {
      _mostrarAvisoEscritura(
        'No se pudo confirmar la operación anterior. '
        'Comprueba la información registrada antes de volver a enviar.',
      );

      return;
    }

    // Si la solicitud ya fue creada, únicamente
    // reintentar la subida de la fotografía.
    if (_solicitudCreadaId != null) {
      FocusScope.of(context).unfocus();

      setState(() => _enviando = true);

      try {
        final subidaCorrecta = await _subirEvidenciaPendiente();

        if (!mounted) return;

        if (!subidaCorrecta) {
          _mostrarAvisoEscritura(
            _errorEvidencia ??
                'La solicitud fue guardada, pero no se pudo '
                    'subir la fotografía.',
          );

          return;
        }

        if (_regresarAlListado) {
          Navigator.of(context).pop(true);
        } else {
          _mostrarAvisoEscritura(
            'Solicitud y fotografía registradas correctamente.',
          );

          Navigator.of(context).pushReplacementNamed(AppRoutes.listado);
        }
      } finally {
        if (mounted) {
          setState(() => _enviando = false);
        }
      }

      return;
    }

    // Validar los campos antes de enviar.
    final formularioValido = _formKey.currentState?.validate() ?? false;

    final categoria = _categoriaValida(provider);

    setState(() {
      _hayErrorValidacion = !formularioValido || categoria == null;
    });

    if (!formularioValido || categoria == null) {
      return;
    }

    final latitud = double.tryParse(
      _latitudCtrl.text.trim().replaceAll(',', '.'),
    );

    final longitud = double.tryParse(
      _longitudCtrl.text.trim().replaceAll(',', '.'),
    );

    if (latitud == null ||
        longitud == null ||
        !latitud.isFinite ||
        !longitud.isFinite) {
      setState(() => _hayErrorValidacion = true);

      return;
    }

    // Conservar una copia de los valores que se enviarán.
    final categoriaId = categoria.id;
    final descripcion = _descripcionCtrl.text.trim();
    final direccion = _direccionCtrl.text.trim();

    final imagen = _imagenSeleccionada;

    FocusScope.of(context).unfocus();

    setState(() {
      _enviando = true;
      _errorEvidencia = null;
    });

    try {
      bool guardado = false;

      if (_esEdicion) {
        final solicitudId = widget.solicitudInicial!.id;

        guardado = await provider.actualizarSolicitud(
          id: solicitudId,
          categoriaId: categoriaId,
          descripcion: descripcion,
          direccion: direccion,
          latitud: latitud,
          longitud: longitud,
        );

        if (!mounted) return;

        // Asociar la nueva evidencia a la solicitud existente.
        if (guardado && imagen != null) {
          setState(() {
            _solicitudCreadaId = solicitudId;
          });
        }
      } else if (imagen != null) {
        final solicitud = await provider.crearSolicitudConResultado(
          categoriaId: categoriaId,
          descripcion: descripcion,
          direccion: direccion,
          latitud: latitud,
          longitud: longitud,
          refrescarListado: _regresarAlListado,
        );

        if (!mounted) return;

        if (solicitud != null) {
          setState(() {
            _solicitudCreadaId = solicitud.id;
          });

          guardado = true;
        }
      } else {
        guardado = await provider.crearSolicitud(
          categoriaId: categoriaId,
          descripcion: descripcion,
          direccion: direccion,
          latitud: latitud,
          longitud: longitud,
          refrescarListado: _regresarAlListado,
        );
      }

      if (!mounted) return;

      if (!guardado) {
        final error = provider.errorEscritura;

        _mostrarAvisoEscritura(
          error?.message ?? 'No se pudo guardar la solicitud.',
        );

        return;
      }

      // La solicitud fue creada correctamente.
      // Si existe una fotografía, intentar subirla.
      if (_solicitudCreadaId != null) {
        final subidaCorrecta = await _subirEvidenciaPendiente();

        if (!mounted) return;

        if (!subidaCorrecta) {
          _mostrarAvisoEscritura(
            _errorEvidencia ??
                'La solicitud fue guardada, pero no se pudo '
                    'subir la fotografía.',
          );

          return;
        }
      }

      if (_regresarAlListado) {
        Navigator.of(context).pop(true);
      } else {
        _mostrarAvisoEscritura(
          _esEdicion
              ? 'Solicitud actualizada correctamente.'
              : 'Solicitud creada correctamente.',
        );

        Navigator.of(context).pushReplacementNamed(AppRoutes.listado);
      }
    } finally {
      if (mounted) {
        setState(() => _enviando = false);
      }
    }
  }

  InputDecoration _estiloDropdown({
    required BuildContext context,
    required String label,
    required IconData icono,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final alertaColor = isDark ? const Color(0xFFFF7A7A) : scheme.error;
    final rellenoColor = isDark
        ? const Color(0xFF232C25)
        : scheme.surfaceContainerLowest;
    final bordeNormal = isDark
        ? const Color(0xFF3C4B40)
        : scheme.outlineVariant;

    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: rellenoColor,
      prefixIcon: Icon(icono, color: scheme.primary),
      labelStyle: TextStyle(
        color: isDark ? const Color(0xFFC7D4CA) : scheme.onSurfaceVariant,
      ),
      errorStyle: TextStyle(
        color: alertaColor,
        fontWeight: FontWeight.w600,
        fontSize: 12,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: bordeNormal),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: scheme.primary, width: 1.8),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: alertaColor, width: 1.5),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: alertaColor, width: 2),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _tituloSeccion({
    required BuildContext context,
    required IconData icono,
    required String titulo,
    Widget? accionDerecha,
    bool apilarAccion = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (accionDerecha != null && apilarAccion) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icono, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          accionDerecha,
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Icon(icono, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (accionDerecha != null) ...[const SizedBox(width: 8), accionDerecha],
      ],
    );
  }

  Widget _construirSelectorCategoria(
    BuildContext context,
    SolicitudProvider provider,
    bool isDark,
  ) {
    final scheme = Theme.of(context).colorScheme;

    if (provider.cargandoCategorias) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Align(
          alignment: Alignment.centerLeft,
          child: IndicadorCargaAnimado(
            mensaje: 'Cargando categorías...',
            compacto: true,
          ),
        ),
      );
    }

    if (provider.errorCategorias != null || provider.categorias.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF3A1818) : scheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                provider.errorCategorias ?? 'No hay categorías disponibles.',
                style: TextStyle(
                  color: isDark ? const Color(0xFFFF7A7A) : scheme.error,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: _cargarCategoriasIniciales,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }

    final categorias = provider.categorias;
    final seleccionada = _categoriaValida(provider);
    final categoriaOriginal = widget.solicitudInicial?.categoriaId;
    final faltaCategoriaOriginal =
        seleccionada == null &&
        categoriaOriginal != null &&
        !categorias.any((categoria) => categoria.id == categoriaOriginal);

    return DropdownButtonFormField<int>(
      key: ValueKey(seleccionada?.id),
      initialValue: seleccionada?.id,
      isExpanded: true,
      dropdownColor: isDark ? const Color(0xFF202923) : scheme.surface,
      decoration:
          _estiloDropdown(
            context: context,
            label: 'Categoría',
            icono: seleccionada != null
                ? _iconoPorNombreCategoria(seleccionada.nombre)
                : Icons.recycling,
          ).copyWith(
            helperText: faltaCategoriaOriginal
                ? 'La categoría original ya no está disponible. Selecciona otra.'
                : null,
            helperMaxLines: 3,
          ),
      items: categorias
          .map(
            (cat) =>
                DropdownMenuItem<int>(value: cat.id, child: Text(cat.nombre)),
          )
          .toList(),
      onChanged: _camposBloqueados
          ? null
          : (value) => setState(() => _categoriaSeleccionadaId = value),
      validator: (value) =>
          value == null ? 'Revisa este campo: selecciona una categoría' : null,
    );
  }

  // ISSUE #41: Aviso visible dentro del formulario.
  Widget _construirAvisoEscritura(SolicitudProvider provider) {
    final conectividad = context.watch<ConectividadService?>();

    final aviso = conectividad?.avisoEscritura;

    final operacionIncierta = _tieneOperacionIncierta(provider);

    if (aviso == null && !operacionIncierta) {
      return const SizedBox.shrink();
    }

    final colores = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colores.errorContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            operacionIncierta
                ? Icons.warning_amber_rounded
                : Icons.wifi_off_rounded,
            color: colores.onErrorContainer,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  operacionIncierta
                      ? 'Operación sin confirmar'
                      : 'Modo sin conexión',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: colores.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  operacionIncierta
                      ? 'No se pudo confirmar el envío anterior. '
                            'No vuelvas a enviarlo sin comprobar '
                            'la información registrada.'
                      : '$aviso Puedes continuar capturando '
                            'información sin perder los datos.',
                  style: TextStyle(color: colores.onErrorContainer),
                ),
                if (operacionIncierta) ...[
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed:
                        _revisandoOperacion ||
                            _enviando ||
                            _subiendoEvidencia ||
                            _seleccionandoImagen ||
                            provider.escribiendo ||
                            aviso != null
                        ? null
                        : _revisarOperacionIncierta,
                    icon: const Icon(Icons.fact_check_outlined),
                    label: Text(
                      _revisandoOperacion
                          ? 'Comprobando...'
                          : 'Comprobar operación',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final solicitudProvider = context.watch<SolicitudProvider>();

    final size = MediaQuery.sizeOf(context);
    final esCelular = Breakpoints.esCelular(size.width);
    final esLandscape = size.width > size.height;

    final fondoPantalla = isDark
        ? const Color(0xFF0E1310)
        : scheme.surfaceContainerLowest;
    final tarjetaColor = isDark ? const Color(0xFF171E19) : scheme.surface;
    final bordeTarjeta = isDark
        ? const Color(0xFF2D3830)
        : scheme.outlineVariant;
    final divisorColor = isDark
        ? const Color(0xFF28332B)
        : scheme.outlineVariant.withValues(alpha: 0.6);
    final alertaColor = isDark ? const Color(0xFFFF7A7A) : scheme.error;
    final alertaFondo = isDark
        ? const Color(0xFF3A1818)
        : scheme.errorContainer;
    final badgeCirculo = isDark
        ? const Color(0xFF233829)
        : const Color(0xFFD9F2DF);

    final caracteresDesc = _descripcionCtrl.text.trim().length;
    final altoPreviewFoto = esLandscape ? 155.0 : 190.0;

    return ContenedorAdaptable(
      mostrarNavegacionPrincipal: !_esEdicion,
      indiceSeleccionado: 2,
      anchoMaximo: Breakpoints.anchoMaximoContenido,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Colors.white,
        title: Text(
          _esEdicion ? 'Editar Solicitud' : 'Formulario de Recolección',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: IconButton(
              tooltip: 'Limpiar campos',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 40, height: 40),
              onPressed: _camposBloqueados || _seleccionandoImagen
                  ? null
                  : _limpiarFormulario,
              icon: const Icon(Icons.cleaning_services_outlined),
            ),
          ),
        ],
      ),
      child: ColoredBox(
        color: fondoPantalla,
        child: SingleChildScrollView(
          padding: EdgeInsets.all(esCelular ? 14 : 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: Column(
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: badgeCirculo,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _esEdicion
                          ? Icons.edit_note_rounded
                          : Icons.recycling_rounded,
                      size: 38,
                      color: isDark
                          ? const Color(0xFF7CE096)
                          : const Color(0xFF2E7D32),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _esEdicion
                        ? 'Editar Solicitud de Reciclaje'
                        : 'Formulario de Recolección',
                    style: textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 18),

                  Card(
                    color: tarjetaColor,
                    elevation: isDark ? 0 : 2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: BorderSide(color: bordeTarjeta),
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(esCelular ? 16 : 22),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _construirAvisoEscritura(solicitudProvider),
                            if (_hayErrorValidacion) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: alertaFondo,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: alertaColor.withValues(alpha: 0.7),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.error_outline_rounded,
                                      color: alertaColor,
                                      size: 20,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        'Revisa bien los campos: hay datos faltantes o valores inválidos.',
                                        style: textTheme.bodySmall?.copyWith(
                                          color: alertaColor,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                            ],

                            _tituloSeccion(
                              context: context,
                              icono: Icons.inventory_2_outlined,
                              titulo: 'Material y detalle',
                            ),
                            const SizedBox(height: 12),
                            _construirSelectorCategoria(
                              context,
                              solicitudProvider,
                              isDark,
                            ),
                            const SizedBox(height: 14),
                            CampoFormulario(
                              controller: _descripcionCtrl,
                              enabled: !_camposBloqueados,
                              label: 'Descripción',
                              hint: 'Ej. Botellas de PET limpias en bolsas',
                              icono: Icons.description_outlined,
                              maxLines: 3,
                              suffixIcon: _descripcionCtrl.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Borrar descripción',
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: _camposBloqueados
                                          ? null
                                          : () {
                                              _descripcionCtrl.clear();
                                              setState(() {});
                                            },
                                    )
                                  : null,
                              validator: (v) =>
                                  _validarRequerido(v, 'la descripción'),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Tip rápido:',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                                Text(
                                  '$caracteresDesc caracteres',
                                  style: textTheme.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _sugerenciasDescripcion
                                  .map(
                                    (texto) => ActionChip(
                                      label: Text(
                                        texto,
                                        style: textTheme.labelSmall,
                                      ),
                                      onPressed: _camposBloqueados
                                          ? null
                                          : () {
                                              setState(() {
                                                _descripcionCtrl.text = texto;
                                              });
                                            },
                                    ),
                                  )
                                  .toList(),
                            ),

                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Divider(color: divisorColor, height: 1),
                            ),

                            _tituloSeccion(
                              context: context,
                              icono: Icons.pin_drop_outlined,
                              titulo: 'Ubicación de recolección',
                              apilarAccion: esCelular,
                              accionDerecha: OutlinedButton.icon(
                                onPressed: (_obteniendoUbicacion || _enviando)
                                    ? null
                                    : _usarMiUbicacion,
                                icon: _obteniendoUbicacion
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.my_location, size: 18),
                                label: Text(
                                  _obteniendoUbicacion
                                      ? 'Obteniendo...'
                                      : 'Usar mi ubicación',
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            CampoFormulario(
                              controller: _direccionCtrl,
                              label: 'Dirección',
                              hint: 'Calle, número, colonia',
                              icono: Icons.location_on_outlined,
                              validator: (v) =>
                                  _validarRequerido(v, 'la dirección'),
                              enabled: !_camposBloqueados,
                            ),
                            const SizedBox(height: 14),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final esAncho = constraints.maxWidth >= 480;
                                final latField = CampoFormulario(
                                  controller: _latitudCtrl,
                                  label: 'Latitud (-90 a 90)',
                                  hint: 'Ej. 21.8818',
                                  icono: Icons.my_location_outlined,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                  validator: _validarLatitud,
                                  enabled: !_camposBloqueados,
                                );
                                final lngField = CampoFormulario(
                                  controller: _longitudCtrl,
                                  label: 'Longitud (-180 a 180)',
                                  hint: 'Ej. -102.2916',
                                  icono: Icons.explore_outlined,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                        signed: true,
                                      ),
                                  validator: _validarLongitud,
                                  enabled: !_camposBloqueados,
                                );

                                if (esAncho) {
                                  return Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(child: latField),
                                      const SizedBox(width: 12),
                                      Expanded(child: lngField),
                                    ],
                                  );
                                }
                                return Column(
                                  children: [
                                    latField,
                                    const SizedBox(height: 14),
                                    lngField,
                                  ],
                                );
                              },
                            ),

                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                              child: Divider(color: divisorColor, height: 1),
                            ),

                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF1E2721)
                                    : scheme.surfaceContainerHighest.withValues(
                                        alpha: 0.45,
                                      ),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: bordeTarjeta),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        Icons.camera_alt_outlined,
                                        color: scheme.primary,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          'Evidencia fotográfica',
                                          style: textTheme.titleSmall?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),

                                  if (_imagenSeleccionada != null) ...[
                                    FutureBuilder<Uint8List>(
                                      future: _imagenSeleccionada!
                                          .readAsBytes(),
                                      builder: (context, snapshot) {
                                        if (snapshot.connectionState ==
                                            ConnectionState.waiting) {
                                          return const IndicadorCargaAnimado(
                                            compacto: true,
                                          );
                                        }

                                        if (snapshot.hasError ||
                                            !snapshot.hasData) {
                                          return const Text(
                                            'No se pudo mostrar la imagen.',
                                          );
                                        }

                                        return ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: Image.memory(
                                            snapshot.data!,
                                            height: altoPreviewFoto,
                                            width: double.infinity,
                                            fit: BoxFit.cover,
                                          ),
                                        );
                                      },
                                    ),
                                    const SizedBox(height: 10),
                                    Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton.icon(
                                        onPressed: _fotografiaBloqueada
                                            ? null
                                            : _quitarImagen,
                                        icon: const Icon(Icons.delete_outline),
                                        label: const Text('Quitar fotografía'),
                                      ),
                                    ),
                                  ] else
                                    Text(
                                      'Agrega una fotografía del material que deseas reciclar.',
                                      style: textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),

                                  const SizedBox(height: 12),

                                  Wrap(
                                    spacing: 10,
                                    runSpacing: 10,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _fotografiaBloqueada
                                            ? null
                                            : () => _seleccionarImagen(
                                                usarCamara: true,
                                              ),
                                        icon: const Icon(
                                          Icons.camera_alt_outlined,
                                        ),
                                        label: const Text('Tomar foto'),
                                      ),
                                      OutlinedButton.icon(
                                        onPressed: _fotografiaBloqueada
                                            ? null
                                            : () => _seleccionarImagen(
                                                usarCamara: false,
                                              ),
                                        icon: const Icon(
                                          Icons.photo_library_outlined,
                                        ),
                                        label: const Text('Galería'),
                                      ),
                                    ],
                                  ),

                                  if (_seleccionandoImagen) ...[
                                    const SizedBox(height: 10),
                                    const LinearProgressIndicator(),
                                  ],
                                ],
                              ),
                            ),

                            const SizedBox(height: 20),

                            SizedBox(
                              width: double.infinity,
                              height: 48,
                              child: FilledButton(
                                onPressed:
                                    _enviando ||
                                        _subiendoEvidencia ||
                                        _seleccionandoImagen ||
                                        _revisandoOperacion ||
                                        solicitudProvider.escribiendo ||
                                        _tieneOperacionIncierta(
                                          solicitudProvider,
                                        ) ||
                                        (_solicitudCreadaId == null &&
                                            _categoriaValida(
                                                  solicitudProvider,
                                                ) ==
                                                null)
                                    ? null
                                    : _guardarSolicitud,
                                child: _enviando || _subiendoEvidencia
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(
                                        _solicitudCreadaId != null
                                            ? 'Reintentar fotografía'
                                            : _esEdicion
                                            ? 'Guardar cambios'
                                            : 'Registrar solicitud',
                                      ),
                              ),
                            ),

                            if (_errorEvidencia != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                'La solicitud ya fue guardada, pero no se pudo subir la fotografía. '
                                'Puedes seleccionar otra imagen o reintentar.',
                                style: textTheme.bodySmall?.copyWith(
                                  color: alertaColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _errorEvidencia!,
                                style: textTheme.bodySmall?.copyWith(
                                  color: alertaColor,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
