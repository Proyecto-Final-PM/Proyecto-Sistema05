import '../models/categoria.dart';
import '../models/enums.dart';
import '../models/historial.dart';
import '../models/solicitud.dart';
import 'api_service.dart';

typedef CambioEstadoOperador = ({
  int id,
  EstadoSolicitud estado,
  bool cancelada,
  double? cantidadRecolectada,
  String mensaje,
});

class OperadorService {
  OperadorService({ApiService? apiService})
    : _apiService = apiService ?? ApiService();

  final ApiService _apiService;

  Future<List<Categoria>> listarCategorias() async {
    final respuesta = await _apiService.get('/categorias');
    if (respuesta is! List) {
      throw ApiException('La respuesta de categorías no es válida.');
    }

    return respuesta
        .map((e) => Categoria.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<List<Solicitud>> listarSolicitudesOperador({
    String? busqueda,
    EstadoSolicitud? estado,
    int? categoriaId,
  }) async {
    final Map<String, dynamic> params = {};
    if (busqueda != null && busqueda.trim().isNotEmpty) {
      params['q'] = busqueda.trim();
    }
    if (estado != null) {
      params['estado'] = estado.toJson();
    }
    if (categoriaId != null) {
      params['categoria_id'] = categoriaId;
    }

    final respuesta = await _apiService.get(
      '/solicitudes',
      queryParameters: params.isEmpty ? null : params,
    );

    if (respuesta is! List) {
      throw ApiException('La respuesta de solicitudes no es válida.');
    }

    return respuesta
        .map((e) => Solicitud.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<Solicitud> obtenerSolicitud(int solicitudId) async {
    final respuesta = await _apiService.get('/solicitudes/$solicitudId');
    if (respuesta is! Map || respuesta['id'] != solicitudId) {
      throw ApiException('La respuesta de la solicitud no es válida.');
    }
    return Solicitud.fromJson(Map<String, dynamic>.from(respuesta));
  }

  Future<CambioEstadoOperador> cambiarEstadoSolicitud({
    required int solicitudId,
    required EstadoSolicitud nuevoEstado,
    double? cantidadRecolectada,
  }) async {
    final Map<String, dynamic> body = {'estado': nuevoEstado.toJson()};
    if (cantidadRecolectada != null) {
      body['cantidad_recolectada'] = cantidadRecolectada;
    }

    final respuesta = await _apiService.patch(
      '/solicitudes/$solicitudId/estado',
      data: body,
    );
    final datos = respuesta is Map ? respuesta['solicitud'] : null;
    final estado = datos is Map ? datos['estado'] : null;
    final cantidad = datos is Map ? datos['cantidad_recolectada'] : null;
    if (datos is! Map ||
        datos['id'] != solicitudId ||
        !EstadoSolicitud.values.any((valor) => valor.toJson() == estado) ||
        datos['cancelada'] is! bool ||
        !datos.containsKey('cantidad_recolectada') ||
        (cantidad != null && cantidad is! num) ||
        respuesta['mensaje'] is! String) {
      throw ApiException('El servidor respondió al cambio sin datos válidos.');
    }

    return (
      id: datos['id'] as int,
      estado: EstadoSolicitud.fromJson(estado as String),
      cancelada: datos['cancelada'] as bool,
      cantidadRecolectada: (cantidad as num?)?.toDouble(),
      mensaje: respuesta['mensaje'] as String,
    );
  }

  Future<List<Historial>> obtenerHistorialSolicitud(int solicitudId) async {
    final respuesta = await _apiService.get(
      '/solicitudes/$solicitudId/historial',
    );
    if (respuesta is! List) {
      throw ApiException('La respuesta del historial no es válida.');
    }

    return respuesta
        .map((e) => Historial.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }
}
