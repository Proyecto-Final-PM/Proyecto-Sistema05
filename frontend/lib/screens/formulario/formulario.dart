import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import '../../widgets/indicadores_animados.dart';
import '../../core/app_routes.dart';
import '../../core/breakpoints.dart';
import '../../models/categoria.dart';
import '../../models/solicitud.dart';
import '../../providers/solicitud_provider.dart';
import '../../services/imagen_service.dart';
import '../../widgets/boton_formulario.dart';
import '../../widgets/campo_formulario.dart';
import '../../widgets/contenedor_adaptable.dart';
import '../../services/ubicacion_service.dart';

class FormularioScreen extends StatefulWidget {
  final Solicitud? solicitudInicial;
  final bool volverAlListado;

  const FormularioScreen({
    super.key,
    this.solicitudInicial,
    this.volverAlListado = false,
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

  final ImagenService _imagenService = ImagenService();

  XFile? _imagenSeleccionada;
  bool _seleccionandoImagen = false;
  int? _solicitudCreadaId;
  String? _errorEvidencia;
  bool _subiendoEvidencia = false;
  bool get _esEdicion => widget.solicitudInicial != null;
  bool get _regresarAlListado => _esEdicion || widget.volverAlListado;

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
    if (_seleccionandoImagen) return;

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
          _errorEvidencia =
              provider.errorSolicitudes ?? 'No se pudo subir la fotografía.';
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
          content: Text('No se pudo obtener la ubicación. Inténtalo nuevamente.'),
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

  Future<void> _guardarSolicitud() async {
    if (_enviando) return;

    final provider = context.read<SolicitudProvider>();

    // Si la solicitud ya existe, solamente se reintenta la evidencia.
    if (_solicitudCreadaId != null) {
      if (_imagenSeleccionada == null) {
        setState(() {
          _errorEvidencia = 'Selecciona una fotografía para continuar.';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selecciona una fotografía para subir la evidencia.'),
          ),
        );
        return;
      }

      setState(() => _enviando = true);

      try {
        final subidaCorrecta = await _subirEvidenciaPendiente();

        if (!mounted) return;

        if (!subidaCorrecta) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                _errorEvidencia ?? 'No se pudo subir la fotografía.',
              ),
            ),
          );
          return;
        }

        if (_regresarAlListado) {
          Navigator.pop(context, true);
          return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text('Solicitud y fotografía registradas correctamente.'),
          ),
        );

        unawaited(Navigator.pushReplacementNamed(context, AppRoutes.listado));
      } finally {
        if (mounted) {
          setState(() => _enviando = false);
        }
      }

      return;
    }

    final categoria = _categoriaValida(provider);
    final esValido = _formKey.currentState!.validate();

    setState(() => _hayErrorValidacion = !esValido);

    if (!esValido) {
      final isDark = Theme.of(context).brightness == Brightness.dark;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: isDark
              ? const Color(0xFF4A1919)
              : const Color(0xFFB3261E),
          content: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Color(0xFFFFB4AB)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Revisa los campos marcados en rojo antes de continuar.',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }

    final latitud = double.tryParse(
      _latitudCtrl.text.trim().replaceAll(',', '.'),
    );

    final longitud = double.tryParse(
      _longitudCtrl.text.trim().replaceAll(',', '.'),
    );

    if (latitud == null ||
        !latitud.isFinite ||
        longitud == null ||
        !longitud.isFinite ||
        categoria == null) {
      setState(() => _hayErrorValidacion = true);
      return;
    }

    setState(() => _enviando = true);

    try {
      final categoriaId = categoria.id;
      final descripcion = _descripcionCtrl.text.trim();
      final direccion = _direccionCtrl.text.trim();

      bool ok;

      if (_esEdicion) {
        ok = await provider.actualizarSolicitud(
          id: widget.solicitudInicial!.id,
          categoriaId: categoriaId,
          descripcion: descripcion,
          direccion: direccion,
          latitud: latitud,
          longitud: longitud,
        );
      } else if (_imagenSeleccionada != null) {
        // Crear la solicitud y conservar su ID antes de subir la imagen.
        final solicitud = await provider.crearSolicitudConResultado(
          categoriaId: categoriaId,
          descripcion: descripcion,
          direccion: direccion,
          latitud: latitud,
          longitud: longitud,
          refrescarListado: widget.volverAlListado,
        );

        ok = solicitud != null;

        if (solicitud != null) {
          _solicitudCreadaId = solicitud.id;
        }
      } else {
        // Creación normal, sin fotografía.
        ok = await provider.crearSolicitud(
          categoriaId: categoriaId,
          descripcion: descripcion,
          direccion: direccion,
          latitud: latitud,
          longitud: longitud,
          refrescarListado: widget.volverAlListado,
        );
      }

      if (!mounted) return;

      if (!ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              provider.errorSolicitudes ?? 'No se pudo guardar la solicitud.',
            ),
          ),
        );
        return;
      }

      // Subir evidencia solamente para una solicitud nueva.
      if (!_esEdicion && _solicitudCreadaId != null) {
        final subidaCorrecta = await _subirEvidenciaPendiente();

        if (!mounted) return;

        if (!subidaCorrecta) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                _errorEvidencia ??
                    'La solicitud se creó, pero falló la fotografía.',
              ),
            ),
          );
          return;
        }
      }

      if (_regresarAlListado) {
        Navigator.pop(context, true);
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Row(
            children: [
              Icon(Icons.check_circle_outline),
              SizedBox(width: 10),
              Expanded(child: Text('Solicitud registrada correctamente.')),
            ],
          ),
        ),
      );

      unawaited(Navigator.pushReplacementNamed(context, AppRoutes.listado));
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
  }) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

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
        if (accionDerecha != null) ...[
          const SizedBox(width: 8),
          accionDerecha,
        ],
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
      onChanged: _enviando
          ? null
          : (value) => setState(() => _categoriaSeleccionadaId = value),
      validator: (value) =>
          value == null ? 'Revisa este campo: selecciona una categoría' : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textTheme = theme.textTheme;
    final isDark = theme.brightness == Brightness.dark;
    final solicitudProvider = context.watch<SolicitudProvider>();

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

    final pantalla = ContenedorAdaptable(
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
          IconButton(
            tooltip: 'Limpiar campos',
            onPressed: _enviando ? null : _limpiarFormulario,
            icon: const Icon(Icons.cleaning_services_outlined),
          ),
        ],
      ),
      child: ColoredBox(
        color: fondoPantalla,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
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
                      padding: const EdgeInsets.all(22),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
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
                              label: 'Descripción',
                              hint: 'Ej. Botellas de PET limpias en bolsas',
                              icono: Icons.description_outlined,
                              maxLines: 3,
                              suffixIcon: _descripcionCtrl.text.isNotEmpty
                                  ? IconButton(
                                      tooltip: 'Borrar descripción',
                                      icon: const Icon(Icons.close, size: 18),
                                      onPressed: () {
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
                                      onPressed: () {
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
                              accionDerecha: OutlinedButton.icon(
                                onPressed: (_obteniendoUbicacion || _enviando)
                                    ? null
                                    : _usarMiUbicacion,
                                icon: _obteniendoUbicacion
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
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
                                      future: _imagenSeleccionada!.readAsBytes(),
                                      builder: (context, snapshot) {
                                        if (snapshot.connectionState == ConnectionState.waiting) {
                                          return const IndicadorCargaAnimado(compacto: true);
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
                                            height: 190,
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
                                        onPressed: _quitarImagen,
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
                                        onPressed: _seleccionandoImagen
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
                                        onPressed: _seleccionandoImagen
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

                            const SizedBox(height: 22),

                            BotonPrimarioFormulario(
                              texto: _subiendoEvidencia
                                  ? 'Subiendo fotografía...'
                                  : _enviando
                                  ? 'Guardando...'
                                  : _solicitudCreadaId != null
                                  ? 'Reintentar subida'
                                  : _esEdicion
                                  ? 'Guardar cambios'
                                  : 'Crear solicitud',
                              icono: _solicitudCreadaId != null
                                  ? Icons.refresh
                                  : _esEdicion
                                  ? Icons.save_outlined
                                  : Icons.add_circle_outline,
                              cargando: _enviando || _subiendoEvidencia,
                              onPressed:
                                  _categoriaValida(solicitudProvider) == null
                                  ? null
                                  : _guardarSolicitud,
                            ),
                            if (_errorEvidencia != null) ...[
                              const SizedBox(height: 10),
                              Text(
                                'La solicitud ya fue creada, pero no se pudo subir la fotografía. '
                                'Puedes seleccionar otra imagen o reintentar.',
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                              Text(
                                _errorEvidencia!,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.error,
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            BotonSecundarioFormulario(
                              texto: _regresarAlListado
                                  ? 'Cancelar'
                                  : 'Ver Listado',
                              icono: _regresarAlListado
                                  ? Icons.close
                                  : Icons.list_alt,
                              onPressed: _enviando
                                  ? null
                                  : () {
                                      if (_regresarAlListado) {
                                        Navigator.pop(context);
                                      } else {
                                        Navigator.pushNamed(
                                          context,
                                          AppRoutes.listado,
                                        );
                                      }
                                    },
                            ),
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
    return PopScope(canPop: !_enviando, child: pantalla);
  }
}